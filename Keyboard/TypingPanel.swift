import UIKit

/// 嘴替键盘的全拼输入面板：26 键字母区 + 候选条 + 删除键（长按连删）。
///
/// 与「模式面板」并列，用户可随时切换：模式面板负责生成回复，
/// 本面板负责像普通输入法一样直接打字（支持拼音候选）。
final class TypingPanel: UIView {

    /// 回调给 KeyboardViewController
    enum Action {
        case insertText(String)        // 直接写入输入框
        case deleteBackward            // 退格（宿主文本）
        case newline                   // 换行
        case switchToModes             // 回到模式面板
        case toggleChinese             // 中/英切换
    }

    var onAction: ((Action) -> Void)?

    // 中文输入状态
    private var isChinese = true
    private var buffer = ""            // 正在输入的拼音串
    private var candidates: [String] = []

    private var shiftOn = false
    private var showSymbols = false

    private let ds = DesignSystemUIKit.shared
    private let accent = DesignSystemUIKit.shared.accent
    private let keyBg = UIColor.white

    // 静态版本用于默认参数（默认参数不能引用实例成员）
    private static let defaultKeyBg = UIColor.white
    private static let defaultModKeyBg = UIColor(red: 0.20, green: 0.22, blue: 0.25, alpha: 1)

    private let candidateBar = UIScrollView()
    private let candidateRow = UIStackView()
    private let keyArea = UIStackView()

    private var deleteTimer: Timer?
    private var deleteRepeatTimer: Timer?

    // MARK: - 初始化

    init() {
        super.init(frame: .zero)
        setupUI()
        refreshCandidates()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// 预热拼音库（1MB JSON 解码需要一点时间），切到打字面板时提前加载。
    func warmUp() {
        PinyinEngine.warmUp()
    }

    // MARK: - 布局

    private func setupUI() {
        backgroundColor = ds.panelBg

        // 候选条
        candidateBar.showsHorizontalScrollIndicator = false
        candidateBar.translatesAutoresizingMaskIntoConstraints = false
        candidateRow.axis = .horizontal
        candidateRow.spacing = 6
        candidateRow.translatesAutoresizingMaskIntoConstraints = false
        candidateBar.addSubview(candidateRow)
        NSLayoutConstraint.activate([
            candidateRow.topAnchor.constraint(equalTo: candidateBar.topAnchor),
            candidateRow.bottomAnchor.constraint(equalTo: candidateBar.bottomAnchor),
            candidateRow.leadingAnchor.constraint(equalTo: candidateBar.leadingAnchor),
            candidateRow.trailingAnchor.constraint(equalTo: candidateBar.trailingAnchor),
            candidateRow.heightAnchor.constraint(equalTo: candidateBar.heightAnchor)
        ])

        // 键区
        keyArea.axis = .vertical
        keyArea.spacing = 6
        keyArea.translatesAutoresizingMaskIntoConstraints = false

        addSubview(candidateBar)
        addSubview(keyArea)
        NSLayoutConstraint.activate([
            candidateBar.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            candidateBar.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            candidateBar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            candidateBar.heightAnchor.constraint(equalToConstant: 40),

            keyArea.topAnchor.constraint(equalTo: candidateBar.bottomAnchor, constant: 6),
            keyArea.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            keyArea.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            keyArea.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])

        renderKeys()
    }

    // MARK: - 键位渲染

    private func makeKey(_ title: String, width: CGFloat? = nil,
                         bg: UIColor = TypingPanel.defaultKeyBg, fg: UIColor = .black,
                         fontSize: CGFloat = 19, action: Selector) -> UIButton {
        let b = UIButton(type: .custom)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: fontSize, weight: .medium)
        b.backgroundColor = bg
        b.setTitleColor(fg, for: .normal)
        b.layer.cornerRadius = 8
        b.layer.cornerCurve = .continuous
        b.layer.shadowColor = UIColor.black.cgColor
        b.layer.shadowOpacity = 0.16
        b.layer.shadowOffset = CGSize(width: 0, height: 1.5)
        b.layer.shadowRadius = 2
        b.layer.masksToBounds = false
        b.addTarget(self, action: action, for: .touchUpInside)
        if let w = width { b.widthAnchor.constraint(equalToConstant: w).isActive = true }
        return b
    }

    private func renderKeys() {
        keyArea.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if showSymbols {
            renderSymbolKeys()
        } else {
            renderLetterKeys()
        }
    }

