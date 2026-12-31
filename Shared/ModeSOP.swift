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
                order.append(id)
            }
        }
    }

    /// 某个模式是否有 SOP 句子（界面用）
    static func has(_ modeId: String) -> Bool {
        load()
        guard let m = modes[modeId] else { return false }
        return !m.lines.isEmpty
    }

    /// 该模式的技巧（原则/公式/例子），可选展示
    static func tips(_ modeId: String) -> [String] {
        load()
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

    /// 全部模式（手册页用）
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
