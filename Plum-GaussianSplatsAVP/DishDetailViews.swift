/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
The SwiftUI attachments shown while a dish is displayed as a Gaussian Splat:
  a glass info card with the dish's description and ingredients, and a
  "Back to Menu" button that returns to the carousel.
*/

import SwiftUI

/// Glass card beside the dish with its name, description, and ingredients.
struct DishInfoCardView: View {
    let dish: Dish

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(dish.name)
                .font(.system(.title2, design: .serif))
                .fontWeight(.semibold)

            Text(dish.description)
                .font(.callout)
                .foregroundStyle(.secondary)

            Text("**食材:** \(dish.ingredients)")
                .font(.callout)
        }
        .frame(width: 320, alignment: .leading)
        .padding(28)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 24))
    }
}

/// Floating button that dismisses the Gaussian Splat and recenters the carousel.
struct BackToMenuButton: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Button {
            appModel.returnToMenu()
        } label: {
            Label("Back to Menu", systemImage: "arrow.left")
                .font(.headline)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
        }
        .glassBackgroundEffect()
    }
}

/// Small, unobtrusive button below the carousel that closes the immersive
/// space and brings the welcome window back.
struct LeaveExperienceButton: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            Task { await leave() }
        } label: {
            Label("Leave the Experience", systemImage: "rectangle.portrait.and.arrow.right")
                .font(.caption)
        }
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .disabled(appModel.immersiveSpaceState == .inTransition)
    }

    private func leave() async {
        appModel.immersiveSpaceState = .inTransition
        // Reopen the welcome window first so the app keeps a scene alive
        // while the immersive space dismisses.
        openWindow(id: AppModel.mainWindowId)
        await dismissImmersiveSpace()
        appModel.immersiveSpaceState = .closed
        appModel.reset()
    }
}
