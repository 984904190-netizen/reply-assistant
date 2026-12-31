import SwiftUI
import UIKit

/// 学习体页面：判场景 → 给技巧 → 出可直接发的句子 → 你教它一句真人原话
struct LearnAgentView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var store = LearnStore.shared
    @ObservedObject private var packs = LearnPackStore.shared

    @State private var input = ""
    @State private var plan: LearnAgent.Plan?
    @State private var hint = ""
    @State private var teachText = ""
    @State private var teachSource = ""
    @State private var teachModeId = ""
    @State private var teachModeName = ""
    @State private var showPicker = false
    @State private var pickQuery = ""

    private var accent: Color { Color(red: 0.20, green: 0.45, blue: 0.95) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    statRow
                    packCard
                    trainingCard
                    inputCard
                    if let p = plan { planCard(p) }
                    teachCard
                    learnedList
                    ruleCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("学习体")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(isPresented: $showPicker) { pickerSheet }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await autoRefresh() } }
            }
            .overlay(alignment: .bottom) {
                if !hint.isEmpty {
                    Text(hint)
                        .font(.footnote)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .padding(.bottom, 18)
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: - 统计

    private var statRow: some View {
        HStack(spacing: 10) {
            statBox("\(store.count)", "你教的句子")
            statBox("\(store.modeCount)", "覆盖模式")
            statBox("\(ModeSOP.totalLines())", "内置真人句")
        }
    }

    private func statBox(_ value: String, _ title: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 18, weight: .semibold, design: .rounded))
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - 联网学习包

    private var packCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("联网学习包").font(.subheadline.weight(.semibold))
                Spacer()
                Text(packs.version).font(.caption2).foregroundStyle(.secondary)
            }
            Text("我在线搜到的真实做法、真人句和真人对话样本；打开就自动检查更新，不用重装 App。")
                .font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Text("已装 \(packs.batchCount) 批 / \(packs.lineCount) 句 / \(packs.dialogueCount) 段对话")
                    .font(.caption.weight(.medium))
                Spacer()
                Button {
                    Task { await refreshPack() }
                } label: {
                    Label("检查更新", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .disabled(packs.isChecking)
                Button {
                    let msg = packs.importText(UIPasteboard.general.string ?? "")
                    flash(msg)
                    if let p = plan { plan = LearnAgent.plan(raw: input, modeId: p.modeId) }
                } label: {
                    Label("粘贴导入", systemImage: "square.and.arrow.down")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }
            if !packs.updateState.isEmpty {
                Text(packs.updateState).font(.caption2).foregroundStyle(accent)
            }
            Text(packs.autoCheckText).font(.caption2).foregroundStyle(.secondary)
            Text("自动拉的是我筛过的包（真人做法，不是模型现编）；拉到不合规的句子会当场挡掉。")
                .font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .onAppear { Task { await autoRefresh() } }
    }

    private func autoRefresh() async {
        await packs.autoCheckIfDue()
        if !packs.updateState.isEmpty { flash(packs.updateState) }
        if let p = plan { plan = LearnAgent.plan(raw: input, modeId: p.modeId) }
    }

    private func refreshPack() async {
        let msg = await packs.checkForUpdate()
        if !msg.isEmpty { flash(msg) }
        if let p = plan { plan = LearnAgent.plan(raw: input, modeId: p.modeId) }
    }

    // MARK: - 训练面板

    private var trainingCard: some View {
        let recommend = LearnAgent.recommendTraining(limit: 4)
        let covered = store.modeCount
        let total = ModeSOP.allModesDetailed().count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("训练进度").font(.subheadline.weight(.semibold))
                Spacer()
                Text("覆盖 \(covered)/\(total) 个模式").font(.caption).foregroundStyle(.secondary)
            }
            if recommend.isEmpty {
                Text("常用模式都练到 6 句了，再教就是加厚。").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("点一条就切过去，贴一句真人原话教它：").font(.caption2).foregroundStyle(.secondary)
                ForEach(recommend, id: \.modeId) { s in
                    Button {
                        teachModeId = s.modeId
                        teachModeName = s.name
                        flash("已选「\(s.name)」，贴一句真人原话")
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("\(s.group) · \(s.name)").font(.caption)
                                Spacer()
                                Text("\(s.learned)/\(s.target)").font(.caption2).foregroundStyle(.secondary)
                            }
                            ProgressView(value: s.progress).tint(accent)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - 输入

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("对方说了什么 / 现在是什么场面")
                .font(.subheadline.weight(.semibold))
            TextEditor(text: $input)
                .frame(minHeight: 76)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if input.isEmpty {
                        Text("例：领导说今晚必须做完 / 亲戚问我一个月挣多少")
                            .font(.footnote).foregroundStyle(.tertiary)
                            .padding(.horizontal, 13).padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
            HStack(spacing: 10) {
                Button {
                    run()
                } label: {
                    Label("判场景并出句", systemImage: "sparkles")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)

                Button {
                    showPicker = true
                } label: {
                    Label("挑模式", systemImage: "square.grid.2x2")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - 结果

    private func planCard(_ p: LearnAgent.Plan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(p.badge).font(.footnote.weight(.semibold)).foregroundStyle(accent)
            Text(p.reason).font(.caption).foregroundStyle(.secondary)
            if packs.dialogueReply(modeId: p.modeId, input: input) != nil {
                Text("这段对话学过：第一句就是当时真人接的那句")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
            }
            if let head = LearnAgent.profileHead(modeId: p.modeId) {
                Text("你教过的常用开头：\(head)").font(.caption2).foregroundStyle(.secondary)
            }
            if !p.when.isEmpty {
                Text("何时用：\(p.when)").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(p.techs, id: \.self) { t in
                HStack(alignment: .top, spacing: 6) {
                    Text("技巧").font(.caption2.weight(.bold))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(accent)
                    Text(t).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Divider()
            ForEach(Array(p.replies.enumerated()), id: \.offset) { idx, line in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(idx + 1)")
                        .font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        .frame(width: 16, alignment: .leading)
                    Text(line).font(.body).textSelection(.enabled)
                    Spacer(minLength: 4)
                    Button {
                        copyLine(line)
                    } label: {
                        Image(systemName: "doc.on.doc").font(.footnote)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.vertical, 2)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - 教它一句

    private var teachCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("教它一句真人原话").font(.subheadline.weight(.semibold))
            Text("贴一句真人真说过的话（朋友、帖子、书里都行），它会把这句挂到对应模式上，下次优先用。")
                .font(.caption).foregroundStyle(.secondary)
            TextField("例：你先吃，凉了就不好吃了", text: $teachText)
                .textFieldStyle(.roundedBorder)
            HStack {
                TextField("来源（可不填）：朋友原话 / 微博 / 书", text: $teachSource)
                    .textFieldStyle(.roundedBorder)
                Button(teachModeName.isEmpty ? "选模式" : teachModeName) {
                    pickQuery = ""
                    showPicker = true
                }
                .font(.caption)
                .buttonStyle(.bordered)
            }
            Button {
                teach()
            } label: {
                Label("收进学习库", systemImage: "tray.and.arrow.down")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    // MARK: - 学过的句子

    @ViewBuilder
    private var learnedList: some View {
        if !store.items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("我教过的 \(store.count) 句").font(.subheadline.weight(.semibold))
                ForEach(store.items.prefix(20)) { item in
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.text).font(.footnote)
                            Text("\(item.modeName) · \(item.source)")
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Button {
                            store.remove(item.id)
                        } label: {
                            Image(systemName: "trash").font(.footnote).foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 3)
                }
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private var ruleCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("这个模式怎么学、怎么变").font(.subheadline.weight(.semibold))
            Text("· 判场景和智能模式用同一套判据，不会两边打架。")
            Text("· 只收真人说过的原话，超 30 字、带 AI 腔的会被挡回去。")
            Text("· 你教得越多、复制得越多，同一模式里这些句子排得越前。")
            Text("· 不联网、不自动编句；库里每句都带来源，能追。")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var pickerSheet: some View {
        NavigationStack {
            List {
                ForEach(filteredModes, id: \.id) { m in
                    Button {
                        teachModeId = m.id
                        teachModeName = m.name
                        showPicker = false
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(m.group) · \(m.name)").font(.subheadline)
                            Text(m.when).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
            }
            .searchable(text: $pickQuery, prompt: "搜模式名或场景")
            .navigationTitle("挑一个模式")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("取消") { showPicker = false }
                }
            }
        }
    }

    private var filteredModes: [(id: String, group: String, name: String, when: String)] {
        let all = ModeSOP.allModesDetailed()
        let q = pickQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return all }
        return all.filter { $0.name.contains(q) || $0.group.contains(q) || $0.when.contains(q) }
    }

    // MARK: - 动作

    /// 复制任何一句都会记进学习库：教过的加命中，没教过的自动收录
    private func copyLine(_ line: String) {
        UIPasteboard.general.string = line
        if store.items.contains(where: { $0.text == line }) {
            store.boost(line)
            flash("已复制，这句你用得多，往后排")
        } else if let mid = plan?.modeId, !mid.isEmpty,
                  store.absorb(line, modeId: mid,
                               modeName: ModeSOP.modeName(mid),
                               source: "你复制过（内置句）") == nil {
            flash("已复制，这句它记住了")
        } else {
            flash("已复制，发出去吧")
        }
    }

    private func run() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { flash("先说一句对方的话"); return }
        if let p = LearnAgent.plan(text) {
            plan = p
            if teachModeId.isEmpty {
                teachModeId = p.modeId
                teachModeName = ModeSOP.modeName(p.modeId)
            }
        } else {
            flash("这句还没判到模式，换个说法或手动挑一个")
        }
    }

    private func teach() {
        let mid = teachModeId.isEmpty ? (plan?.modeId ?? "") : teachModeId
        guard !mid.isEmpty else { flash("先挑一个模式"); return }
        if let reject = store.absorb(teachText, modeId: mid,
                                     modeName: ModeSOP.modeName(mid),
                                     source: teachSource) {
            flash(reject.rawValue)
            return
        }
        teachText = ""
        teachSource = ""
        if let p = LearnAgent.plan(raw: input, modeId: mid) { plan = p }
        flash("收好了，下次这个模式先用它")
    }

    private func flash(_ text: String) {
        withAnimation { hint = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation { if hint == text { hint = "" } }
        }
    }
}
