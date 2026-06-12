/*
See the LICENSE.txt file for this sample’s licensing information.

Abstract:
Defines the menu data for the PLUM restaurant experience. Each dish names
  the Gaussian Splat PLY asset and the 2D card image it expects in the bundle.
*/

import Foundation

struct Dish: Identifiable, Equatable {
    let name: String
    let description: String
    /// Pre-formatted ingredient list, shown verbatim on the info card.
    let ingredients: String

    /// Name of the `<plyAssetName>.ply` Gaussian Splat file in the app bundle.
    let plyAssetName: String
    /// Name of the card image in the asset catalog.
    let imageAssetName: String

    // Dish names can repeat across courses (for example, two mains), so the
    // unique PLY asset name identifies the dish.
    var id: String { plyAssetName }

    static let menu: [Dish] = [
        Dish(
            name: "餐前小吃 | Amuse bouche",
            description: "精选来自云南不同地域的特色食材，以耿马酸骂阔的清爽酸香为引，"
                + "搭配文山鸡枞菌的山野鲜味，以及保山绿蚕豆的细腻豆香。小巧一口之间，"
                + "展现云南丰富多元的风土滋味，为整场餐叙揭开序幕。",
            ingredients: "酸骂阔（耿马）・鸡枞（文山）・绿蚕豆（保山）",
            plyAssetName: "PLUM1",
            imageAssetName: "PLUM1"
        ),
        Dish(
            name: "前菜 | Appetizer",
            description: "选用生长于大理高原的茴香，以其清新甘甜的香气与细腻口感为主角。"
                + "通过简洁而精致的呈现方式，凸显食材本真的风味，"
                + "展现苍山洱海间孕育出的自然气息与云南山野的独特韵味。",
            ingredients: "茴香（大理）",
            plyAssetName: "PLUM2",
            imageAssetName: "PLUM2"
        ),
        Dish(
            name: "主菜｜Main Course",
            description: "甄选来自云南山川林野的珍贵食材，将普洱棕榈芯的清甜脆嫩、"
                + "苍山沙松尖的松林幽香，以及丽江雪木梨的清润果韵巧妙结合。"
                + "层层风味交织之间，勾勒出云南高山、森林与坝子的丰富地貌，"
                + "也呈现人与自然和谐共生的风土之美。",
            ingredients: "棕榈芯（普洱）・沙松尖（苍山）・雪木梨（丽江）",
            plyAssetName: "PLUM3",
            imageAssetName: "PLUM3"
        ),
        Dish(
            name: "主菜｜Main Course",
            description: "精选生长于滇中山野的羊肚菌，其独特的蜂巢纹理蕴藏着浓郁而深邃的鲜香。"
                + "以细腻的烹调手法呈现食材本味，让大地孕育的丰饶气息在口中缓缓绽放，"
                + "展现云南山林馈赠的珍贵滋味",
            ingredients: "羊肚菌（玉溪）",
            plyAssetName: "PLUM4",
            imageAssetName: "PLUM4"
        ),
        Dish(
            name: "甜品｜Dessert",
            description: "以云南高原果香与茶韵为灵感，融合大理洱水柠檬的明亮清新、"
                + "临沧香橼的馥郁芬芳，以及凤庆滇红茶醇厚悠长的回甘。"
                + "酸甜与茶香相互映衬，为这场风土之旅画下轻盈而余韵绵长的句点。",
            ingredients: "洱水柠檬（大理）・香橼（临沧）・滇红茶（凤庆）",
            plyAssetName: "PLUM5",
            imageAssetName: "PLUM5"
        )
    ]
}
