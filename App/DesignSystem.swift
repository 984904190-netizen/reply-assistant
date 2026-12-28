import SwiftUI

/// 全局设计系统：统一色彩 / 渐变 / 圆角 / 阴影，供主 App 各页面复用。
/// 只依赖 SwiftUI，主 App target 打包（键盘 target 用 UIKit 版 DesignSystemUIKit）。
final class DesignSystem {
    static let shared = DesignSystem()
    private init() {}

    // 品牌主色（暖黄）
    let accent = Color(red: 1.0, green: 0.843, blue: 0.039)       // #FFD70A
    let accentDeep = Color(red: 0.93, green: 0.72, blue: 0.02)    // #EDB805
    let accentSoft = Color(red: 1.0, green: 0.965, blue: 0.82)    // 浅黄底

    // 辅助色
    let green = Color(red: 0.584, green: 0.925, blue: 0.412)      // #95EC69
    let greenDeep = Color(red: 0.42, green: 0.80, blue: 0.26)
    let pink = Color(red: 1.0, green: 0.478, blue: 0.635)         // #FF7AA2
    let pinkDeep = Color(red: 0.93, green: 0.32, blue: 0.55)
    let pinkSoft = Color(red: 1.0, green: 0.90, blue: 0.93)

    // 中性色
    let ink = Color(red: 0.12, green: 0.13, blue: 0.15)           // 主文字/深底
    let pageBg = Color(red: 0.965, green: 0.968, blue: 0.976)     // 页面浅灰底
    let card = Color.white
    let fieldBg = Color(red: 0.945, green: 0.949, blue: 0.957)    // 输入/次级块
    let panelBg = Color(red: 0.902, green: 0.914, blue: 0.929)    // 面板底（原 0.86 提亮）
    let hairline = Color.black.opacity(0.07)                      // 描边

    // 阴影
    let shadowColor = Color.black.opacity(0.08)

    // 渐变
    var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accentDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var greenGradient: LinearGradient {
        LinearGradient(colors: [green, greenDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    var pinkGradient: LinearGradient {
        LinearGradient(colors: [pink, pinkDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
