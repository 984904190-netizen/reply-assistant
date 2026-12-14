import UIKit

/// 嘴替键盘：模式选择 → 读取剪贴板（对方消息）→ 调大模型生成 3 条 → 直接插入输入框
class KeyboardViewController: UIInputViewController {

    private let db = PersonaStore.shared
    private var curGroupIdx = 0
    private var curMode: ModeItem?
    private var results: [String] = []
    private var showingResults = false

    private let container = UIStackView()
    private var heightConstraint: NSLayoutConstraint!

    // MARK: - 布局

    override func viewDidLoad() {
        super.viewDidLoad()
        curMode = db.groups.first?.modes.first
        setupUI()
    }

    private func setupUI() {
        container.axis = .vertical
        container.spacing = 6
        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)
        heightConstraint = view.heightAnchor.constraint(equalToConstant: 300)
        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -8),
            heightConstraint
        ])
        renderHeader()
        renderGroupTabs()
        renderModes()
    }

    private func auxButton(_ title: String, action: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        b.backgroundColor = .secondarySystemBackground
        b.layer.cornerRadius = 8
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    /// 顶栏：切键盘 | 当前模式 | 🔥 | ✨ | 完成
    private func renderHeader() {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fill

        if needsInputModeSwitchKey {
            row.addArrangedSubview(auxButton("🌐", action: #selector(tapGlobe)))
        }
        let modeBtn = auxButton(curMode.map { "\($0.em) \($0.name)" } ?? "选模式", action: #selector(tapModeToggle))
        modeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        row.addArrangedSubview(modeBtn)

        row.addArrangedSubview(auxButton("📖", action: #selector(tapContext)))
        row.addArrangedSubview(auxButton("🔥", action: #selector(tapProactive)))
        let gen = auxButton("✨ 生成", action: #selector(tapGenerate))
        gen.backgroundColor = .systemBlue
        gen.setTitleColor(.white, for: .normal)
        gen.contentEdgeInsets = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)
        row.addArrangedSubview(gen)
        row.addArrangedSubview(auxButton("完成", action: #selector(tapDone)))

        let wrap = UIStackView(arrangedSubviews: [row])
        wrap.axis = .vertical
        container.arrangedSubviews.forEach { $0.removeFromSuperview() }
        container.addArrangedSubview(wrap)
    }

    private func renderGroupTabs() {
        guard !showingResults else { return }
        let scroll = UIScrollView()
        scroll.showsHorizontalScrollIndicator = false
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        for (idx, g) in db.groups.enumerated() {
            let b = UIButton(type: .system)
            b.setTitle(g.name, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 12)
            b.contentEdgeInsets = UIEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
            b.layer.cornerRadius = 12
            b.backgroundColor = idx == curGroupIdx ? .systemBlue : .secondarySystemBackground
            b.setTitleColor(idx == curGroupIdx ? .white : .label, for: .normal)
            b.addAction(UIAction { [weak self] _ in
                self?.curGroupIdx = idx
                self?.showingResults = false
                self?.renderGroupTabs()
                self?.renderModes()
            }, for: .touchUpInside)
            row.addArrangedSubview(b)
        }
        scroll.addSubview(row)
        row.frame = CGRect(x: 0, y: 0, width: 1200, height: 30)
        scroll.contentSize = CGSize(width: 1200, height: 30)
        container.addArrangedSubview(scroll)
        scroll.heightAnchor.constraint(equalToConstant: 30).isActive = true
    }

    /// 模式宫格 或 结果列表
    private func renderModes() {
        guard !showingResults else { renderResults(); return }
        guard let group = db.groups.indices.contains(curGroupIdx) ? db.groups[curGroupIdx] : nil else { return }

        let grid = UIStackView()
        grid.axis = .vertical
        grid.spacing = 6
        var row: UIStackView?
        for (i, m) in group.modes.enumerated() {
            if i % 5 == 0 {
                let r = UIStackView()
                r.axis = .horizontal
                r.spacing = 6
                r.distribution = .fillEqually
                grid.addArrangedSubview(r)
                row = r
            }
            let b = UIButton(type: .system)
            b.setTitle("\(m.em)\(m.name)", for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 12)
            b.backgroundColor = curMode?.id == m.id ? .systemBlue : .secondarySystemBackground
            b.setTitleColor(curMode?.id == m.id ? .white : .label, for: .normal)
            b.layer.cornerRadius = 8
            b.addAction(UIAction { [weak self] _ in
                self?.curMode = m
                self?.renderHeader()
                self?.renderModes()
            }, for: .touchUpInside)
            row?.addArrangedSubview(b)
        }
        if let r = row { while r.arrangedSubviews.count < 5 { r.addArrangedSubview(UIView()) } }

        container.arrangedSubviews.dropFirst().forEach { $0.removeFromSuperview() }
        container.addArrangedSubview(grid)

        if hasFullAccess == false {
            let hint = UILabel()
            hint.text = "⚠️ 未开「允许完全访问」：无法联网生成和读取剪贴板（设置→键盘→嘴替键盘）"
            hint.font = .systemFont(ofSize: 11)
            hint.textColor = .systemOrange
            hint.numberOfLines = 2
            container.addArrangedSubview(hint)
        }
    }

    /// 结果列表：点条目直接插入输入框
    private func renderResults() {
        container.arrangedSubviews.dropFirst().forEach { $0.removeFromSuperview() }
        for (i, r) in results.enumerated() {
            let row = UIStackView()
            row.axis = .horizontal
            row.spacing = 8
            let label = UILabel()
            label.text = "\(i + 1). \(r)"
            label.font = .systemFont(ofSize: 13)
            label.numberOfLines = 3
            row.addArrangedSubview(label)
            let btn = UIButton(type: .system)
            btn.setTitle("插入", for: .normal)
            btn.titleLabel?.font = .boldSystemFont(ofSize: 12)
            btn.addAction(UIAction { [weak self] _ in
                self?.textDocumentProxy.insertText(r)
                SharedStore.appendHistory(role: "me", text: r)
                self?.showingResults = false
                self?.renderGroupTabs()
                self?.renderModes()
            }, for: .touchUpInside)
            row.addArrangedSubview(btn)
            let wrap = UIView()
            wrap.backgroundColor = .secondarySystemBackground
            wrap.layer.cornerRadius = 8
            row.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(row)
            NSLayoutConstraint.activate([
                row.topAnchor.constraint(equalTo: wrap.topAnchor, constant: 6),
                row.bottomAnchor.constraint(equalTo: wrap.bottomAnchor, constant: -6),
                row.leadingAnchor.constraint(equalTo: wrap.leadingAnchor, constant: 10),
                row.trailingAnchor.constraint(equalTo: wrap.trailingAnchor, constant: -10)
            ])
            container.addArrangedSubview(wrap)
        }
    }

    // MARK: - 动作

    @objc private func tapGlobe() { advanceToNextInputMode() }

    @objc private func tapModeToggle() {
        showingResults = false
        renderGroupTabs()
        renderModes()
    }

    @objc private func tapDone() { dismissKeyboard() }

    /// 📖 上下文诊断：直接显示从主 App 读到的聊天记录，用于验证 App Group 签名是否生效
    @objc private func tapContext() {
        let msgs = SharedStore.historyMessages()
        let context = SharedStore.contextText(limit: 8)
        let text: String
        if msgs.isEmpty {
            text = "❌ 读不到主 App 的上下文（0 条）\n\n说明 App Group 没生效：签名时需在全能签里保留 entitlement「com.apple.security.application-groups = group.com.replybuddy.shared」。\n\n不影响基础使用：复制对方消息后点 ✨ 照样能生成。"
        } else {
            text = "✅ 成功读到主 App 的 \(msgs.count) 条上下文：\n\n" + context
        }
        showingResults = true
        container.arrangedSubviews.dropFirst().forEach { $0.removeFromSuperview() }
        let tv = UITextView()
        tv.text = text
        tv.font = .systemFont(ofSize: 12)
        tv.isEditable = false
        tv.backgroundColor = .secondarySystemBackground
        tv.layer.cornerRadius = 8
        tv.heightAnchor.constraint(equalToConstant: 170).isActive = true
        container.addArrangedSubview(tv)
        let hint = UILabel()
        hint.text = "点顶部模式名返回模式列表"
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = .gray
        container.addArrangedSubview(hint)
    }

    @objc private func tapProactive() { generate(theirMsg: "", proactive: true) }

    @objc private func tapGenerate() {
        // 对标心动嘴替「键盘内分析」：从剪贴板拿对方刚发的消息
        let clip = hasFullAccess ? (UIPasteboard.general.string ?? "") : ""
        generate(theirMsg: clip, proactive: false)
    }

    private func generate(theirMsg: String, proactive: Bool) {
        guard let mode = curMode else { return }
        showingResults = true
        results = ["⏳ 生成中，请稍候…"]
        renderResults()

        let context = SharedStore.contextText(limit: 30)
        let stage = SharedStore.stage
        Task { [weak self] in
            guard let self else { return }
            do {
                let replies: [String]
                if SharedStore.apiKey.isEmpty {
                    replies = db.demos[mode.id] ?? db.genericDemo
                } else {
                    replies = try await APIClient.generate(mode: mode, context: context, theirMsg: theirMsg, stage: stage)
                }
                self.results = replies
            } catch {
                self.results = ["❌ \(error.localizedDescription)"]
            }
            self.renderResults()
        }
    }
}
