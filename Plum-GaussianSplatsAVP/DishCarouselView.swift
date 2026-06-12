/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
The PLUM menu carousel. Shows the restaurant title above a row of dish cards
  on a black panel, where the centered card is full size and fully saturated and
  neighbors recede in scale, saturation, and opacity. Dragging slides the cards
  laterally with the finger before they spring into the nearest card, and the
  carousel wraps infinitely: stepping past the last dish returns to the first.
  Tap a side card to bring it to the center, tap the centered card to view that
  dish as a Gaussian Splat, or use the small button below to leave the experience.
*/

import SwiftUI

struct DishCarouselView: View {
    @Environment(AppModel.self) private var appModel

    /// Horizontal distance between neighboring card centers, in points.
    private let slotSpacing: CGFloat = 235
    /// How many cards are rendered on each side of the centered card. The
    /// outermost pair starts fully transparent and slides in during drags.
    private let sideSlots = 3

    /// Live lateral displacement of the whole row while the user drags,
    /// springing back to zero when the cards lock into place.
    @State private var dragOffset: CGFloat = 0

    /// Styling for a card by its distance from the center, interpolated
    /// continuously while dragging: [centered, 1 away, 2 away, 3 away].
    private let scaleByDepth: [Double] = [1.0, 0.82, 0.68, 0.6]
    private let saturationByDepth: [Double] = [1.0, 0.25, 0.1, 0.05]
    private let opacityByDepth: [Double] = [1.0, 0.7, 0.4, 0.0]

    private var isBrowsing: Bool { appModel.phase == .browsing }

    var body: some View {
        VStack(spacing: 24) {
            titleBanner
            cardRow
            LeaveExperienceButton()
        }
        .padding(.vertical, 32)
        .padding(.horizontal, 40)
        .background(.black.opacity(0.88), in: RoundedRectangle(cornerRadius: 44))
        .opacity(isBrowsing ? 1 : 0.2)
        .allowsHitTesting(isBrowsing)
        .animation(.easeInOut(duration: 0.6), value: isBrowsing)
    }

    private var titleBanner: some View {
        Text("PLUM")
            .font(.system(size: 56, weight: .medium, design: .serif))
            .tracking(14)
            .padding(.horizontal, 44)
            .padding(.vertical, 14)
            .glassBackgroundEffect()
    }

    private var cardRow: some View {
        ZStack {
            ForEach(-sideSlots...sideSlots, id: \.self) { slot in
                // The card's continuous distance from the center, in card
                // units, including the in-flight drag.
                let position = Double(slot) + Double(dragOffset / slotSpacing)
                DishCardView(dish: dish(atSlotOffset: slot), isFocused: slot == 0)
                    .scaleEffect(interpolate(scaleByDepth, at: position))
                    .saturation(interpolate(saturationByDepth, at: position))
                    .opacity(interpolate(opacityByDepth, at: position))
                    .offset(x: CGFloat(slot) * slotSpacing + dragOffset)
                    .zIndex(-abs(position))
                    .onTapGesture { handleTap(onSlot: slot) }
            }
        }
        .frame(width: slotSpacing * CGFloat(2 * (sideSlots - 1)) + 280, height: 330)
        .contentShape(Rectangle())
        .gesture(swipeGesture)
    }

    // MARK: - Wrapping and styling

    private func dish(atSlotOffset offset: Int) -> Dish {
        let count = appModel.dishes.count
        let index = ((appModel.focusedDishIndex + offset) % count + count) % count
        return appModel.dishes[index]
    }

    /// Linearly interpolates `table` (indexed by distance from the center) at
    /// a fractional distance, so card styling tracks the drag continuously.
    private func interpolate(_ table: [Double], at position: Double) -> Double {
        let distance = min(abs(position), Double(table.count - 1))
        let lower = Int(distance)
        guard lower < table.count - 1 else { return table[table.count - 1] }
        let fraction = distance - Double(lower)
        return table[lower] + (table[lower + 1] - table[lower]) * fraction
    }

    // MARK: - Interaction

    private func handleTap(onSlot slot: Int) {
        if slot == 0 {
            appModel.selectFocusedDish()
        } else {
            step(by: slot)
        }
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                dragOffset = value.translation.width
            }
            .onEnded { value in
                // Use the projected end of the gesture so a quick flick still
                // advances a card, then lock into the nearest one.
                let projected = value.predictedEndTranslation.width
                let steps = max(-2, min(2, Int((-projected / slotSpacing).rounded())))
                if steps == 0 {
                    withAnimation(.spring(duration: 0.4)) { dragOffset = 0 }
                } else {
                    step(by: steps)
                }
            }
    }

    /// Advances the carousel by `steps` cards. The focus index changes
    /// instantly while `dragOffset` is compensated so nothing visually jumps,
    /// then the offset springs back to zero to glide the cards into place.
    private func step(by steps: Int) {
        guard steps != 0 else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            for _ in 0..<abs(steps) {
                steps > 0 ? appModel.focusNext() : appModel.focusPrevious()
            }
            dragOffset += CGFloat(steps) * slotSpacing
        }
        withAnimation(.spring(duration: 0.45)) {
            dragOffset = 0
        }
    }
}

/// One dish card: photo on top, dish name underneath.
private struct DishCardView: View {
    let dish: Dish
    let isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            dishImage
                .frame(width: 200, height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(14)

            Text(dish.name)
                .font(.system(.title3, design: .serif))
                .fontWeight(isFocused ? .semibold : .regular)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                // Reserve two lines so cards stay the same height whether
                // the name wraps or not.
                .frame(minHeight: 56)
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
        }
        .frame(width: 230)
        .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 26))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        )
        .contentShape(.hoverEffect, RoundedRectangle(cornerRadius: 26))
        .hoverEffect(.highlight)
    }

    /// The dish photo from the asset catalog, or an elegant placeholder until
    /// the photo is added.
    @ViewBuilder
    private var dishImage: some View {
        if let image = UIImage(named: dish.imageAssetName) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(white: 0.92), Color(white: 0.75)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Color(white: 0.45))
            }
        }
    }
}
