/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Defines the app entry point, configuring a main window and a mixed immersive space for Gaussian Splat rendering.
*/

import SwiftUI

@main
struct GaussianSplatsOnVisionOSApp: App {
    @State private var appModel = AppModel()

    var body: some Scene {
        WindowGroup(id: AppModel.mainWindowId) {
            ContentView()
                .environment(appModel)
        }
        .windowResizability(.contentSize)

        ImmersiveSpace(id: appModel.immersiveSpaceId) {
            SplatView()
                .environment(appModel)
        }
        .immersionStyle(selection: .constant(.mixed), in: .mixed)
    }
}
