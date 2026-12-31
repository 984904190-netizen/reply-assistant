import Foundation

/// 恋爱回复固定 SOP（硬指标）执行器
/// 数据源：Shared/LoveSOP.json —— 阶段 → 情绪场景 → 红线过滤 → 4~6 条候选
/// 规则改动必须同时改这里和 JSON 的 meta.硬指标（两边是同一份契约）
enum LoveEngine {

    struct Scene {
        let key: String
        let name: String
        let keywords: [String]
        let lines: [String: [String]]
    }

    struct Result {
        let badge: String
        let replies: [String]
    }

    private static var loaded = false
    private static var scenes: [Scene] = []
    private static var globalBan: [String] = []
    private static var newBan: [String] = []
    private static var aiBan: [String] = ["希望我们", "值得", "本质上", "综上所述", "总的来说", "首先", "其次"]
    private static var maxLen = 30
    private static var turn = 0

    private static let groupBan = ["多喝热水", "你又怎么了", "呵呵", "随便", "早点睡",
                                   "都是我的错", "你应该", "前女友", "综上所述", "值得注意的是"]
    private static let newStageBan = ["宝贝", "老婆", "媳妇", "亲爱的", "乖", "亲一个", "抱抱", "在一起", "我养你"]

    // MARK: - 加载

    private static func load() {
        guard !loaded else { return }
        loaded = true
        globalBan = groupBan
        newBan = newStageBan
        guard let url = Bundle.main.url(forResource: "LoveSOP", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let meta = root["meta"] as? [String: Any] {
            if let g = meta["全局禁词"] as? [String], !g.isEmpty { globalBan = g }
            if let n = meta["刚认识额外禁词"] as? [String], !n.isEmpty { newBan = n }
            if let a = meta["去AI味禁词"] as? [String], !a.isEmpty { aiBan = a }
            if let m = meta["句子长度上限"] as? Int, m > 0 { maxLen = m }
        }
        if let ss = root["scenes"] as? [[String: Any]] {
            scenes = ss.map { s in
                Scene(key: (s["key"] as? String) ?? "",
                      name: (s["name"] as? String) ?? "",
                      keywords: (s["keywords"] as? [String]) ?? [],
                      lines: (s["lines"] as? [String: [String]]) ?? [:])
            }
        }
    }

    // MARK: - 阶段判定（SOP 第 1 步）

    static func stageKey(_ text: String) -> String {
        let t = text
        let has: ([String]) -> Bool = { ws in ws.contains { t.contains($0) } }
        if has(["刚认识", "刚加", "相亲", "第一次聊", "刚聊", "朋友介绍的", "还没见过"]) {
            return "new"
        }
        if has(["女朋友", "男朋友", "老公", "老婆", "对象", "在一起了", "谈了一年", "处对象", "我女友", "我男友"]) {
            return "together"
        }
        if has(["暧昧", "在追", "追她", "撩", "她是不是喜欢我", "他是不是喜欢我", "试探"]) {
            return "flirt"
        }
        switch SharedStore.stage {
        case "热恋期": return "together"
        case "暧昧期": return "flirt"
        default: break
        }
        return "talk"
    }

    private static func stageName(_ key: String) -> String {
        switch key {
        case "new": return "刚认识"
        case "talk": return "聊得开"
        case "flirt": return "暧昧"
        default: return "在一起"
        }
    }

    // MARK: - 主入口

    /// 只有出现恋爱专属信号时才接管，避免把职场「我好累」「辛苦了」误判成恋爱
    private static let gateWords = ["肚子痛", "肚子疼", "痛经", "大姨妈", "例假", "来事",
                                    "想我", "在干嘛", "干嘛呢", "吃醋", "前任", "表白", "喜欢我",
                                    "做我女朋友", "做我男朋友", "冷战", "异地", "自拍", "宝贝",
                                    "老公", "老婆", "男朋友", "女朋友", "刚认识", "暧昧", "约会",
                                    "亲一个", "抱抱", "晚安", "对象", "相亲",
                                    "睡了吗", "睡了没", "在不在", "在吗", "睡不着",
                                    "没回", "没消息", "不理我", "生气", "吵架", "闹别扭", "想见",
                                    "到家", "到了", "回家了", "困了", "睡觉", "想我", "想你",
                                    "第一次见面", "我没事", "随便", "对不起", "和好", "见家长",
                                    "结婚", "买房", "将来", "吐槽", "冷淡", "话少", "我胖", "配不上",
                                    "住院", "手术", "在医院", "亲戚", "彩礼", "嫁妆", "提亲", "盘问", "催婚",
                                    "阿姨", "叔叔", "挣多少", "赚多少", "催我", "问我",
                                    "刷手机", "玩手机", "打游戏", "花了", "超支", "买单",
                                    "父母反对", "不同意", "看不上我",
                                    "哭了", "崩溃", "爱我吗", "几个女朋友", "公开", "朋友圈",
                                    "合照", "官宣", "婆媳", "你妈说", "未来婆婆"]

    static func plan(_ raw: String) -> Result? {
        load()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, !scenes.isEmpty else { return nil }
        guard gateWords.contains(where: { text.contains($0) }) else { return nil }

        // SOP 第 2 步：场景打分（长词权重更高）
        var best: Scene?
        var bestScore = 0
        for s in scenes {
            var sc = 0
            for k in s.keywords where text.contains(k) {
                sc += k.count >= 3 ? 3 : 2
            }
            if sc > bestScore { bestScore = sc; best = s }
        }
        guard let scene = best, bestScore > 0 else { return nil }

        let stage = stageKey(text)
        // SOP 第 3 步 + 红线过滤
        var pool = scene.lines[stage] ?? []
        if stage == "new" {
            pool = pool.filter { line in !newBan.contains { line.contains($0) } }
        }
        pool = pool.filter { line in !globalBan.contains { line.contains($0) } }
        // 去 AI 味硬校验：禁词命中或超长（30 字）直接丢弃，宁可少一条不上 ai 味句子
        pool = pool.filter { line in
            line.count <= maxLen && !aiBan.contains { line.contains($0) }
        }
        guard !pool.isEmpty else { return nil }

        // 轮换：同一句话多点几次不会永远是同 4 条
        turn += 1
        let n = min(5, pool.count)
        var picked: [String] = []
        var idx = (turn * 2 + text.count) % pool.count
        while picked.count < n {
            picked.append(pool[idx % pool.count])
            idx += 1
            if idx > pool.count * 3 { break }
        }

        let badge = "🎯 恋爱SOP · \(stageName(stage)) · \(scene.name)"
        return Result(badge: badge, replies: uniq(picked))
    }

    private static func uniq(_ xs: [String]) -> [String] {
        var seen = Set<String>()
        return xs.filter { seen.insert($0).inserted }
    }
}
