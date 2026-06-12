/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Presents the PLUM welcome window with a button that opens the immersive
  menu experience.
*/

import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.openImmersiveSpace) private var openImmersiveSpace
    @Environment(\.dismissImmersiveSpace) private var dismissImmersiveSpace
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 20) {
            Text("PLUM")
                .font(.system(size: 52, weight: .medium, design: .serif))
                .tracking(12)

            Text("A spatial tasting menu — explore our dishes in lifelike 3D.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(spacing: 16) {
                if appModel.immersiveSpaceState == .open {
                    Button("Leave the Experience") { Task { await close() } }
                } else {
                    Button("Enter the Experience") { Task { await open() } }
                }
            }
            .disabled(appModel.immersiveSpaceState == .inTransition)
        }
        .padding(40)
        .glassBackgroundEffect()
    }

    private func open() async {
        guard appModel.immersiveSpaceState == .closed else { return }
        appModel.immersiveSpaceState = .inTransition
        switch await openImmersiveSpace(id: appModel.immersiveSpaceId) {
        case .opened:
            appModel.immersiveSpaceState = .open
            // The experience takes over: the carousel carries its own
            // leave button, so the welcome window closes entirely.
            dismissWindow(id: AppModel.mainWindowId)
        case .userCancelled, .error:
            appModel.immersiveSpaceState = .closed
        @unknown default:
            appModel.immersiveSpaceState = .closed
        }
    }

    private func close() async {
        appModel.immersiveSpaceState = .inTransition
        await dismissImmersiveSpace()
        appModel.immersiveSpaceState = .closed
        appModel.reset()
    }
}
