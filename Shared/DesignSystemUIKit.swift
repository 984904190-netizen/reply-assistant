import UIKit

/// UIKit 版设计系统：键盘扩展与主 App 共用（Shared 目录会被两个 target 打包）。
/// 与 App/DesignSystem.swift 配色保持一致，只是 Color → UIColor。
final class DesignSystemUIKit {
    static let shared = DesignSystemUIKit()
    private init() {}

    let accent = UIColor(red: 1.0, green: 0.843, blue: 0.039, alpha: 1)       // #FFD70A
    let accentDeep = UIColor(red: 0.93, green: 0.72, blue: 0.02, alpha: 1)    // #EDB805
    let accentSoft = UIColor(red: 1.0, green: 0.965, blue: 0.82, alpha: 1)

    let green = UIColor(red: 0.584, green: 0.925, blue: 0.412, alpha: 1)
    let pink = UIColor(red: 1.0, green: 0.478, blue: 0.635, alpha: 1)
    let pinkDeep = UIColor(red: 0.93, green: 0.32, blue: 0.55, alpha: 1)
    let pinkSoft = UIColor(red: 1.0, green: 0.90, blue: 0.93, alpha: 1)

    let ink = UIColor(red: 0.12, green: 0.13, blue: 0.15, alpha: 1)
    let card = UIColor.white
    let fieldBg = UIColor(red: 0.945, green: 0.949, blue: 0.957, alpha: 1)
    let panelBg = UIColor(red: 0.902, green: 0.914, blue: 0.929, alpha: 1)
    let hairline = UIColor.black.withAlphaComponent(0.07)

    // 给按钮加统一阴影
    func applyCardShadow(to layer: CALayer, radius: CGFloat = 5, opacity: Float = 0.10) {
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = opacity
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = radius
        layer.masksToBounds = false
    }
}