    private func renderLetterKeys() {
        let rows: [[String]] = [
            ["q","w","e","r","t","y","u","i","o","p"],
            ["a","s","d","f","g","h","j","k","l"],
            ["z","x","c","v","b","n","m"]
        ]

        // 第一行
        let r1 = UIStackView(); r1.axis = .horizontal; r1.spacing = 4; r1.distribution = .fillEqually
        for k in rows[0] {
            let b = makeKey(shiftOn ? k.uppercased() : k, action: #selector(tapLetter(_:)))
            b.setTitle(shiftOn ? k.uppercased() : k, for: .normal)
            b.accessibilityIdentifier = "letter:\(k)"
            r1.addArrangedSubview(b)
        }
        keyArea.addArrangedSubview(r1)

        // 第二行（左右各留一点边距）
        let r2 = UIStackView(); r2.axis = .horizontal; r2.spacing = 4; r2.distribution = .fillEqually
        for k in rows[1] {
            let b = makeKey(shiftOn ? k.uppercased() : k, action: #selector(tapLetter(_:)))
            b.setTitle(shiftOn ? k.uppercased() : k, for: .normal)
            b.accessibilityIdentifier = "letter:\(k)"
            r2.addArrangedSubview(b)
        }
        let r2Wrap = UIStackView(); r2Wrap.axis = .horizontal
        r2Wrap.addArrangedSubview(UIView())
        r2Wrap.addArrangedSubview(r2)
        r2Wrap.addArrangedSubview(UIView())
        keyArea.addArrangedSubview(r2Wrap)

        // 第三行：⇧ + 字母 + ⌫
        let r3 = UIStackView(); r3.axis = .horizontal; r3.spacing = 4
        let shift = makeKey("⇧", width: 42, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 17, action: #selector(tapShift))
        r3.addArrangedSubview(shift)
        for k in rows[2] {
            let b = makeKey(shiftOn ? k.uppercased() : k, action: #selector(tapLetter(_:)))
            b.setTitle(shiftOn ? k.uppercased() : k, for: .normal)
            b.accessibilityIdentifier = "letter:\(k)"
            r3.addArrangedSubview(b)
        }
        let del = makeKey("⌫", width: 42, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 19, action: #selector(deleteUp))
        del.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        del.addTarget(self, action: #selector(deleteUp), for: .touchUpInside)
        del.addTarget(self, action: #selector(deleteUp), for: .touchUpOutside)
        del.addTarget(self, action: #selector(deleteUp), for: .touchCancel)
        del.accessibilityIdentifier = "delete"
        r3.addArrangedSubview(del)
        keyArea.addArrangedSubview(r3)

        // 第四行：123 / 模式 / 空格 / 中英 / 换行
        let r4 = UIStackView(); r4.axis = .horizontal; r4.spacing = 4
        let sym = makeKey("123", width: 46, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 15, action: #selector(tapSymbols))
        r4.addArrangedSubview(sym)
        let modes = makeKey("😎", width: 46, bg: accent, fg: .black, fontSize: 19, action: #selector(tapModes))
        modes.accessibilityIdentifier = "backToModes"
        r4.addArrangedSubview(modes)

        let space = makeKey("空格", bg: keyBg, fg: .black, fontSize: 15, action: #selector(tapSpace))
        space.accessibilityIdentifier = "space"
        r4.addArrangedSubview(space)

        let cn = makeKey(isChinese ? "中" : "EN", width: 46, bg: accent, fg: .black, fontSize: 15, action: #selector(tapChinese))
        cn.accessibilityIdentifier = "chineseToggle"
        r4.addArrangedSubview(cn)

        let enter = makeKey("换行", width: 56, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 14, action: #selector(tapEnter))
        r4.addArrangedSubview(enter)
        keyArea.addArrangedSubview(r4)

        for row in keyArea.arrangedSubviews {
            row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
    }

    private func renderSymbolKeys() {
        let rows: [[String]] = [
            ["1","2","3","4","5","6","7","8","9","0"],
            ["-","/",":",";","(",")","$","&","@","\""],
            [".","，","?","!","'","·","—","…","~","`"]
        ]
        for row in rows {
            let r = UIStackView(); r.axis = .horizontal; r.spacing = 4; r.distribution = .fillEqually
            for k in row {
                let b = makeKey(k, fontSize: 17, action: #selector(tapSymbol(_:)))
                b.accessibilityIdentifier = "symbol:\(k)"
                r.addArrangedSubview(b)
            }
            keyArea.addArrangedSubview(r)
        }
        let r4 = UIStackView(); r4.axis = .horizontal; r4.spacing = 4
        let abc = makeKey("ABC", width: 56, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 15, action: #selector(tapSymbols))
        r4.addArrangedSubview(abc)
        let modes = makeKey("😎", width: 46, bg: accent, fg: .black, fontSize: 19, action: #selector(tapModes))
        r4.addArrangedSubview(modes)
        let space = makeKey("空格", bg: keyBg, fg: .black, fontSize: 15, action: #selector(tapSpace))
        r4.addArrangedSubview(space)
        let cn = makeKey(isChinese ? "中" : "EN", width: 46, bg: accent, fg: .black, fontSize: 15, action: #selector(tapChinese))
        r4.addArrangedSubview(cn)
        let del = makeKey("⌫", width: 56, bg: TypingPanel.defaultModKeyBg, fg: .white, fontSize: 19, action: #selector(deleteUp))
        del.addTarget(self, action: #selector(deleteDown), for: .touchDown)
        del.addTarget(self, action: #selector(deleteUp), for: .touchUpInside)
        del.addTarget(self, action: #selector(deleteUp), for: .touchUpOutside)
        del.addTarget(self, action: #selector(deleteUp), for: .touchCancel)
        del.accessibilityIdentifier = "delete"
        r4.addArrangedSubview(del)
        keyArea.addArrangedSubview(r4)

        for row in keyArea.arrangedSubviews {
            row.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
    }

    // MARK: - 候选条

    private func refreshCandidates() {
        candidateRow.arrangedSubviews.forEach { $0.removeFromSuperview() }

        if isChinese && !buffer.isEmpty {
            let lab = UILabel()
            lab.text = buffer
            lab.font = .systemFont(ofSize: 15, weight: .medium)
            lab.textColor = .black
            lab.backgroundColor = accent.withAlphaComponent(0.25)
            lab.layer.cornerRadius = 6
            lab.clipsToBounds = true
            lab.textAlignment = .center
            let w = max(48, lab.intrinsicContentSize.width + 18)
            lab.widthAnchor.constraint(equalToConstant: w).isActive = true
            candidateRow.addArrangedSubview(lab)
        }

        for c in candidates {
            let b = UIButton(type: .system)
            b.setTitle(c, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 15)
            b.setTitleColor(ds.ink, for: .normal)
            b.backgroundColor = ds.card
            b.layer.cornerRadius = 7
            b.layer.cornerCurve = .continuous
            b.layer.shadowColor = UIColor.black.cgColor
            b.layer.shadowOpacity = 0.10
            b.layer.shadowOffset = CGSize(width: 0, height: 1)
            b.layer.shadowRadius = 2
            b.addTarget(self, action: #selector(tapCandidate(_:)), for: .touchUpInside)
            b.accessibilityIdentifier = "cand:\(c)"
            candidateRow.addArrangedSubview(b)
        }

        if candidateRow.arrangedSubviews.isEmpty {
            let hint = UILabel()
            hint.text = isChinese ? "打拼音出中文 · 顶部 😎 回到模式面板" : "English mode · 顶部 😎 回到模式面板"
            hint.font = .systemFont(ofSize: 12, weight: .medium)
            hint.textColor = UIColor.black.withAlphaComponent(0.45)
            candidateRow.addArrangedSubview(hint)
        }
    }

    // MARK: - 交互

    @objc private func tapLetter(_ sender: UIButton) {
        guard let id = sender.accessibilityIdentifier, id.hasPrefix("letter:") else { return }
        let ch = String(id.dropFirst("letter:".count))
        if shiftOn { shiftOn = false; renderKeys() }
        if isChinese {
            buffer += ch
            candidates = PinyinEngine.candidates(for: buffer)
        } else {
            onAction?(.insertText(ch))
        }
        refreshCandidates()
    }

    @objc private func tapSymbol(_ sender: UIButton) {
        guard let id = sender.accessibilityIdentifier, id.hasPrefix("symbol:") else { return }
        onAction?(.insertText(String(id.dropFirst("symbol:".count))))
    }

    @objc private func tapCandidate(_ sender: UIButton) {
        guard let id = sender.accessibilityIdentifier, id.hasPrefix("cand:") else { return }
        let c = String(id.dropFirst("cand:".count))
        onAction?(.insertText(c))
        buffer = ""
        candidates = []
        refreshCandidates()
    }

    /// 按下删除键：立即删一次，并准备长按连删。
    @objc private func deleteDown() {
        performDelete()
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.deleteRepeatTimer?.invalidate()
            self?.deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
                self?.performDelete()
            }
        }
    }

    /// 抬起删除键：停止长按连删。
    @objc private func deleteUp() {
        deleteTimer?.invalidate(); deleteTimer = nil
        deleteRepeatTimer?.invalidate(); deleteRepeatTimer = nil
    }

    /// 实际执行一次删除：有拼音缓冲则删缓冲，否则删宿主输入框内容。
    private func performDelete() {
        if isChinese && !buffer.isEmpty {
            buffer.removeLast()
            candidates = buffer.isEmpty ? [] : PinyinEngine.candidates(for: buffer)
            refreshCandidates()
        } else {
            onAction?(.deleteBackward)
        }
    }

    @objc private func tapShift() {
        shiftOn.toggle()
        renderKeys()
    }

    @objc private func tapSymbols() {
        showSymbols.toggle()
        renderKeys()
    }

    @objc private func tapSpace() {
        if isChinese && !buffer.isEmpty {
            // 空格：上屏首选候选
            if let first = candidates.first {
                onAction?(.insertText(first))
                buffer = ""; candidates = []
            } else {
                onAction?(.insertText(" "))
            }
            refreshCandidates()
        } else {
            onAction?(.insertText(" "))
        }
    }

    @objc private func tapEnter() { onAction?(.newline) }
    @objc private func tapModes() { onAction?(.switchToModes) }

    @objc private func tapChinese() {
        isChinese.toggle()
        buffer = ""
        candidates = []
        renderKeys()
        refreshCandidates()
        onAction?(.toggleChinese)
    }
}
