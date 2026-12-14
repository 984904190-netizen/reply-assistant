import SwiftUI

struct ContentView: View {
    @State private var curGroupIdx = 0
    @State private var curMode = PersonaStore.shared.groups.first?.modes.first
    @State private var input = ""
    @State private var results: [String] = []
    @State private var status = ""
    @State private var generating = false
    @State private var showSettings = false
    @State private var history = SharedStore.historyMessages()
    @State private var stage = SharedStore.stage

    private let db = PersonaStore.shared
    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                stageBar
                Divider()
                chatArea
                Divider()
                modeArea
                inputBar
                resultArea
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("嘴替助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button("🔥主动撩") { generate(proactive: true) }
                            .font(.footnote)
                        Button("⚙️") { showSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: 亲密度阶段条（对标可可键盘「情感语气」）
    private var stageBar: some View {
        Picker("阶段", selection: Binding(get: { stage }, set: { stage = $0; SharedStore.stage = $0 })) {
            ForEach(db.stages, id: \.self) { Text($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onChange(of: stage) { _ in }
    }

    // MARK: 聊天模拟区
    private var chatArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if history.isEmpty {
                    Text("输入对方发来的消息开始模拟\n（键盘会共享这里最近30条上下文）")
                        .font(.footnote).foregroundColor(.secondary)
                        .padding(.top, 30)
                }
                ForEach(Array(history.enumerated()), id: \.offset) { _, m in
                    HStack {
                        if m.role == "me" { Spacer(minLength: 60) }
                        Text(m.text)
                            .padding(10)
                            .background(m.role == "them" ? Color(.systemBackground) : Color.green.opacity(0.85))
                            .foregroundColor(m.role == "them" ? .primary : .white)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        if m.role == "them" { Spacer(minLength: 60) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 3)
                }
                Color.clear.frame(height: 1).id("bottom")
            }
            .onChange(of: history.map { "\($0.0)|\($0.1)" }.joined(separator: "\n")) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .frame(maxHeight: 220)
    }

    // MARK: 模式选择区
    private var modeArea: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(db.groups.enumerated()), id: \.offset) { idx, g in
                        Button(g.name) { curGroupIdx = idx }
                            .font(.footnote)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(idx == curGroupIdx ? Color.blue : Color(.secondarySystemBackground))
                            .foregroundColor(idx == curGroupIdx ? .white : .primary)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 12)
            }
            if let group = db.groups.indices.contains(curGroupIdx) ? db.groups[curGroupIdx] : nil {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(group.modes) { m in
                        Button {
                            curMode = m
                        } label: {
                            VStack(spacing: 2) {
                                Text(m.em).font(.title3)
                                Text(m.name).font(.system(size: 11))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(curMode?.id == m.id ? Color.blue.opacity(0.18) : Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: 输入 + 生成
    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("输入对方发来的消息", text: $input)
                .textFieldStyle(.roundedBorder)
                .onSubmit(sendIncoming)
            Button("发送", action: sendIncoming)
            Button {
                generate(proactive: false)
            } label: {
                if generating { ProgressView() } else { Text("✨生成") }
            }
            .buttonStyle(.borderedProminent)
            .disabled(curMode == nil || generating)
        }
        .padding(12)
    }

    // MARK: 结果区
    private var resultArea: some View {
        Group {
            if !status.isEmpty {
                Text(status).font(.footnote).foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            ForEach(Array(results.enumerated()), id: \.offset) { i, r in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(i + 1)").font(.caption.bold()).foregroundColor(.blue).padding(.top, 3)
                    Text(r).font(.subheadline)
                    Spacer()
                    Button("复制") {
                        UIPasteboard.general.string = r
                        SharedStore.appendHistory(role: "me", text: r)
                        history = SharedStore.historyMessages()
                        status = "已复制并记入上下文 → 去微信长按粘贴"
                    }
                    .font(.footnote)
                }
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 12).padding(.vertical, 2)
            }
            if !results.isEmpty {
                Text("💡 也可直接切到「嘴替键盘」，选中模式点✨即可在微信里直接生成插入")
                    .font(.caption2).foregroundColor(.secondary).padding(.horizontal, 12)
            }
        }
        .padding(.bottom, 8)
    }

    // MARK: 动作
    private func sendIncoming() {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        SharedStore.appendHistory(role: "them", text: t)
        history = SharedStore.historyMessages()
        input = ""
    }

    private func generate(proactive: Bool) {
        guard let mode = curMode else { return }
        generating = true
        results = []
        status = "生成中…"
        let theirMsg = proactive ? "" : input.trimmingCharacters(in: .whitespacesAndNewlines)
        let context = SharedStore.contextText(limit: 30)
        let curStage = stage
        Task {
            do {
                let replies: [String]
                if SharedStore.apiKey.isEmpty {
                    // 无 Key：内置演示文案
                    replies = db.demos[mode.id] ?? db.genericDemo
                    status = "（演示模式：未配置 API Key，在设置里填写后可用全部 108 个模式）"
                } else {
                    replies = try await APIClient.generate(mode: mode, context: context, theirMsg: theirMsg, stage: curStage)
                    status = ""
                }
                results = replies
            } catch {
                status = "生成失败：\(error.localizedDescription)"
            }
            generating = false
        }
    }
}
