/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Streams ARKit scene reconstruction mesh anchors into a RealityKit entity tree
  as invisible collision shapes. `SplatView` raycasts against these meshes to
  snap the splat onto floors, tables, and other real-world surfaces.
*/

import ARKit
import os
import RealityKit

private let logger = Logger(
    subsystem: "com.example.apple-samplecode.GaussianSplatsOnVisionOS",
    category: "SceneReconstruction"
)

/// Owns the ARKit session that streams scene reconstruction meshes from the
/// device's depth sensors, and turns each mesh anchor into an invisible
/// collision entity inside `rootEntity`. `SplatView` adds `rootEntity` to its
/// scene and raycasts against `collisionGroup` to find real-world surfaces.
@MainActor
final class SceneReconstructionManager {
    /// Raycast mask for the collision shapes that this manager builds from
    /// real-world surfaces. `SplatView` uses this group when it picks where to
    /// drop the splat on release. Bit 2 is arbitrary; any unused bit works.
    static let collisionGroup = CollisionGroup(rawValue: 1 << 2)

    let rootEntity = Entity()

    private let session = ARKitSession()
    private let provider = SceneReconstructionProvider()
    private var meshEntities: [UUID: Entity] = [:]

    /// Requests authorization, starts the scene reconstruction provider, and
    /// streams its anchor updates for the lifetime of the task.
    func run() async {
        guard SceneReconstructionProvider.isSupported else {
            logger.notice("This device does not support scene reconstruction. Splats won't snap to surfaces.")
            return
        }
        let auth = await session.requestAuthorization(for: [.worldSensing])
        guard auth[.worldSensing] == .allowed else {
            logger.notice("The user did not grant world-sensing authorization. Splats won't snap to surfaces.")
            return
        }
        do {
            try await session.run([provider])
        } catch {
            logger.error("ARKitSession.run failed: \(error, privacy: .public)")
            return
        }
        for await update in provider.anchorUpdates {
            switch update.event {
            case .added, .updated:
                await applyAnchor(update.anchor)
            case .removed:
                meshEntities.removeValue(forKey: update.anchor.id)?.removeFromParent()
            }
        }
    }

    private func applyAnchor(_ anchor: MeshAnchor) async {
        let (positions, indices) = extractMesh(from: anchor.geometry)
        guard positions.count >= 3, indices.count >= 3 else { return }

        do {
            var descriptor = MeshDescriptor()
            descriptor.positions = MeshBuffers.Positions(positions)
            descriptor.primitives = .triangles(indices)
            let mesh = try MeshResource.generate(from: [descriptor])
            let shape = try await ShapeResource.generateStaticMesh(from: mesh)

            let entity = meshEntities[anchor.id] ?? {
                let new = Entity()
                meshEntities[anchor.id] = new
                rootEntity.addChild(new)
                return new
            }()
            entity.transform = Transform(matrix: anchor.originFromAnchorTransform)
            entity.components.set(CollisionComponent(
                shapes: [shape],
                isStatic: true,
                filter: CollisionFilter(group: Self.collisionGroup, mask: .all)
            ))
            // Mark this entity as scene reconstruction geometry so RealityKit
            // treats it as part of the room instead of as app content.
            entity.components.set(SceneUnderstandingComponent(entityType: .meshChunk))
        } catch {
            logger.error("Failed to build collision shape from mesh anchor: \(error, privacy: .public)")
            return
        }
    }

    /// Reads vertex positions and face indices out of an ARKit `MeshAnchor.Geometry`
    /// into plain Swift arrays that `MeshDescriptor` can consume.
    private func extractMesh(from geometry: MeshAnchor.Geometry) -> ([SIMD3<Float>], [UInt32]) {
        let vertices = geometry.vertices
        var positions = [SIMD3<Float>](repeating: .zero, count: vertices.count)
        let vertexBase = vertices.buffer.contents().advanced(by: vertices.offset)
        for index in 0..<vertices.count {
            let ptr = vertexBase.advanced(by: index * vertices.stride)
                .assumingMemoryBound(to: SIMD3<Float>.self)
            positions[index] = ptr.pointee
        }

        let faces = geometry.faces
        let indexCount = faces.count * faces.primitive.indexCount
        var indices = [UInt32](repeating: 0, count: indexCount)
        let indexBase = faces.buffer.contents()
        switch faces.bytesPerIndex {
        case MemoryLayout<UInt32>.size:
            let typed = indexBase.assumingMemoryBound(to: UInt32.self)
            for index in 0..<indexCount { indices[index] = typed[index] }
        case MemoryLayout<UInt16>.size:
            let typed = indexBase.assumingMemoryBound(to: UInt16.self)
            for index in 0..<indexCount { indices[index] = UInt32(typed[index]) }
        default:
            return ([], [])
        }
        return (positions, indices)
    }
}
