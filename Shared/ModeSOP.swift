import Foundation

/// 模式话术 SOP 执行器（模式级）
/// 数据源：Shared/ModeSOP.json —— 选中哪个模式 → 该模式技巧与句子 → 禁词/长度过滤 → 4~6 条候选
/// 覆盖老库 145 个模式里的 71 个「场景型」模式（职场/体制内/黑话/谋略/人情/长辈/砍价/生活/难题），
/// 其余模式（恋爱向、朋友圈、节日、方言、游戏、趣味工具）继续走原有语料或 API。
enum ModeSOP {

    struct Mode {
        let id: String
        let group: String
        let name: String
        let keywords: [String]
        let lines: [String]
    }

    struct Result {
        let badge: String
        let replies: [String]
    }

    private static var loaded = false
    private static var modes: [String: Mode] = [:]
    private static var whenMap: [String: String] = [:]
    private static var order: [String] = []
    private static var globalBan: [String] = []
    private static var aiBan: [String] = ["希望我们", "值得", "本质上", "综上所述", "总的来说", "首先", "其次"]
    private static var maxLen = 30
    private static var turn = 0

    private static let defaultBan = ["多喝热水", "你又怎么了", "呵呵", "随便", "早点睡",
                                     "都是我的错", "你应该", "前女友", "综上所述", "值得注意的是"]

    // MARK: - 加载

