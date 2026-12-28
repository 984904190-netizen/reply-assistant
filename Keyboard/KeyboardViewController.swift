import UIKit

/// 嘴替键盘：原型同款黄色主题 + 14 分组模式库 + 🧹📷📋✨🔥💘 全入口
class KeyboardViewController: UIInputViewController {

    private var curGroupIdx = 0
    private var curMode: ModeItem?
    private var results: [String] = []
    private var showingResults = false
    private var showingSettings = false
    private var showingTyping = false          // 全拼输入面板
    private var lastBadge = ""                 // 最近一次智能识别的关系/模式徽标
    private var lastAction: (() -> Void)? = nil  // 结果页「换一批」用，重新执行上次生成
    private lazy var typingPanel: TypingPanel = {
        let p = TypingPanel()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.onAction = { [weak self] act in self?.handleTyping(act) }
        return p
    }()

    private let container = UIStackView()
    private var heightConstraint: NSLayoutConstraint!

    private let ds     = DesignSystemUIKit.shared
    private let accent = DesignSystemUIKit.shared.accent
    private let pink   = DesignSystemUIKit.shared.pink
    private let kbBg   = DesignSystemUIKit.shared.panelBg

    private var groups: [ModeGroup] { PersonaStore.allGroups() }
    private var stage: String { SharedStore.stage }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        // iOS 27 备忘录/短信切换键盘时会查询键盘主语言，缺失会抛 "key cannot be nil" 闪退
        primaryLanguage = "zh-Hans"
        curMode = groups.first?.modes.first
        setupUI()
    }

    private func setupUI() {
        view.backgroundColor = kbBg
        container.axis = .vertical
        container.spacing = 6
        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)

        heightConstraint = view.heightAnchor.constraint(equalToConstant: 380)
        heightConstraint.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 6),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            heightConstraint
        ])
        typingPanel.translatesAutoresizingMaskIntoConstraints = false
        typingPanel.onAction = { [weak self] act in self?.handleTyping(act) }
        render()
    }

    private func handleTyping(_ act: TypingPanel.Action) {
        switch act {
        case .insertText(let t):
            textDocumentProxy.insertText(t)
        case .deleteBackward:
            textDocumentProxy.deleteBackward()
        case .newline:
            textDocumentProxy.insertText("\n")
        case .switchToModes:
            showingTyping = false
            render()
        case .toggleChinese:
            break
        }
    }

    // MARK: - 整体渲染

    private func render() {
        container.arrangedSubviews.forEach { $0.removeFromSuperview() }
        container.addArrangedSubview(makeTopBar())

        if showingTyping {
            container.addArrangedSubview(typingPanel)
        } else if showingSettings {
            container.addArrangedSubview(makeSettings())
        } else if showingResults {
            container.addArrangedSubview(makeResults())
        } else {
            container.addArrangedSubview(makeTabs())
            container.addArrangedSubview(makeGrid())
            container.addArrangedSubview(makeStageRow())
            container.addArrangedSubview(makeActions())
        }
        updateHeight()
    }

    /// 打字面板比模式面板需要更多纵向空间（候选条 + 4 行字母键）。
    private func updateHeight() {
        let h: CGFloat = showingTyping ? 344 : 380
        heightConstraint.constant = h
    }

    private func button(_ title: String, action: Selector, tag: Int = 0) -> UIButton {
        let b = PressButton(type: .system)
        b.setTitle(title, for: .normal)
        b.tag = tag
        b.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        b.backgroundColor = ds.card
        b.setTitleColor(ds.ink, for: .normal)
        b.layer.cornerRadius = 10
        b.layer.cornerCurve = .continuous
        b.layer.borderColor = ds.hairline.cgColor
        b.layer.borderWidth = 1
        ds.applyCardShadow(to: b.layer, radius: 3, opacity: 0.07)
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    private func makeTopBar() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        if needsInputModeSwitchKey {
            let globe = button("🌐", action: #selector(tapGlobe))
            globe.widthAnchor.constraint(equalToConstant: 36).isActive = true
            row.addArrangedSubview(globe)
        }
        let mode = button(curMode.map { "\($0.em) \($0.name)" } ?? "选模式", action: #selector(tapModeToggle))
        mode.titleLabel?.font = .systemFont(ofSize: 14, weight: .semibold)
        mode.backgroundColor = ds.accentSoft
        mode.layer.borderColor = ds.accent.cgColor
        row.addArrangedSubview(mode)
        let diag = button("📖", action: #selector(tapContext))
        diag.widthAnchor.constraint(equalToConstant: 36).isActive = true
        row.addArrangedSubview(diag)
        let smart = button(SharedStore.smartOn ? "🪄✓" : "🪄", action: #selector(tapSmart))
        smart.widthAnchor.constraint(equalToConstant: 36).isActive = true
        smart.accessibilityIdentifier = "smartToggle"
        if SharedStore.smartOn {
            smart.backgroundColor = pink
            smart.setTitleColor(.white, for: .normal)
        }
        row.addArrangedSubview(smart)
        let kb = button(showingTyping ? "😎" : "⌨️", action: #selector(tapTypingToggle))
        kb.widthAnchor.constraint(equalToConstant: 36).isActive = true
        kb.accessibilityIdentifier = "typingToggle"
        row.addArrangedSubview(kb)
        let gear = button("⚙️", action: #selector(tapSettings))
        gear.widthAnchor.constraint(equalToConstant: 36).isActive = true
        row.addArrangedSubview(gear)
        let done = button("完成", action: #selector(tapDone))
        done.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        done.backgroundColor = ds.ink
        done.setTitleColor(.white, for: .normal)
        done.layer.borderColor = UIColor.clear.cgColor
        done.widthAnchor.constraint(equalToConstant: 54).isActive = true
        row.addArrangedSubview(done)
        return row
    }

    private func makeTabs() -> UIView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        for (idx, g) in groups.enumerated() {
            let b = button(g.name, action: #selector(tapGroup(_:)), tag: idx)
            if idx == curGroupIdx {
                b.backgroundColor = accent
                b.setTitleColor(ds.ink, for: .normal)
                b.titleLabel?.font = .boldSystemFont(ofSize: 13)
                b.layer.borderColor = UIColor(red: 0.9, green: 0.72, blue: 0, alpha: 1).cgColor
                ds.applyCardShadow(to: b.layer, radius: 5, opacity: 0.16)
            }
            b.heightAnchor.constraint(equalToConstant: 32).isActive = true
            row.addArrangedSubview(b)
        }
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: scroll.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            row.heightAnchor.constraint(equalToConstant: 30),
            scroll.heightAnchor.constraint(equalToConstant: 30)
        ])
        return scroll
    }

    private func makeGrid() -> UIView {
        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 6
        let modes = groups.indices.contains(curGroupIdx) ? groups[curGroupIdx].modes : []
        var row: UIStackView?
        for (i, m) in modes.enumerated() {
            if i % 4 == 0 {
                let r = UIStackView()
                r.axis = .horizontal
                r.spacing = 6
                r.distribution = .fillEqually
                grid.addArrangedSubview(r)
                row = r
            }
            let b = button("\(m.em)\n\(m.name)", action: #selector(tapMode(_:)))
            b.titleLabel?.numberOfLines = 2
            b.titleLabel?.font = .systemFont(ofSize: 11)
            b.heightAnchor.constraint(equalToConstant: 46).isActive = true
            if curMode?.id == m.id {
                b.backgroundColor = accent
                b.titleLabel?.font = .boldSystemFont(ofSize: 11)
                b.layer.borderColor = UIColor(red: 0.9, green: 0.72, blue: 0, alpha: 1).cgColor
                b.layer.borderWidth = 2
                ds.applyCardShadow(to: b.layer, radius: 6, opacity: 0.18)
            }
            b.accessibilityIdentifier = "mode:\(m.id)"
            row?.addArrangedSubview(b)
        }
        if let r = row { while r.arrangedSubviews.count < 4 { r.addArrangedSubview(UIView()) } }
        return grid
    }

    private func makeStageRow() -> UIView {
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        for s in PersonaStore.shared.stages {
            let b = button(s, action: #selector(tapStage(_:)))
            b.layer.cornerRadius = 14
            b.layer.cornerCurve = .continuous
            if s == stage {
                b.backgroundColor = pink
                b.setTitleColor(.white, for: .normal)
                b.titleLabel?.font = .boldSystemFont(ofSize: 13)
                b.layer.borderColor = UIColor.clear.cgColor
                ds.applyCardShadow(to: b.layer, radius: 5, opacity: 0.20)
            }
            b.heightAnchor.constraint(equalToConstant: 30).isActive = true
            row.addArrangedSubview(b)
        }
        scroll.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: scroll.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroll.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroll.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: scroll.trailingAnchor),
            row.heightAnchor.constraint(equalToConstant: 28),
            scroll.heightAnchor.constraint(equalToConstant: 28)
        ])
        return scroll
    }

    private func makeActions() -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        for (t, a) in [("🧹", #selector(tapClear)), ("📷", #selector(tapScreenshot)), ("📋", #selector(tapPaste))] {
            let b = button(t, action: a)
            b.titleLabel?.font = .systemFont(ofSize: 18)
            b.widthAnchor.constraint(equalToConstant: 40).isActive = true
            b.heightAnchor.constraint(equalToConstant: 44).isActive = true
            row.addArrangedSubview(b)
        }
        let gen = button(SharedStore.smartOn ? "🪄 智能回复" : "✨ 生成回复", action: #selector(tapGenerate))
        gen.accessibilityIdentifier = "generate"
        gen.backgroundColor = accent
        gen.setTitleColor(ds.ink, for: .normal)
        gen.titleLabel?.font = .boldSystemFont(ofSize: 15)
        gen.layer.borderColor = UIColor(red: 0.9, green: 0.72, blue: 0, alpha: 1).cgColor
        gen.layer.borderWidth = 1.5
        ds.applyCardShadow(to: gen.layer, radius: 7, opacity: 0.20)
        gen.heightAnchor.constraint(equalToConstant: 46).isActive = true
        row.addArrangedSubview(gen)
        for (t, a) in [("🔥", #selector(tapProactive)), ("💘", #selector(tapPractice))] {
            let b = button(t, action: a)
            b.backgroundColor = ds.pinkSoft
            b.layer.borderColor = ds.pink.withAlphaComponent(0.35).cgColor
            b.titleLabel?.font = .systemFont(ofSize: 18)
            b.widthAnchor.constraint(equalToConstant: 40).isActive = true
            b.heightAnchor.constraint(equalToConstant: 46).isActive = true
            row.addArrangedSubview(b)
        }
        // ⌨️ 打字：切到全拼输入面板
        let type = button("⌨️", action: #selector(tapTypingToggle))
        type.accessibilityIdentifier = "openTyping"
        type.titleLabel?.font = .systemFont(ofSize: 18)
        type.widthAnchor.constraint(equalToConstant: 40).isActive = true
        type.heightAnchor.constraint(equalToConstant: 46).isActive = true
        row.addArrangedSubview(type)
        return row
    }

    private func makeResults() -> UIView {
        let box = UIStackView()
        box.axis = .vertical
        box.spacing = 6
        let hint = UILabel()
        hint.text = results.isEmpty ? "点顶部模式名返回模式列表" : (lastBadge.isEmpty ? "点「插入」直接发到输入框 · 可连续插入/换一批" : lastBadge)
        hint.font = .systemFont(ofSize: 10)
        hint.textColor = .gray
        hint.numberOfLines = 1
        hint.lineBreakMode = .byTruncatingHead
        box.addArrangedSubview(hint)

        for (i, r) in results.enumerated() {
            let wrap = UIView()
            wrap.backgroundColor = ds.card
            wrap.layer.cornerRadius = 12
            wrap.layer.cornerCurve = .continuous
            ds.applyCardShadow(to: wrap.layer, radius: 5, opacity: 0.09)
            let lab = UILabel()
            lab.text = r
            lab.font = .systemFont(ofSize: 12)
            lab.numberOfLines = 4
            lab.translatesAutoresizingMaskIntoConstraints = false
            let ins = button("插入", action: #selector(tapInsert(_:)))
            ins.tag = i
            ins.translatesAutoresizingMaskIntoConstraints = false
            ins.backgroundColor = accent
            ins.setTitleColor(ds.ink, for: .normal)
            ins.titleLabel?.font = .boldSystemFont(ofSize: 11)
            ins.layer.cornerRadius = 10
            ins.layer.cornerCurve = .continuous
            ds.applyCardShadow(to: ins.layer, radius: 4, opacity: 0.18)
            ins.widthAnchor.constraint(equalToConstant: 48).isActive = true
            wrap.addSubview(lab)
            wrap.addSubview(ins)
            NSLayoutConstraint.activate([
                lab.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 8),
                lab.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 10),
                lab.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -8),
                ins.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 8),
                ins.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -8),
                ins.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -8),
                lab.trailingAnchor.constraint(equalTo: ins.leadingAnchor, constant: -6)
            ])
            box.addArrangedSubview(wrap)
        }

        // 连续使用：插入后不退出结果页，「换一批」直接重新生成，不用来回按返回
        let actRow = UIStackView()
        actRow.axis = .horizontal
        actRow.spacing = 6
        let again = button("🔄 换一批", action: #selector(tapRegen))
        again.accessibilityIdentifier = "regen"
        again.backgroundColor = accent
        again.setTitleColor(ds.ink, for: .normal)
        again.titleLabel?.font = .boldSystemFont(ofSize: 12)
        again.heightAnchor.constraint(equalToConstant: 32).isActive = true
        actRow.addArrangedSubview(again)
        let back = button("↩ 返回模式", action: #selector(tapModeToggle))
        back.titleLabel?.font = .systemFont(ofSize: 12)
        back.heightAnchor.constraint(equalToConstant: 32).isActive = true
        actRow.addArrangedSubview(back)
        let flex = UIView()
        actRow.addArrangedSubview(flex)
        box.addArrangedSubview(actRow)
        return box
    }

    private func makeSettings() -> UIView {
        let box = UIStackView()
        box.axis = .vertical
        box.spacing = 6

        let title = UILabel()
        title.text = "⚙️ 键盘设置（本机保存，自签可用）"
        title.font = .boldSystemFont(ofSize: 12)
        box.addArrangedSubview(title)

        func field(_ text: String, _ ph: String, _ secure: Bool, _ tag: Int) -> UITextField {
            let tf = UITextField()
            tf.text = text
            tf.placeholder = ph
            tf.font = .systemFont(ofSize: 12)
            tf.borderStyle = .roundedRect
            tf.isSecureTextEntry = secure
            tf.autocapitalizationType = .none
            tf.autocorrectionType = .no
            tf.tag = tag
            tf.heightAnchor.constraint(equalToConstant: 30).isActive = true
            return tf
        }
        let presetRow = UIStackView()
        presetRow.axis = .horizontal
        presetRow.spacing = 6
        presetRow.addArrangedSubview(button("🆓 智谱免费", action: #selector(applyPresetTap), tag: 401))
        presetRow.addArrangedSubview(button("💻 本地 Ollama", action: #selector(applyPresetTap), tag: 402))
        box.addArrangedSubview(presetRow)

        box.addArrangedSubview(field(SharedStore.apiKey, "API Key（智谱粘贴控制台密钥 / Ollama ollama）", true, 101))
        box.addArrangedSubview(field(SharedStore.apiModel, "模型名（glm-4.7-flash / qwen2.5:1.5b）", false, 102))
        box.addArrangedSubview(field(SharedStore.apiBase, "OpenAI 兼容接口地址", false, 103))
        let onlineBtn = button(SharedStore.smartOnline ? "🪄 智能在线生成：开（需 Key，离线校验）" : "🪄 智能在线生成：关（纯离线）",
                               action: #selector(toggleSmartOnline), tag: 301)
        box.addArrangedSubview(onlineBtn)
        // v63 离线优先开关：离线精选库+真人语录库优先出稿，在线只补缺口
        let offlineBtn = button(SharedStore.offlineFirst ? "📦 离线优先：开（离线库够用就不联网）" : "📦 离线优先：关（在线先写）",
                                action: #selector(toggleOfflineFirst), tag: 302)
        box.addArrangedSubview(offlineBtn)

        let title2 = UILabel()
        title2.text = "🎭 定制人设（加入「🎭 我的」分组）"
        title2.font = .boldSystemFont(ofSize: 12)
        box.addArrangedSubview(title2)
        box.addArrangedSubview(field("", "人设名称", false, 201))
        box.addArrangedSubview(field("", "Emoji（如 🎭）", false, 202))
        box.addArrangedSubview(field("", "说话风格描述", false, 203))

        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 6
        let save = button("保存设置 ✅", action: #selector(saveKeyboardSettings))
        save.backgroundColor = accent
        save.titleLabel?.font = .boldSystemFont(ofSize: 12)
        let back = button("返回", action: #selector(backFromSettings))
        row.addArrangedSubview(save)
        row.addArrangedSubview(back)
        box.addArrangedSubview(row)

        let hint = UILabel()
        hint.text = "点上方预设自动填好地址与模型；智谱需粘贴自己的免费 Key，本地 Ollama 无需 Key。不填 Key 也能纯离线用。"
        hint.font = .systemFont(ofSize: 10)
        hint.numberOfLines = 0
        hint.textColor = .gray
        hint.tag = 104
        box.addArrangedSubview(hint)
        return box
    }

    @objc private func applyPresetTap(_ sender: UIButton) {
        let p: ApiPreset = sender.tag == 402 ? .ollama : .zhipu
        SharedStore.applyPreset(p)
        (container.viewWithTag(101) as? UITextField)?.text = SharedStore.apiKey
        (container.viewWithTag(102) as? UITextField)?.text = SharedStore.apiModel
        (container.viewWithTag(103) as? UITextField)?.text = SharedStore.apiBase
        (container.viewWithTag(301) as? UIButton)?.setTitle(
            SharedStore.smartOnline
                ? "🪄 智能在线生成：开（需 Key，离线校验）"
                : "🪄 智能在线生成：关（纯离线精选真人话）",
            for: .normal)
        (container.viewWithTag(104) as? UILabel)?.text = p.note
    }

    // MARK: - 动作

    @objc private func tapGlobe() { advanceToNextInputMode() }
    @objc private func tapDone() { dismissKeyboard() }

    @objc private func tapTypingToggle() {
        showingTyping.toggle()
        showingResults = false
        showingSettings = false
        if showingTyping {
            typingPanel.warmUp()      // 提前加载拼音库，避免首次按键卡顿
        }
        render()
    }

    @objc private func tapModeToggle() {
        showingResults = false
        showingSettings = false
        render()
    }

    /// 🪄 智能识别开关
    @objc private func tapSmart() {
        SharedStore.smartOn.toggle()
        showingResults = false
        showingSettings = false
        render()
    }

    @objc private func tapGroup(_ sender: UIButton) {
        curGroupIdx = sender.tag
        if groups.indices.contains(curGroupIdx) { curMode = groups[curGroupIdx].modes.first }
        showingResults = false
        showingSettings = false
        render()
    }

    @objc private func tapMode(_ sender: UIButton) {
        guard let id = sender.accessibilityIdentifier?.replacingOccurrences(of: "mode:", with: ""),
              let m = PersonaStore.mode(id: id) else { return }
        curMode = m
        showingResults = false
        showingSettings = false
        render()
    }

    @objc private func tapStage(_ sender: UIButton) {
        guard let title = sender.currentTitle else { return }
        SharedStore.stage = title
        render()
    }

    @objc private func tapClear() {
        SharedStore.clearHistory()
        results = []
        showingResults = false
        showToast("🧹 已清空上下文和结果")
    }

    @objc private func tapPaste() {
        guard hasFullAccess else { return showToast("❌ 请先打开「允许完全访问」") }
        let s = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !s.isEmpty else { return showToast("📋 剪贴板没有文字") }
        SharedStore.appendHistory(role: "them", text: s)
        showToast("📋 已把剪贴板文字加入上下文，点 ✨ 生成")
    }

    @objc private func tapScreenshot() {
        guard hasFullAccess else { return showToast("❌ 截图分析需要打开「允许完全访问」") }
        guard let img = UIPasteboard.general.image else {
            return showToast("📷 请先复制一张聊天截图，或到主 App 点 📷 选图")
        }
        let resized = resize(img, maxSide: 1024)
        guard let data = resized.jpegData(compressionQuality: 0.7) else { return showToast("📷 图片处理失败") }
        runTask(label: "📷 截图分析中…") {
            try await APIClient.analyzeScreenshot(base64: data.base64EncodedString(), stage: self.stage)
        }
    }

    @objc private func tapGenerate() {
        let clip = hasFullAccess ? (UIPasteboard.general.string ?? "") : ""
        lastAction = { [weak self] in self?.tapGenerate() }
        generate(theirMsg: clip)
    }

    @objc private func tapProactive() {
        lastAction = { [weak self] in self?.tapProactive() }
        generate(theirMsg: "")
    }

    /// 🔄 结果页换一批：重新执行上一次生成动作（会重新读剪贴板，天然支持连续对话）
    @objc private func tapRegen() {
        if let act = lastAction {
            act()
        } else {
            showToast("先点 ✨ 生成一次，再用 🔄 换一批")
        }
    }

    @objc private func tapPractice() {
        runTask(label: "💘 陪练中…") {
            try await APIClient.practice(context: SharedStore.contextText(limit: 8),
                                         theirMsg: UIPasteboard.general.string ?? "",
                                         stage: self.stage)
        }
    }

    @objc private func tapInsert(_ sender: UIButton) {
        guard sender.tag < results.count else { return }
        let text = results[sender.tag]
        if text.hasPrefix("🪄") { showToast("这行是识别信息，点下面的回复行插入") ; return }
        textDocumentProxy.insertText(text)
        SharedStore.appendHistory(role: "me", text: text)
        // 插入后停留在结果页：可继续换一批或插入其他备选，不用按返回
        showToast("✅ 已插入，可继续选其他回复或 🔄 换一批")
    }

    @objc private func tapSettings() {
        showingSettings = true
        showingResults = false
        render()
    }

    @objc private func backFromSettings() {
        showingSettings = false
        render()
    }

    @objc private func toggleSmartOnline() {
        SharedStore.smartOnline.toggle()
        let b = container.viewWithTag(301) as? UIButton
        b?.setTitle(SharedStore.smartOnline ? "🪄 智能在线生成：开（需 Key，离线校验）" : "🪄 智能在线生成：关（纯离线）",
                    for: .normal)
    }

    /// 📦 v63 离线优先开关
    @objc private func toggleOfflineFirst() {
        SharedStore.offlineFirst.toggle()
        let b = container.viewWithTag(302) as? UIButton
        b?.setTitle(SharedStore.offlineFirst ? "📦 离线优先：开（离线库够用就不联网）" : "📦 离线优先：关（在线先写）",
                    for: .normal)
    }

    @objc private func saveKeyboardSettings() {
        func f(_ tag: Int) -> String { (container.viewWithTag(tag) as? UITextField)?.text?.trimmingCharacters(in: .whitespaces) ?? "" }
        SharedStore.apiKey = f(101)
        SharedStore.apiModel = f(102).isEmpty ? ApiPreset.zhipu.model : f(102)
        SharedStore.apiBase = f(103).isEmpty ? ApiPreset.zhipu.base : f(103)

        let name = f(201), em = f(202), desc = f(203)
        if !name.isEmpty || !desc.isEmpty {
            _ = SharedStore.addCustomPersona(name: name, em: em, desc: desc)
            curGroupIdx = groups.count - 1
            if groups.indices.contains(curGroupIdx) { curMode = groups[curGroupIdx].modes.last }
        }
        showingSettings = false
        showingResults = false
        showToast("✅ 已保存（人设已加入 🎭 我的）")
    }

    @objc private func tapContext() {
        let msgs = SharedStore.historyMessages()
        let keyOn = !SharedStore.apiKey.isEmpty
        let text = """
        键盘自检（原型同款版）
        ✅ 键盘已加载 · 分组 \(groups.count) 个
        \(keyOn ? "✅ API Key 已配置" : "⚠️ 未配置 Key（点 ⚙️ 填，或用演示文案）")
        \(hasFullAccess ? "✅ 完全访问已开" : "❌ 完全访问未开：设置→键盘→嘴替键盘 打开")
        本机上下文 \(msgs.count) 条
        """
        results = [text]
        showingResults = true
        showingSettings = false
        render()
    }

    // MARK: - 生成

    private func generate(theirMsg: String) {
        if SharedStore.smartOn {
            smartGenerate(theirMsg: theirMsg)
            return
        }
        guard let mode = curMode else { return }
        runTask(label: "⏳ 生成中…") {
            let context = SharedStore.contextText(limit: 30)
            if SharedStore.apiKey.isEmpty {
                let replies = PersonaStore.replies(id: mode.id, n: 3)
                return replies.isEmpty ? ["⚠️ 演示库为空，请点 ⚙️ 配置 API Key"] : replies
            }
            return try await APIClient.generate(mode: mode, context: context,
                                                theirMsg: theirMsg, stage: self.stage)
        }
    }

    /// 🪄 智能识别生成：自动识别「人物关系 + 意图场景」，检索真实话术出回复。
    /// 离线可用（无需 API Key）；首行是识别徽标，插入时自动跳过。
    private func smartGenerate(theirMsg: String) {
        if !theirMsg.isEmpty {
            SharedStore.appendHistory(role: "them", text: theirMsg)
        }
        // 识别文本：剪贴板优先，否则用上下文里最后一条对方发言
        var input = theirMsg
        if input.isEmpty {
            input = SharedStore.historyMessages().last(where: { $0.role == "them" })?.text ?? ""
        }
        guard !input.isEmpty else {
            showToast("🪄 先复制对方的话（需开「允许完全访问」）再点生成")
            return
        }
        runTask(label: "🪄 智能识别中…") {
            let out = await APIClient.smartGenerate(text: input)
            return out.replies.isEmpty
                ? [out.badge, "没匹配到合适的回复——把人物关系说清楚（如：领导 / 追的女生 / 房东）并带上对方原话，再点 🔄 换一批"]
                : [out.badge] + out.replies
        }
    }

    private func runTask(label: String, work: @escaping () async throws -> [String]) {
        results = [label]
        showingResults = true
        showingSettings = false
        render()
        Task {
            do {
                let r = try await work()
                await MainActor.run { self.results = r; self.render() }
            } catch {
                await MainActor.run { self.results = ["❌ \(error.localizedDescription)"]; self.render() }
            }
        }
    }

    private func showToast(_ text: String) {
        results = [text]
        showingResults = true
        showingSettings = false
        render()
    }

    private func resize(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let size = image.size
        let scale = min(1, maxSide / max(size.width, size.height))
        guard scale < 1 else { return image }
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// 按压轻微缩放反馈的按钮，提升键盘点击手感。
final class PressButton: UIButton {
    override var isHighlighted: Bool {
        didSet {
            let scale: CGFloat = isHighlighted ? 0.94 : 1.0
            UIView.animate(withDuration: 0.1, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                self.transform = CGAffineTransform(scaleX: scale, y: scale)
                self.alpha = self.isHighlighted ? 0.85 : 1.0
            }
        }
    }
}
