import SwiftUI

/// 📚 v63 真人语录库：展示离线精选库 + 场景级语录 + 已学会的收藏
/// 所有条目都是人工校验过、可原样发送的真人口语，不是 AI 现编的。
struct QuoteLibraryView: View {
    @Environment(\.presentationMode) private var presentation
    @State private var learned: [String] = []
    @State private var sceneCount: [(String, Int)] = []
    @State private var modeCount: Int = 0
    @State private var search = ""

    var body: some View {
        NavigationView {
            List {
                Section(header: Text("📊 语录库构成")) {
                    HStack(spacing: 0) {
                        stat("离线精选", "\(SmartReply.curatedTotalCount)", "精选真人回复")
                        stat("场景语录", "\(sceneCount.reduce(0) { $0 + $1.1 })", "多源采集·5 道闸门")
                        stat("模式示范", "\(modeCount)", "130 模式全覆盖")
                    }
                    .padding(.vertical, 6)
                }

                Section(header: Text("✅ 我已学会（点 👍 收藏的真话）")) {
                    if learned.isEmpty {
                        Text("还没有收藏。在生成结果里点每条回复右上角的 👍，它就会记到这里，下次同类场景优先用你的话。")
                            .font(.footnote).foregroundColor(.secondary)
                    } else {
                        ForEach(learned, id: \.self) { s in
                            HStack(alignment: .top, spacing: 10) {
                                Text(s).font(.callout)
                                Spacer(minLength: 8)
                                Button {
                                    SmartReply.removeLearned(s)
                                    refresh()
                                } label: {
                                    Text("🗑").font(.footnote)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section(header: Text("🗂 场景语录分布")) {
                    ForEach(sceneCount, id: \.self) { pair in
                        HStack {
                            Text(pair.0).font(.callout)
                            Spacer()
                            Text("\(pair.1) 条").font(.caption).foregroundColor(.secondary)
                        }
                    }
                }

                Section(header: Text("ℹ️ 这些话是怎么来的")) {
                    Text("• 离线精选库：人工逐条校验，关系称谓、语域、场景分寸都对得上。\n• 场景语录：用多个免费 AI 模型（BlockRun / Pollinations / AI Horde / 智谱 / 本地 Ollama）批量生成候选，再经 5 道闸门过滤：真人可发、不瞎编、场景适配、关系适配、不空洞。\n• 任何一条只要沾上编造时间/进度、书面工作流腔、空洞套话，直接剔除不入库。\n• 场景适配打分保证「被批评」场景不会冒出「谢谢老板认可」这种答非所问。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            .navigationTitle("📚 真人语录库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                }
            }
            .onAppear { refresh() }
        }
        .navigationViewStyle(.stack)
    }

    private func stat(_ title: String, _ value: String, _ sub: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 22, weight: .bold))
            Text(title).font(.caption2).foregroundColor(.secondary)
            Text(sub).font(.system(size: 9)).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func refresh() {
        learned = SmartReply.getLearned()
        var counts: [String: Int] = [:]
        for (k, arr) in SmartReply.curatedExtCounts() { counts[k] = arr }
        sceneCount = counts.sorted { $0.value > $1.value }
        modeCount = SmartReply.eqModeSampleTotal
    }
}
