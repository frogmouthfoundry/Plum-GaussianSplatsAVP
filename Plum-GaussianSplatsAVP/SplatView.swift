/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
The PLUM immersive experience. While browsing, a spatial carousel of dish
  cards floats in front of the user. Selecting the centered card recedes the
  carousel backward (fading it to 20% opacity) and presents that dish as a
  Gaussian Splat under a spotlight, with an info card beside it and a
  "Back to Menu" button. The splat can be moved and rotated about the
  vertical axis with a two-hand pinch (but not tilted or scaled), and snaps
  to nearby real-world surfaces on release.
*/

import ARKit
import os
import RealityKit
import SwiftUI

private let logger = Logger(
    subsystem: "com.example.apple-samplecode.GaussianSplatsOnVisionOS",
    category: "SplatView"
)

private let splatScale: Float = 1.2
private let spotLightIntensity: Float = 4000
private let spotLightHeight: Float = 0.8

/// Where the carousel floats while the user browses the menu.
private let carouselBrowsingPosition = SIMD3<Float>(0, 1.35, -1.4)
/// Where the carousel recedes to while a dish is on display.
private let carouselRecededPosition = SIMD3<Float>(0, 1.55, -3.2)
/// How long the carousel takes to recede or return.
private let carouselMoveDuration: TimeInterval = 0.6

/// Attachment identifiers for the SwiftUI views placed in the immersive space.
private enum AttachmentID {
    static let carousel = "carousel"
    static let infoCard = "infoCard"
    static let backButton = "backButton"
    static let loadError = "loadError"
}

/// Holds the RealityKit state that lives longer than one render of the view:
/// the root entity, the scene reconstruction manager, the spotlight, the
/// carousel attachment entity, and the subscription to release events.
/// SwiftUI rebuilds `SplatView` whenever its inputs change, so this class
/// lives in `@State` and keeps the state alive across rebuilds.
@MainActor
final class SplatViewCoordinator {
    let rootEntity = Entity()
    let sceneManager = SceneReconstructionManager()
    let spotLight = Entity()
    var releaseSubscription: EventSubscription?
    var transformSubscription: EventSubscription?
    var attachedSplat: Entity?
    var carouselIsReceded = false

    init() {
        rootEntity.position = SIMD3<Float>(0, 1.2, -1)
        configureSpotLight(spotLight)
    }

    /// Configures `light` with a downward-pointing spotlight that casts shadows and also
    /// illuminates surrounding real-world surfaces.
    private func configureSpotLight(_ light: Entity) {
        let component = SpotLightComponent(
            color: .white,
            intensity: spotLightIntensity,
            innerAngleInDegrees: 30,
            outerAngleInDegrees: 50,
            attenuationRadius: 5
        )
        light.components.set(component)

        // Tune the shadow so the splat does not shadow itself.
        var shadow = SpotLightComponent.Shadow()
        shadow.cullModeOverride = .back
        shadow.depthBias = 0.02
        light.components.set(shadow)

        // Let this light also illuminate real-world surfaces.
        light.components.set(SpotLightComponent.SurroundingsLight())

        // Point the light straight down.
        light.orientation = simd_quatf(
            from: SIMD3<Float>(0, 0, -1),
            to: SIMD3<Float>(0, -1, 0)
        )
    }
}

struct SplatView: View {
    @Environment(AppModel.self) private var appModel
    @State private var coordinator = SplatViewCoordinator()
    @State private var splatEntity: Entity?
    @State private var splatLoadFailed = false

    // Lift the splat slightly off the surface and tilt it back a few degrees so
    // the dish sits naturally on the table after a snap.
    private let snapOffset = SnapOffset(
        position: SIMD3<Float>(0, 0.135, 0),
        rotationEuler: SIMD3<Float>(-2.5 * .pi / 180, 0, 0)
    )

