import SwiftUI

/// 使用说明 + 模式介绍（第一次打开自动弹，之后点右上角 ❓ 再看）
/// 目的：用户不用猜，一眼知道「粘什么、点哪个、什么时候用哪个模式」。
struct GuideView: View {
    @Environment(\.dismiss) private var dismiss
    private let ds = DesignSystem.shared

    private var modes: [(id: String, group: String, name: String, when: String)] {
        ModeSOP.allModesDetailed()
    }

    /// 按组归类，保持数据里的顺序
    private var grouped: [(name: String, items: [(id: String, group: String, name: String, when: String)])] {
        var order: [String] = []
        var map: [String: [(id: String, group: String, name: String, when: String)]] = [:]
        for m in modes {
            if map[m.group] == nil { order.append(m.group) }
            map[m.group, default: []].append(m)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    steps
                    whichWay
                    stats
                    learnAgent
                    modeIntro
                    redlines
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(ds.pageBg.ignoresSafeArea())
            .navigationTitle("怎么用 · 说明")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("开始用") { dismiss() }
                        .font(.subheadline.bold())
                        .foregroundColor(ds.accentDeep)
                }
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(ds.ink)
    }

    // MARK: - 学习体

    private var learnAgent: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("🧠 学习体：自己学真人句，越用越像你")
                .font(.subheadline.bold())
                .foregroundColor(ds.ink)
            Text("右上角 ⋯ → 🧠 学习体")
                .font(.footnote.bold())
                .foregroundColor(ds.accentDeep)
            Text("· 输入对方的话，点「判场景并出句」：先给两条技巧，再给 4 句能直接发的。")
                .font(.footnote).foregroundColor(.secondary)
            Text("· 想更准就用「教它一句」：朋友原话、帖子、书里的一句都行，挂到对应模式上。")
            Text("· 你点过复制的每一句，它也会自己记住，下次排前面。")
                .font(.footnote).foregroundColor(.secondary)
            Text("· 只收 30 字以内、不带书面腔的句子；你教过的，下次排在这个模式最前面。")
                .font(.footnote).foregroundColor(.secondary)
            Text("· 不联网、不自己编句；库里每句都带来源，随时能删。")
                .font(.footnote).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("💬").font(.system(size: 26))
                VStack(alignment: .leading, spacing: 2) {
                    Text("回复助手").font(.title3.bold())
                    Text("把对方说的话粘进来，挑一句发出去")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            Text("不用自己想词。全库 \(modes.count) 个模式、\(modeLineCount) 句现成的话，离线可用，不花钱。")
                .font(.footnote).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private var modeLineCount: Int { ModeSOP.totalLines() }

    // MARK: - 三步

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("三步出句")
            stepCard(1, "粘对方的话", "输入框直接打，或点 📋 粘贴、📷 截图识别。只贴对方那一句，别带自己的备注。")
            stepCard(2, "按发送箭头（或键盘回车）", "发出去就自动出句，不用再点生成。不知道用哪个模式 → 先点亮 🪄 智能；明确场合 → 先在下面点一个模式。")
            stepCard(3, "点「复制」发出去", "挑最像你的一句点「复制」，回微信长按粘贴。复制过的会自动记进上下文，下一句更接得上。不想要这批就点「🔄 换一批」。")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private func stepCard(_ n: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.caption.bold()).foregroundColor(ds.ink)
                .frame(width: 22, height: 22)
                .background(ds.accentGradient)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(body).font(.caption).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - 两种方式

    private var whichWay: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("🪄 智能 还是 点模式？")
            wayRow("🪄 智能模式",
                    "把模式栏当成不存在。恋爱、职场、砍价、拒绝、游戏、方言全靠自动判，判不出来再走联网兜底。",
                    tint: ds.pinkSoft)
            wayRow("👆 点一个模式",
                    "场合很明确时更准：面试、汇报、拒绝借钱、砍价、生日祝福、开黑邀约，句子是专门为这个场合写的。",
                    tint: ds.accent.opacity(0.25))
            Text("两个都能用，选中模式后按「生成回复」，亮着 🪄 就按「智能回复」。")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private func wayRow(_ title: String, _ body: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.bold())
            Text(body).font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    // MARK: - 库有多大

    private var stats: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("库里现在有什么")
            statRow("💘 恋爱", "35 个场景 · 439 句（先判阶段：刚认识 / 聊得开 / 暧昧 / 在一起）")
            statRow("🧩 通用接话", "38 个场景 · 265 句（7 种关系 × 3 种语气）")
            statRow("🎛 模式", "\(modes.count) 个模式 · \(modeLineCount) 句 · \(grouped.count) 组")
            Text("全部离线存在手机里，飞行模式也能出句；联网那条路只是兜底，不扣费。")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private func statRow(_ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(title).font(.caption.bold()).foregroundColor(ds.ink)
                .frame(width: 74, alignment: .leading)
            Text(body).font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - 模式介绍

    private var modeIntro: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("模式介绍：什么时候点哪个")
            Text("点开一组看全部，每条后面就是「这个模式干嘛用的」。")
                .font(.caption).foregroundColor(.secondary)
            ForEach(Array(grouped.enumerated()), id: \.offset) { _, g in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(g.items.enumerated()), id: \.offset) { _, m in
                            HStack(alignment: .top, spacing: 6) {
                                Text(m.name).font(.caption.bold())
                                    .frame(width: 92, alignment: .leading)
                                Text(m.when.isEmpty ? "按这个场合出句" : m.when)
                                    .font(.caption).foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    HStack(spacing: 6) {
                        Text(g.name).font(.footnote.weight(.semibold))
                        Text("\(g.items.count) 个").font(.caption2).foregroundColor(.secondary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(ds.pageBg)
                            .clipShape(Capsule())
                    }
                }
                Divider().opacity(0.5)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    // MARK: - 红线

    private var redlines: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("这些替你挡住了")
            bullet("每句都在 30 字内，发出去不刷屏")
            bullet("不含「首先 / 其次 / 希望我们 / 本质上 / 值得」这类 AI 腔")
            bullet("不用「宝贝 / 老婆 / 抱抱」跨阶段称呼，刚认识也不会越界")
            bullet("不做医学诊断、不编书名和专家数据、不替你承诺你做不到的事")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private func bullet(_ t: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text("·").font(.caption.bold()).foregroundColor(ds.accentDeep)
            Text(t).font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("其他两个入口")
            Text("🎙️ 变声棚：本机免费音色，录一段就能换；要真人男声走「连电脑」那条。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("⋯ → 接话手册：按恋爱 / 通用 / 模式三栏翻全库，能搜、能折叠，挑句子用。")
                .font(.caption).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                dismiss()
            } label: {
                Text("开始用")
                    .font(.subheadline.bold()).foregroundColor(ds.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(ds.accentGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ds.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: ds.shadowColor, radius: 6, x: 0, y: 2)
    }

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(.footnote.weight(.bold)).foregroundColor(ds.ink)
    }
}

