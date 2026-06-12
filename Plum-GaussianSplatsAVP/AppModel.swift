/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Contains shared observable app state: the PLUM menu, which dish the carousel
  has in focus, which dish (if any) is being viewed as a Gaussian Splat, and
  whether the immersive space is open.
*/

import SwiftUI

@MainActor
@Observable
class AppModel {
    static let mainWindowId = "PLUMWelcomeWindow"

    let immersiveSpaceId = "SplatImmersiveSpace"

    enum ImmersiveSpaceState {
        case closed
        case inTransition
        case open
    }

    var immersiveSpaceState: ImmersiveSpaceState = .closed

    /// The two states of the in-space experience: browsing the carousel, or
    /// viewing one dish as a Gaussian Splat with the carousel receded behind it.
    enum Phase {
        case browsing
        case viewingDish
    }

    var phase: Phase = .browsing

    let dishes: [Dish] = Dish.menu

    /// Index into `dishes` of the card currently centered in the carousel.
    var focusedDishIndex: Int = 0

    /// The dish currently shown as a Gaussian Splat; `nil` while browsing.
    var selectedDish: Dish?

    var focusedDish: Dish { dishes[focusedDishIndex] }

    func focusNext() {
        focusedDishIndex = (focusedDishIndex + 1) % dishes.count
    }

    func focusPrevious() {
        focusedDishIndex = (focusedDishIndex - 1 + dishes.count) % dishes.count
    }

    /// Shows the centered card's dish as a Gaussian Splat.
    func selectFocusedDish() {
        selectedDish = focusedDish
        phase = .viewingDish
    }

    /// Dismisses the Gaussian Splat and brings the carousel front and center.
    func returnToMenu() {
        selectedDish = nil
        phase = .browsing
    }

    /// Resets the experience, for when the immersive space closes.
    func reset() {
        returnToMenu()
        focusedDishIndex = 0
    }
}