    var body: some View {
        RealityView { content, attachments in
            content.add(coordinator.rootEntity)
            content.add(coordinator.sceneManager.rootEntity)

            if let carousel = attachments.entity(for: AttachmentID.carousel) {
                carousel.position = carouselBrowsingPosition
                content.add(carousel)
            }
            if let infoCard = attachments.entity(for: AttachmentID.infoCard) {
                // Beside the dish, angled gently toward the user.
                infoCard.position = SIMD3<Float>(0.4, 1.15, -0.95)
                infoCard.orientation = simd_quatf(angle: -0.2, axis: SIMD3<Float>(0, 1, 0))
                content.add(infoCard)
            }
            if let backButton = attachments.entity(for: AttachmentID.backButton) {
                // Just left of the dish, close enough to read as part of it.
                backButton.position = SIMD3<Float>(-0.25, 1.28, -0.9)
                backButton.orientation = simd_quatf(angle: 0.15, axis: SIMD3<Float>(0, 1, 0))
                content.add(backButton)
            }
            if let loadError = attachments.entity(for: AttachmentID.loadError) {
                // Where the dish would have appeared.
                loadError.position = SIMD3<Float>(0, 1.25, -0.95)
                content.add(loadError)
            }
        } update: { content, attachments in
            syncSplat(into: content)
            syncCarouselPosition(attachments: attachments)
            syncDetailVisibility(attachments: attachments)
        } attachments: {
            Attachment(id: AttachmentID.carousel) {
                DishCarouselView()
            }
            Attachment(id: AttachmentID.infoCard) {
                if let dish = appModel.selectedDish {
                    DishInfoCardView(dish: dish)
                }
            }
            Attachment(id: AttachmentID.backButton) {
                BackToMenuButton()
            }
            Attachment(id: AttachmentID.loadError) {
                Text("3D Gaussian cannot be loaded")
                    .font(.title3)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                    .glassBackgroundEffect()
            }
        }
        .task(id: appModel.selectedDish?.id) {
            splatEntity = nil
            splatLoadFailed = false
            await loadSelectedDish()
        }
        .task {
            await coordinator.sceneManager.run()
        }
    }

    // MARK: - Phase transitions

    /// Glides the carousel backward when a dish goes on display and brings it
    /// front and center again when the user returns to the menu. The matching
    /// opacity fade lives in `DishCarouselView`.
    private func syncCarouselPosition(attachments: RealityViewAttachments) {
        let shouldRecede = appModel.phase == .viewingDish
        guard shouldRecede != coordinator.carouselIsReceded,
              let carousel = attachments.entity(for: AttachmentID.carousel) else { return }
        coordinator.carouselIsReceded = shouldRecede

        var target = carousel.transform
        target.translation = shouldRecede ? carouselRecededPosition : carouselBrowsingPosition
        carousel.move(to: target, relativeTo: nil, duration: carouselMoveDuration, timingFunction: .easeInOut)
    }

    /// Shows the info card and back button only while a dish is on display,
    /// and the load-failure notice only when that dish's splat could not load.
    private func syncDetailVisibility(attachments: RealityViewAttachments) {
        let viewing = appModel.phase == .viewingDish
        attachments.entity(for: AttachmentID.infoCard)?.isEnabled = viewing
        attachments.entity(for: AttachmentID.backButton)?.isEnabled = viewing
        attachments.entity(for: AttachmentID.loadError)?.isEnabled = viewing && splatLoadFailed
    }

    // MARK: - Splat lifecycle

    private func syncSplat(into content: RealityViewContent) {
        if coordinator.attachedSplat === splatEntity { return }

        coordinator.attachedSplat?.removeFromParent()
        coordinator.releaseSubscription = nil
        coordinator.transformSubscription = nil
        coordinator.attachedSplat = nil

        guard let splatEntity else { return }

        configureManipulableObject(splatEntity)
        splatEntity.orientation = snapOffset.rotation
        coordinator.rootEntity.addChild(splatEntity)
        // The splat scales its children, so divide by `splatScale` to get a
        // world-space offset of `spotLightHeight` meters above the splat.
        coordinator.spotLight.position = SIMD3<Float>(0, spotLightHeight / splatScale, 0)
        splatEntity.addChild(coordinator.spotLight)

        // Grow the dish in from small for a gentle reveal.
        splatEntity.scale = SIMD3<Float>(repeating: splatScale * 0.05)
        var revealed = splatEntity.transform
        revealed.scale = SIMD3<Float>(repeating: splatScale)
        splatEntity.move(to: revealed, relativeTo: coordinator.rootEntity, duration: 0.45, timingFunction: .easeOut)

        coordinator.attachedSplat = splatEntity
        coordinator.releaseSubscription = content.subscribe(
            to: ManipulationEvents.WillRelease.self,
            on: splatEntity
        ) { event in
            snapToNearestSurface(event.entity)
        }
        // The manipulation system's rotation is unconstrained, so flatten the
        // orientation back to pure yaw after every manipulation update to keep
        // the dish level on the horizontal plane.
        coordinator.transformSubscription = content.subscribe(
            to: ManipulationEvents.DidUpdateTransform.self,
            on: splatEntity
        ) { event in
            constrainToYaw(event.entity)
        }
    }