    private static func load() {
        guard !loaded else { return }
        loaded = true
        globalBan = defaultBan
        guard let url = Bundle.main.url(forResource: "ModeSOP", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let meta = root["meta"] as? [String: Any] {
            if let g = meta["全局禁词"] as? [String], !g.isEmpty { globalBan = g }
            if let a = meta["去AI味禁词"] as? [String], !a.isEmpty { aiBan = a }
            if let m = meta["句子长度上限"] as? Int, m > 0 { maxLen = m }
        }
        if let list = root["modes"] as? [[String: Any]] {
            for m in list {
                let id = (m["id"] as? String) ?? ""
                guard !id.isEmpty else { continue }
                modes[id] = Mode(id: id,
                                 group: (m["group"] as? String) ?? "",
                                 name: (m["name"] as? String) ?? "",
                                 keywords: (m["keyword"] as? [String]) ?? [],
                                 lines: (m["lines"] as? [String]) ?? [])
                whenMap[id] = (m["何时用"] as? String) ?? ""
                order.append(id)
            }
        }
        smartOrder = order.sorted { a, b in
            let ra = groupRank[modes[a]?.group ?? ""] ?? 1
            let rb = groupRank[modes[b]?.group ?? ""] ?? 1
            return ra == rb ? false : ra < rb
        }
    }

    /// 某个模式是否有 SOP 句子（界面用）
    static func has(_ modeId: String) -> Bool {
        load()
        guard let m = modes[modeId] else { return false }
        return !m.lines.isEmpty
    }

    /// 该模式的技巧（原则/公式/例子），可选展示
    static func tips(_ modeId: String) -> [String] {        load()
        guard modes[modeId] != nil else { return [] }
        guard let url = Bundle.main.url(forResource: "ModeSOP", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["modes"] as? [[String: Any]] else { return [] }
        for m in list where (m["id"] as? String) == modeId {
            guard let ts = m["技巧"] as? [[String: Any]] else { return [] }
            return ts.compactMap { t in
                let p = (t["原则"] as? String) ?? ""
                let f = (t["公式"] as? String) ?? ""
                return f.isEmpty ? p : "\(p)｜\(f)"
            }
        }
        return []
    }

    // MARK: - 主入口

    /// 智能模式：按输入内容猜模式（长词 3 分、短词 2 分，≥2 分接管）
    /// 同分时按组优先：专项场景组 > 职场/商家类 > 恋爱向与万能（恋爱由恋爱 SOP 先接）
    static func planSmart(_ raw: String) -> Result? {
        load()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, !modes.isEmpty else { return nil }
        guard let hit = matchSmart(text),
              let m = modes[hit.id],
              let base = plan(modeId: hit.id, hint: text) else { return nil }
        let smartBadge = m.group.isEmpty
            ? "🧠 智能·模式SOP · \(m.name)"
            : "🧠 智能·模式SOP · \(m.group) · \(m.name)"
        return Result(badge: smartBadge, replies: base.replies)
    }

    struct Match {
        let id: String
        let score: Int
        let hit: String
    }

    /// 智能判模式（学习体复用同一套判据，保证两边不打架）
    static func matchSmart(_ raw: String) -> Match? {
        load()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, !modes.isEmpty else { return nil }
        var bestId = ""
        var bestScore = 0
        var bestHit = 0
        var bestWord = ""
        for id in smartOrder {
            guard let m = modes[id] else { continue }
            var sc = 0
            var longest = 0
            var word = ""
            for k in m.keywords where text.contains(k) {
                sc += k.count >= 3 ? 3 : 2
                if k.count > longest {
                    longest = k.count
                    word = k
                }
            }
            // 分高者胜；同分时命中的关键词更长者胜（更具体）
            if sc > bestScore || (sc == bestScore && sc > 0 && longest > bestHit) {
                bestScore = sc
                bestId = id
                bestHit = longest
                bestWord = word
            }
        }
        guard bestScore >= 2, !bestId.isEmpty else { return nil }
        return Match(id: bestId, score: bestScore, hit: bestWord)
    }

    static func groupName(_ modeId: String) -> String {
        load()
        return modes[modeId]?.group ?? ""
    }

    static func modeName(_ modeId: String) -> String {
        load()
        return modes[modeId]?.name ?? ""
    }

    /// 手动挑模式时也算一下分，界面用来解释「为什么判到这个模式」
    static func score(_ raw: String, modeId: String) -> Int {
        load()
        guard let m = modes[modeId] else { return 0 }
        return m.keywords.filter { raw.contains($0) }
            .reduce(0) { $0 + ($1.count >= 3 ? 3 : 2) }
    }

    static func hitWord(_ raw: String, modeId: String) -> String {
        load()
        guard let m = modes[modeId] else { return "" }
        return m.keywords.filter { raw.contains($0) }
            .max { $0.count < $1.count } ?? ""
    }

    /// 智能识别的遍历顺序：专项组优先，恋爱向/万能排最后
    private static var smartOrder: [String] = []
    private static let groupRank: [String: Int] = [
        "游戏社交": 0, "趣味工具": 0, "方言人设": 0, "朋友圈文案": 0,
        "节日祝福": 0, "高频难题": 0, "商家砍价": 1, "长辈家人": 1,
        "职场·私企": 1, "职场·体制内": 1, "黑话翻译": 1, "谋略博弈": 1,
        "人情世故": 1, "生活社交": 1,
        "破冰开局": 2, "暧昧升温": 2, "热恋日常": 2, "吵架挽回": 2,
        "心动嘴替": 2, "万能": 3,
    ]

    /// 全库句子总数（说明页统计用）
    static func totalLines() -> Int {
        load()
        return order.reduce(0) { $0 + (modes[$1]?.lines.count ?? 0) }
    }

    /// 模式的一句话用途（界面提示用）
    static func when(_ modeId: String) -> String {        load()
        return whenMap[modeId] ?? ""
    }

    /// 全部模式的用途（说明页用）
    static func allModesDetailed() -> [(id: String, group: String, name: String, when: String)] {
        load()
        return order.compactMap { id in
            guard let m = modes[id] else { return nil }
            return (m.id, m.group, m.name, whenMap[id] ?? "")
        }
    }

    static func plan(modeId: String, hint: String = "") -> Result? {
        load()
        guard let mode = modes[modeId] else { return nil }

        var pool = mode.lines.filter { line in
            line.count <= maxLen
                && !globalBan.contains { line.contains($0) }
                && !aiBan.contains { line.contains($0) }
        }
        guard !pool.isEmpty else { return nil }

        // hint 命中该模式关键词时，把含关键词的句子提到前面（同一模式里更有针对性）
        let h = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        if !h.isEmpty {
            let hit = pool.filter { line in
                mode.keywords.contains { h.contains($0) }
            }
            if !hit.isEmpty { pool = hit + pool.filter { !hit.contains($0) } }
        }

        turn += 1
        let n = min(5, pool.count)
        var picked: [String] = []
        var idx = (turn * 2 + modeId.count) % pool.count
        var guardCount = 0
        while picked.count < n && guardCount < pool.count * 3 {
            picked.append(pool[idx % pool.count])
            idx += 1
            guardCount += 1
        }

        let badge = mode.group.isEmpty
            ? "🧩 模式SOP · \(mode.name)"
            : "🧩 模式SOP · \(mode.group) · \(mode.name)"
        return Result(badge: badge, replies: uniq(picked))
    }

    /// 全部模式（说明页用）
    static func allModes() -> [(id: String, group: String, name: String, lines: [String])] {
        load()
        return order.compactMap { id in
            guard let m = modes[id] else { return nil }
            return (m.id, m.group, m.name, m.lines)
        }
    }

    private static func uniq(_ xs: [String]) -> [String] {
        var seen = Set<String>()
        return xs.filter { seen.insert($0).inserted }
    }
}

