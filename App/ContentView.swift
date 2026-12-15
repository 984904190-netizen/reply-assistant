import SwiftUI
import PhotosUI

/// 主 App：与网页原型同款界面（黄色主题 / 聊天气泡 / 分组宫格 / 阶段条 / 全功能按钮）
struct ContentView: View {
    @State private var curGroupIdx = 0
    @State private var curMode: ModeItem? = PersonaStore.allGroups().first?.modes.first
    @State private var input = ""
    @State private var results: [String] = []
    @State private var status = ""
    @State private var generating = false
    @State private var showSettings = false
    @State private var showVoiceChanger = false
    @State private var showingResults = false
    @State private var history = SharedStore.historyMessages()
    @State private var stage = SharedStore.stage
    @State private var photoItem: PhotosPickerItem?

    private let db = PersonaStore.shared
    private let accent = Color(red: 1, green: 214/255, blue: 10/255)
    private let green  = Color(red: 149/255, green: 236/255, blue: 105/255)
    private let pink   = Color(red: 1, green: 122/255, blue: 162/255)
    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6),
                           GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    private var groups: [ModeGroup] { PersonaStore.allGroups() }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                chatArea
                Divider()
                inputBar
                if showingResults { resultsArea } else { keyboardPanel }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("回复助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        Button("🎙️") { showVoiceChanger = true }
                        Button("🎭") { showSettings = true }
                        Button("⚙️") { showSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showVoiceChanger) { VoiceChangerView() }
        }
        .navigationViewStyle(.stack)
    }

    // MARK: - 聊天气泡区

    private var chatArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if history.isEmpty {
                    Text("👆 输入「对方发来的消息」｜黑话模式粘贴要解析的话｜📷 发聊天截图｜💘 陪练")
                        .font(.footnote).foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 24).padding(.horizontal, 16)
                }
                ForEach(Array(history.enumerated()), id: \.offset) { _, m in
                    HStack {
                        if m.role == "me" { Spacer(minLength: 44) }
                        Text(m.text)
                            .font(.body)
                            .padding(.horizontal, 13).padding(.vertical, 10)
                            .background(m.role == "them" ? Color(.systemBackground) : green)
                            .foregroundColor(m.role == "them" ? .primary : Color(red: 0.1, green: 0.1, blue: 0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        if m.role == "them" { Spacer(minLength: 44) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 3)
                }
                Color.clear.frame(height: 1).id("bottom")
            }
            .onChange(of: history.map { "\($0.0)|\($0.1)" }.joined(separator: "\n")) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        .frame(maxHeight: 280)
    }

    // MARK: - 输入栏

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button { showSettings = true } label: {
                Text("⚙️").font(.system(size: 20))
            }
            TextField("对方的话 / 润色草稿 / 要解析的黑话…", text: $input)
                .textFieldStyle(.roundedBorder)
                .onSubmit(sendIncoming)
            Button(action: sendIncoming) {
                Text("➤").font(.system(size: 20, weight: .bold))
            }
            .frame(width: 42, height: 42)
            .background(green)
            .clipShape(Circle())
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color(.systemBackground))
    }

    // MARK: - 键盘面板（原型同款）

    private var keyboardPanel: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { idx, g in
                        Button {
                            curGroupIdx = idx
                            curMode = groups[idx].modes.first
                        } label: {
                            Text(g.name).font(.footnote).fontWeight(idx == curGroupIdx ? .bold : .regular)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(idx == curGroupIdx ? accent : Color.white.opacity(0.85))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }

            if groups.indices.contains(curGroupIdx) {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(groups[curGroupIdx].modes) { m in
                        Button {
                            curMode = m
                        } label: {
                            VStack(spacing: 2) {
                                Text(m.em).font(.system(size: 16))
                                Text(m.name).font(.system(size: 11))
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(curMode?.id == m.id ? accent : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .stroke(curMode?.id == m.id ? Color(red: 0.9, green: 0.72, blue: 0) : Color(.systemGray4), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(db.stages, id: \.self) { s in
                        Button {
                            stage = s
                            SharedStore.stage = s
                        } label: {
                            Text(s).font(.footnote)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(s == stage ? pink : Color.white)
                                .foregroundColor(s == stage ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
            }

            HStack(spacing: 6) {
                actionButton("🧹") { clearAll() }
                screenshotButton
                actionButton("📋") { pasteText() }
                Button {
                    generate(theirMsg: input.trimmingCharacters(in: .whitespacesAndNewlines))
                } label: {
                    Text(generating ? "生成中…" : "✨ 生成回复")
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .background(accent).clipShape(RoundedRectangle(cornerRadius: 12))
                .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                .disabled(generating || curMode == nil)
                actionButton("🔥", tint: Color(red: 1, green: 0.82, blue: 0.86)) { generate(theirMsg: "") }
                actionButton("💘", tint: Color(red: 1, green: 0.82, blue: 0.86)) { practice() }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .padding(.top, 8)
        .background(Color(red: 220/255, green: 223/255, blue: 227/255))
    }

    private func actionButton(_ title: String, tint: Color = Color.white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 18))
                .frame(width: 40, height: 44)
                .background(tint)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var screenshotButton: some View {
        if #available(iOS 16.0, *) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text("📷").font(.system(size: 18))
                    .frame(width: 40, height: 44)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .onChange(of: photoItem) { item in
                guard let item else { return }
                Task {
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let img = UIImage(data: data) else { return }
                    await MainActor.run { analyze(image: img) }
                }
            }
        } else {
            actionButton("📷") { status = "截图分析需要 iOS 16 以上" }
        }
    }

    // MARK: - 结果区

    private var resultsArea: some View {
        ScrollView {
            VStack(spacing: 8) {
                if !status.isEmpty {
                    Text(status).font(.footnote).foregroundColor(.secondary)
                }
                ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 8) {
                        Text(r).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                        Button("复制") {
                            UIPasteboard.general.string = r
                            SharedStore.appendHistory(role: "me", text: r)
                            history = SharedStore.historyMessages()
                            status = "已复制并记入上下文 → 去微信长按粘贴"
                        }
                        .font(.footnote)
                    }
                    .padding(12)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                Button("← 返回模式列表") {
                    showingResults = false
                    results = []
                    status = ""
                }
                .font(.footnote).padding(.top, 4)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
    }

    // MARK: - 动作

    private func sendIncoming() {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        SharedStore.appendHistory(role: "them", text: t)
        history = SharedStore.historyMessages()
        input = ""
    }

    private func clearAll() {
        SharedStore.clearHistory()
        history = []
        results = []
        status = "🧹 已清空（上下文记忆也清了）"
        showingResults = false
    }

    private func pasteText() {
        let s = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !s.isEmpty else {
            status = "📋 剪贴板没有文字"
            showingResults = true
            return
        }
        input = s
        SharedStore.appendHistory(role: "them", text: s)
        history = SharedStore.historyMessages()
        status = "📋 已粘贴并加入上下文，点 ✨ 生成"
        showingResults = true
    }

    private func generate(theirMsg: String) {
        guard let mode = curMode else { return }
        if !theirMsg.isEmpty {
            SharedStore.appendHistory(role: "them", text: theirMsg)
            history = SharedStore.historyMessages()
        }
        generating = true
        showingResults = true
        results = ["⏳ 生成中…"]
        status = ""
        let context = SharedStore.contextText(limit: 30)
        let curStage = stage
        Task {
            do {
                let replies: [String]
                if SharedStore.apiKey.isEmpty {
                    let pool = db.demos[mode.id] ?? db.genericDemo
                    replies = pool.isEmpty ? ["⚠️ 演示库为空，请在 ⚙️ 里配置 API Key"] : Array(pool.prefix(3))
                } else {
                    replies = try await APIClient.generate(mode: mode, context: context,
                                                           theirMsg: theirMsg, stage: curStage)
                }
                await MainActor.run { results = replies; generating = false }
            } catch {
                await MainActor.run { status = "❌ \(error.localizedDescription)"; generating = false }
            }
        }
    }

    private func practice() {
        generating = true
        showingResults = true
        results = ["💘 陪练中…"]
        Task {
            do {
                let r = try await APIClient.practice(context: SharedStore.contextText(limit: 8),
                                                     theirMsg: input, stage: stage)
                await MainActor.run { results = r; generating = false }
            } catch {
                await MainActor.run { status = "❌ \(error.localizedDescription)"; generating = false }
            }
        }
    }

    private func analyze(image: UIImage) {
        let scale = min(1, 1024 / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        guard let data = resized.jpegData(compressionQuality: 0.7) else { return }
        generating = true
        showingResults = true
        results = ["📷 截图分析中…"]
        Task {
            do {
                let r = try await APIClient.analyzeScreenshot(base64: data.base64EncodedString(), stage: stage)
                await MainActor.run { results = r; generating = false }
            } catch {
                await MainActor.run { status = "❌ \(error.localizedDescription)"; generating = false }
            }
        }
    }
}