    /// Loads the selected dish's Gaussian Splat, surfacing a notice in the
    /// space when it cannot load (for example, when the splat count exceeds
    /// what the renderer supports).
    private func loadSelectedDish() async {
        guard let dish = appModel.selectedDish else { return }
        do {
            splatEntity = try await loadPLYEntity(assetName: dish.plyAssetName)
        } catch {
            logger.error("Failed to load \(dish.plyAssetName, privacy: .public): \(error, privacy: .public)")
            splatLoadFailed = true
        }
    }

    /// Makes `entity` user-manipulable: it can be moved and rotated around the
    /// vertical axis (yaw, primarily with a two-hand pinch) but not tilted or
    /// scaled. It stays in place on release and casts a grounding shadow.
    private func configureManipulableObject(_ entity: Entity) {
        ManipulationComponent.configureEntity(
            entity,
            collisionShapes: [ShapeResource.generateBox(size: SIMD3<Float>(repeating: 0.5))]
        )
        var manipulation = entity.components[ManipulationComponent.self] ?? ManipulationComponent()
        manipulation.dynamics.translationBehavior = .unconstrained
        // Primary drives the one-hand twist and secondary the two-hand
        // rotation. Neither offers an axis lock, so enable both and constrain
        // them to yaw in the DidUpdateTransform subscription.
        manipulation.dynamics.primaryRotationBehavior = .unconstrained
        manipulation.dynamics.secondaryRotationBehavior = .unconstrained
        manipulation.dynamics.scalingBehavior = .none
        manipulation.dynamics.inertia = .zero
        manipulation.releaseBehavior = .stay
        entity.components.set(manipulation)
        entity.components.set(GroundingShadowComponent(castsShadow: true))
    }

    /// Replaces the entity's orientation with its yaw component (plus the
    /// small resting tilt), discarding any pitch or roll the manipulation
    /// gesture introduced, so the dish always stays flat.
    @MainActor
    private func constrainToYaw(_ entity: Entity) {
        let forward = entity.orientation.act(SIMD3<Float>(0, 0, -1))
        let horizontal = SIMD3<Float>(forward.x, 0, forward.z)
        guard simd_length(horizontal) > 1e-4 else { return }
        let yaw = atan2(-forward.x, -forward.z)
        entity.orientation = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0)) * snapOffset.rotation
    }

    /// Casts a ray up and down from the splat to find the closest real-world
    /// surface, then moves the splat onto that surface.
    @MainActor
    private func snapToNearestSurface(_ entity: Entity) {
        guard let scene = entity.scene else { return }
        let origin = entity.position(relativeTo: nil)
        let castLength: Float = 5

        let upHit = scene.raycast(
            origin: origin,
            direction: SIMD3<Float>(0, 1, 0),
            length: castLength,
            query: .nearest,
            mask: SceneReconstructionManager.collisionGroup
        ).first
        let downHit = scene.raycast(
            origin: origin,
            direction: SIMD3<Float>(0, -1, 0),
            length: castLength,
            query: .nearest,
            mask: SceneReconstructionManager.collisionGroup
        ).first

        let nearest: CollisionCastHit?
        switch (upHit, downHit) {
        case let (above?, below?): nearest = above.distance <= below.distance ? above : below
        case let (above?, nil):    nearest = above
        case let (nil, below?):    nearest = below
        case (nil, nil):           nearest = nil
        }
        guard let hit = nearest else { return }
        let target = Transform(
            scale: SIMD3<Float>(repeating: splatScale),
            // Keep the yaw the user gave the dish; the manipulation system
            // only rotates about the vertical axis, so the current
            // orientation is already surface-friendly.
            rotation: entity.orientation(relativeTo: nil),
            translation: hit.position + snapOffset.position * splatScale
        )
        entity.move(to: target, relativeTo: nil, duration: 0.135)
    }

    /// Stores a position offset and a small rotation that the view applies
    /// after each snap so the splat sits naturally on the surface.
    private struct SnapOffset {
        var position: SIMD3<Float> = .zero
        var rotationEuler: SIMD3<Float> = .zero

        var rotation: simd_quatf {
            simd_quatf(angle: rotationEuler.x, axis: SIMD3<Float>(1, 0, 0)) *
            simd_quatf(angle: rotationEuler.y, axis: SIMD3<Float>(0, 1, 0)) *
            simd_quatf(angle: rotationEuler.z, axis: SIMD3<Float>(0, 0, 1))
        }
    }
}
