import SwiftUI
import PhotosUI

/// 主 App：精致版黄色主题 / 聊天气泡 / 分组宫格 / 阶段条 / 全功能按钮
/// 设计系统见 App/DesignSystem.swift，全部功能逻辑与改动前一致。
struct ContentView: View {
    @State private var curGroupIdx = 0
    @State private var curMode: ModeItem? = PersonaStore.allGroups().first?.modes.first
    @State private var input = ""
    @State private var results: [String] = []
    @State private var status = ""
    @State private var generating = false
    @State private var showSettings = false
    @State private var showQuoteLibrary = false
    @State private var showHandbook = false
    @State private var showVoiceChanger = false
    @State private var showKeyboardHelp = false
    @State private var showGuide = false
    @State private var panelOpen = false
    @AppStorage("guide_seen_v99") private var guideSeen = false
    @State private var showingResults = false
    @State private var history = SharedStore.historyMessages()
    @State private var stage = SharedStore.stage
    @State private var smartOn = SharedStore.smartOn
    @State private var photoItem: PhotosPickerItem?

    private let db = PersonaStore.shared
    private let ds = DesignSystem.shared
    private let columns = [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9),
                           GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)]

    private var groups: [ModeGroup] { PersonaStore.allGroups() }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                chatArea
                inputBar
                if showingResults { resultsArea } else { keyboardPanel }
            }
            .background(ds.pageBg.ignoresSafeArea())
            .navigationTitle("回复助手")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 10) {
                        toolbarIcon("❓") { showGuide = true }
                        toolbarIcon("🎙️") { showVoiceChanger = true }
                        Menu {
                            Button("📖 接话手册") { showHandbook = true }
                            Button("📚 句子库") { showQuoteLibrary = true }
                            Button("⌨️ 键盘启用检测") { showKeyboardHelp = true }
                        } label: {
                            Text("⋯").font(.system(size: 17, weight: .bold))
                                .frame(width: 34, height: 34)
                                .background(ds.card)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(ds.hairline, lineWidth: 1))
                                .shadow(color: ds.shadowColor, radius: 4, x: 0, y: 2)
                        }
                        toolbarIcon("⚙️") { showSettings = true }
                    }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showQuoteLibrary) { QuoteLibraryView() }
            .sheet(isPresented: $showHandbook) { HandbookView() }
            .sheet(isPresented: $showGuide) { GuideView() }
            .sheet(isPresented: $showVoiceChanger) { VoiceChangerView() }
            .onAppear {
                // 第一次进来先把用法讲清楚，之后不再打扰
                if !guideSeen {
                    guideSeen = true
                    showGuide = true
                }
            }
            .alert("键盘启用检测", isPresented: $showKeyboardHelp) {
                Button("去系统设置添加") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("知道了", role: .cancel) {}
            } message: {
                Text(keyboardInstalled
                     ? "✅ 系统里已检测到第三方键盘。\n\n若「添加新键盘」列表里没有「嘴替键盘」，请回到微信输入框点键盘左上角 ⌨️ 图标切换。"
                     : "⚠️ 系统里没有检测到任何第三方键盘。\n\n请到 设置 → 通用 → 键盘 → 键盘 → 添加新键盘，看是否有「嘴替键盘」。\n\n如果列表里根本没有它——说明签名工具（全能签）没有把键盘扩展签进安装包，主 App 能装但键盘不会显示。这种情况需要换签名方式。")
            }
        }
        .navigationViewStyle(.stack)
        .accentColor(ds.ink)
    }

    private func toolbarIcon(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(icon).font(.system(size: 17))
                .frame(width: 34, height: 34)
                .background(ds.card)
                .clipShape(Circle())
                .overlay(Circle().stroke(ds.hairline, lineWidth: 1))
                .shadow(color: ds.shadowColor, radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }

    /// 系统里是否已启用第三方键盘（系统自带的不计入）
    private var keyboardInstalled: Bool {
        let systemBundles = ["com.apple.keyboard", "com.apple.PassbookKeyboard",
                             "com.apple.CharacterPaletteIM", "com.apple.DictationIM"]
        return UITextInputMode.activeInputModes.contains { mode in
            let id = (mode.value(forKey: "identifier") as? String) ?? ""
            return !id.isEmpty && !systemBundles.contains { id.hasPrefix($0) }
        }
    }

    // MARK: - 聊天气泡区

    private var chatArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                if history.isEmpty {
                    emptyHint
                }
                ForEach(Array(history.enumerated()), id: \.offset) { _, m in
                    bubble(role: m.role, text: m.text)
                }
                Color.clear.frame(height: 1).id("bottom")
            }
            .onChange(of: history.map { "\($0.0)|\($0.1)" }.joined(separator: "\n")) { _ in
                withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
            }
        }
        // 空间紧张时优先压缩聊天区，保证下方模式宫格稳定可见
        .frame(maxHeight: 200)
        .layoutPriority(-1)
    }

    private var emptyHint: some View {
        VStack(spacing: 9) {
            ZStack {
                Circle().fill(ds.accent.opacity(0.20)).frame(width: 46, height: 46)
                Text("💬").font(.system(size: 23))
            }
            Text("把对方发来的消息粘贴到下面").font(.subheadline.weight(.semibold))
            Text("黑话模式可粘贴要解析的话 · 📷 可发聊天截图 · 💘 陪练开聊")
                .font(.caption2).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10).padding(.horizontal, 24)
    }

    private func bubble(role: String, text: String) -> some View {
        let isMe = role == "me"
        return HStack(alignment: .bottom, spacing: 8) {
            if !isMe {
                avatar(for: role)
            } else {
                Spacer(minLength: 44)
            }
            Text(text)
                .font(.body)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(isMe ? AnyView(ds.greenGradient) : AnyView(ds.card))
                .foregroundColor(isMe ? ds.ink : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: ds.shadowColor, radius: 5, x: 0, y: 2)
                .contextMenu {
                    Button("复制") { UIPasteboard.general.string = text }
                }
            if isMe {
                avatar(for: role)
            } else {
                Spacer(minLength: 44)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 3)
    }

    private func avatar(for role: String) -> some View {
        let isMe = role == "me"
        return ZStack {
            Circle().fill(isMe ? ds.accent : ds.pink.opacity(0.22))
            Text(isMe ? "我" : "他").font(.system(size: 12, weight: .bold))
                .foregroundColor(isMe ? ds.ink : ds.pink)
        }
        .frame(width: 28, height: 28)
    }

    // MARK: - 输入栏

    private var inputBar: some View {
        HStack(spacing: 10) {
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 17))
                    .foregroundColor(.secondary)
                    .frame(width: 38, height: 38)
                    .background(ds.fieldBg)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)

            TextField("对方的话 / 润色草稿 / 要解析的黑话…", text: $input)
                .font(.body)
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(ds.fieldBg)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ds.hairline, lineWidth: 1))
                .onSubmit(sendAndGenerate)

            Button(action: sendAndGenerate) {
                Image(systemName: "arrow.up").font(.system(size: 19, weight: .bold))
                    .foregroundColor(ds.ink)
                    .frame(width: 42, height: 42)
                    .background(ds.accentGradient)
                    .clipShape(Circle())
                    .shadow(color: ds.accent.opacity(0.5), radius: 7, x: 0, y: 3)
            }
            .buttonStyle(.plain)
            .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(ds.card)
    }

    // MARK: - 模式摘要条（主屏只留这一行，点开才展开宫格）

    private var modeSummary: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { panelOpen.toggle() }
        } label: {
            HStack(spacing: 9) {
                Text(smartOn ? "🪄" : (curMode?.em ?? "🎛")).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 1) {
                    Text(smartOn ? "智能模式" : (curMode?.name ?? "选一个模式"))
                        .font(.footnote.weight(.semibold)).foregroundColor(ds.ink)
                    Text(subTitle).font(.caption2).foregroundColor(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 6)
                Text(panelOpen ? "收起" : "换模式")
                    .font(.caption2.weight(.semibold)).foregroundColor(ds.accentDeep)
                Image(systemName: panelOpen ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .bold)).foregroundColor(ds.accentDeep)
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(ds.card)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(ds.hairline, lineWidth: 1))
            .shadow(color: ds.shadowColor, radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 2)
    }

    private var subTitle: String {
        if smartOn { return "粘对方的话，发出去就自动出句" }
        guard let m = curMode else { return "点开挑一个场合" }
        let w = ModeSOP.when(m.id)
        return w.isEmpty ? m.desc : w
    }

    // MARK: - 键盘面板（精致版）

    private var keyboardPanel: some View {
        VStack(spacing: 0) {
            modeSummary
            if panelOpen {
            // 分组标签
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { idx, g in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                curGroupIdx = idx
                                curMode = groups[idx].modes.first
                            }
                        } label: {
                            Text(g.name)
                                .font(.footnote.weight(idx == curGroupIdx ? .bold : .medium))
                                .foregroundColor(idx == curGroupIdx ? ds.ink : .secondary)
                                .padding(.horizontal, 13).padding(.vertical, 8)
                                .background(idx == curGroupIdx ? AnyView(ds.accentGradient) : AnyView(ds.card))
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(idx == curGroupIdx ? ds.accentDeep : ds.hairline, lineWidth: idx == curGroupIdx ? 1.5 : 1))
                                .shadow(color: idx == curGroupIdx ? ds.accent.opacity(0.35) : ds.shadowColor,
                                        radius: idx == curGroupIdx ? 6 : 3, x: 0, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.top, 10).padding(.bottom, 8)

            // 模式宫格（固定高度 + 垂直滚动，避免被聊天区挤压到消失）
            if groups.indices.contains(curGroupIdx) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: columns, spacing: 9) {
                        ForEach(groups[curGroupIdx].modes) { m in
                            modeCell(m)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 2)
                }
                .frame(height: 168)
                .layoutPriority(1)
            }

            // 阶段条（只在手动模式、展开面板时出现）
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(db.stages, id: \.self) { s in
                        Button {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                stage = s
                                SharedStore.stage = s
                            }
                        } label: {
                            HStack(spacing: 4) {
                                if s == stage { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                                Text(s).font(.caption.weight(s == stage ? .bold : .medium))
                            }
                            .foregroundColor(s == stage ? .white : ds.ink)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(s == stage ? AnyView(ds.pinkGradient) : AnyView(ds.card))
                            .clipShape(Capsule())
                            .shadow(color: s == stage ? ds.pink.opacity(0.35) : ds.shadowColor, radius: 4, x: 0, y: 2)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.top, 4).padding(.bottom, 10)
            }

            // 操作栏（只留高频：粘贴 / 截图 / 智能开关 / 出句 / 更多）
            HStack(spacing: 8) {
                screenshotButton
                squareAction("📋", tint: ds.card) { pasteText() }
                Button {
                    smartOn.toggle()
                    SharedStore.smartOn = smartOn
                } label: {
                    Text(smartOn ? "🪄 ✓" : "🪄")
                        .font(.subheadline.bold())
                        .frame(minWidth: 46, minHeight: 46)
                        .foregroundColor(smartOn ? .white : ds.ink)
                        .background(smartOn ? AnyShapeStyle(ds.pinkGradient) : AnyShapeStyle(ds.card))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(smartOn ? ds.pink.opacity(0.4) : ds.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button {
                    generate(theirMsg: input.trimmingCharacters(in: .whitespacesAndNewlines))
                } label: {
                    HStack(spacing: 6) {
                        if generating { ProgressView().progressViewStyle(.circular).tint(ds.ink) }
                        Text(generating ? "生成中…" : (smartOn ? "🪄 智能回复" : "生成回复"))
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundColor(ds.ink)
                    .background(ds.accentGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .shadow(color: ds.accent.opacity(0.5), radius: 8, x: 0, y: 3)
                }
                .buttonStyle(.plain)
                .disabled(generating || (!smartOn && curMode == nil))
                .opacity((!smartOn && curMode == nil) ? 0.5 : 1)
                Menu {
                    Button("🔥 热门灵感") { generate(theirMsg: "") }
                    Button("🧹 清空上下文") { clearAll() }
                    Button("💘 练习一句") { practice() }
                    Button("📖 接话手册") { showHandbook = true }
                    Button("❓ 使用说明") { showGuide = true }
                } label: {
                    Text("⋯").font(.system(size: 18, weight: .bold))
                        .frame(width: 42, height: 46)
                        .background(ds.card)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(ds.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .background(ds.panelBg)
    }

    private func modeCell(_ m: ModeItem) -> some View {
        let selected = curMode?.id == m.id
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                curMode = m
                panelOpen = false      // 选完就收起，主屏保持干净
            }
        } label: {
            VStack(spacing: 4) {
                Text(m.em).font(.system(size: 20))
                Text(m.name).font(.system(size: 11, weight: selected ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .foregroundColor(selected ? ds.ink : .primary)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(selected ? AnyView(ds.accentGradient) : AnyView(ds.card))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(selected ? ds.accentDeep : ds.hairline, lineWidth: selected ? 2 : 1))
            .shadow(color: selected ? ds.accent.opacity(0.4) : ds.shadowColor, radius: selected ? 7 : 4, x: 0, y: 2)
            .scaleEffect(selected ? 1.02 : 1)
        }
        .buttonStyle(.plain)
    }

    private func squareAction(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 18))
                .frame(width: 42, height: 46)
                .background(tint)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(ds.hairline, lineWidth: 1))
                .shadow(color: ds.shadowColor, radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var screenshotButton: some View {
        if #available(iOS 16.0, *) {
            PhotosPicker(selection: $photoItem, matching: .images) {
                Text("📷").font(.system(size: 18))
                    .frame(width: 42, height: 46)
                    .background(ds.card)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .stroke(ds.hairline, lineWidth: 1))
                    .shadow(color: ds.shadowColor, radius: 4, x: 0, y: 2)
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
            squareAction("📷", tint: ds.card) { status = "截图分析需要 iOS 16 以上" }
        }
    }

    // MARK: - 结果区

    private var resultsArea: some View {
        ScrollView {
            VStack(spacing: 10) {
                if !status.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill").font(.caption)
                        Text(status).font(.caption)
                    }
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(results.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 10) {
                        Text(r).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                        if !r.hasPrefix("🪄") && !r.hasPrefix("⚠️") && !r.hasPrefix("❌") && !r.hasPrefix("⏳") {
                            Button {
                                let res = SmartReply.learnReply(text: r, input: input)
                                status = res.ok ? "👍 已学会这句，下次优先推荐" : "这句暂不能学习：\(res.reason)"
                            } label: {
                                Text("👍").font(.caption)
                                    .padding(.horizontal, 8).padding(.vertical, 7)
                                    .background(Color(.systemGray6))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            UIPasteboard.general.string = r
                            SharedStore.appendHistory(role: "me", text: r)
                            history = SharedStore.historyMessages()
                            status = "已复制并记入上下文 → 去微信长按粘贴"
                        } label: {
                            Text("复制").font(.caption.bold())
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(ds.accentGradient)
                                .foregroundColor(ds.ink)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(ds.card)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .shadow(color: ds.shadowColor, radius: 5, x: 0, y: 2)
                }
                HStack(spacing: 14) {
                    Button("🔄 换一批") {
                        generate(theirMsg: input.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    .font(.caption.bold()).foregroundColor(ds.accentDeep).padding(.top, 4)
                    Button("← 返回模式列表") {
                        showingResults = false
                        results = []
                        status = ""
                    }
                    .font(.caption).foregroundColor(.secondary).padding(.top, 4)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        }
    }

    // MARK: - 动作

    /// 发完话直接出句：一步到底，不用再点「生成」
    private func sendAndGenerate() {
        let t = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        input = ""
        generate(theirMsg: t)
    }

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
        status = "📋 已粘贴，直接出句"
        generate(theirMsg: s)
    }

    private func generate(theirMsg: String) {
        if !theirMsg.isEmpty {
            // 同一条话只记一次，避免重复累加上下文
            let last = history.last(where: { $0.role == "them" })?.text
            if last != theirMsg {
                SharedStore.appendHistory(role: "them", text: theirMsg)
                history = SharedStore.historyMessages()
            }
        }
        // 🪄 智能识别：自动识别关系+意图，检索真实话术（离线可用）
        if smartOn {
            var input = theirMsg
            if input.isEmpty { input = history.last(where: { $0.role == "them" })?.text ?? "" }
            guard !input.isEmpty else {
                status = "🪄 请先输入对方的话，再点智能回复"
                return
            }
            // 🎯 恋爱场景走固定 SOP（硬指标）：判阶段 → 判情绪 → 红线过滤，优先级高于通用检索
            if let love = LoveEngine.plan(input) {
                showingResults = true
                status = ""
                generating = false
                results = [love.badge] + love.replies
                return
            }
            // 🧠 智能模式：145 个模式按关键词猜，命中就出该模式的本地句子（离线、免费）
            if let mo = ModeSOP.planSmart(input) {
                showingResults = true
                status = ""
                generating = false
                results = [mo.badge] + mo.replies
                return
            }
            // 🧩 非恋爱场景走通用接话 SOP：判模式 → 判语气 → 禁词/长度过滤
            if let gen = GeneralEngine.plan(input) {
                showingResults = true
                status = ""
                generating = false
                results = [gen.badge] + gen.replies
                return
            }
            generating = true
            showingResults = true
            results = ["⏳ 智能识别中…"]
            status = ""
            Task {
                let out = await APIClient.smartGenerate(text: input)
                await MainActor.run {
                    results = out.replies.isEmpty
                        ? [out.badge, "没匹配到合适的回复——把人物关系和对方原话说清楚再试"]
                        : [out.badge] + out.replies
                    generating = false
                }
            }
            return
        }
        guard let mode = curMode else { return }
        // 🧩 模式话术 SOP（硬指标）：选中模式命中本地模式库就先出本地句子，离线可用、不烧 API
        if let ms = ModeSOP.plan(modeId: mode.id, hint: theirMsg) {
            showingResults = true
            status = ""
            generating = false
            results = [ms.badge] + ms.replies
            return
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
                    let r = PersonaStore.replies(id: mode.id, n: 3)
                    replies = r.isEmpty ? ["⚠️ 演示库为空，请在 ⚙️ 里配置 API Key"] : r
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
