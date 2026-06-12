# PLUM — A Spatial Tasting Menu for Apple Vision Pro

PLUM is a visionOS dining experience that presents a restaurant's five-course
tasting menu as photorealistic 3D Gaussian Splats, rendered with the
`GaussianSplatComponent` introduced in visionOS 27. Each course was captured
from real dishes featuring ingredients from across Yunnan, China.

## The experience

1. **Enter** — Launch the app and tap *Enter the Experience*. The welcome
   window closes and a mixed immersive space opens in your room.
2. **Browse the menu** — A carousel of dish cards floats in front of you on a
   black panel beneath the PLUM title. The centered card is full size and
   fully saturated; its neighbors recede in scale and color. Swipe to slide
   between courses (a flick can skip ahead), or tap a side card to bring it to
   the center. The menu wraps around — browsing past dessert returns to the
   first course.
3. **View a dish** — Tap the centered card. The carousel recedes into the
   background at 20% opacity and the course appears as a life-size Gaussian
   Splat under a spotlight that also illuminates your real surroundings. A
   card beside the dish shows its name, description, and ingredients (with
   their region of origin) in Chinese and English.
4. **Handle the dish** — Pinch and drag to move the dish anywhere in your
   room; on release it snaps to the nearest real-world surface and casts a
   grounding shadow. Rotate it with a two-hand pinch or a one-hand twist —
   rotation is locked to the horizontal plane, so the dish always stays flat.
5. **Return** — Tap *Back to Menu* beside the dish to bring the carousel back
   front and center, or *Leave the Experience* below the carousel to close
   the immersive space and return to the welcome window.

If a course's splat cannot be loaded (for example, it exceeds the renderer's
splat budget), a notice appears in its place: *3D Gaussian cannot be loaded*.

## The menu

| Course | Dish | Featured ingredients |
| --- | --- | --- |
| 1 | 餐前小吃 \| Amuse bouche | 酸骂阔（耿马）・鸡枞（文山）・绿蚕豆（保山） |
| 2 | 前菜 \| Appetizer | 茴香（大理） |
| 3 | 主菜｜Main Course | 棕榈芯（普洱）・沙松尖（苍山）・雪木梨（丽江） |
| 4 | 主菜｜Main Course | 羊肚菌（玉溪） |
| 5 | 甜品｜Dessert | 洱水柠檬（大理）・香橼（临沧）・滇红茶（凤庆） |

## Project notes

- **Requirements:** visionOS 27 SDK (Xcode beta) and a physical Apple Vision
  Pro — splat assets do not render in the simulator.
- **Assets:** Each course pairs a `PLUM<n>.ply` Gaussian Splat in
  `Plum-GaussianSplatsAVP/_resources/` with a `PLUM<n>` card image in the
  asset catalog. The Xcode project syncs the folder automatically, so
  swapping a capture is just replacing the file.
- **Menu data:** Course names, descriptions, and ingredients live in
  `Dish.swift`.

Built on Apple's "Gaussian Splats on visionOS" sample code; see LICENSE.txt
for licensing information.
