import Foundation

/// 通用接话 SOP（多模式）执行器
/// 数据源：Shared/GeneralSOP.json —— 模式 → 场景 → 语气档 → 禁词/长度过滤 → 5 条候选
/// 与 LoveEngine 的分工：恋爱类先由 LoveEngine 接管，本引擎只处理职场/客户/谈判/社交/朋友/长辈/微信
enum GeneralEngine {

    struct Scene {
        let mode: String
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
    private static var modeNames: [String: String] = [:]
    private static var ban: [String] = []
    private static var aiBan: [String] = ["首先", "其次", "总之", "综上", "与此同时", "不仅如此"]
    private static var maxLen = 30
    private static var turn = 0

    /// 只有出现这些明显信号才接管，避免把闲聊吃掉
    private static let gateWords = ["领导", "老板", "上司", "经理", "总监", "甲方", "客户", "同事",
                                    "面试", "绩效", "加薪", "涨工资", "晋升", "汇报", "甩锅", "背锅",
                                    "批评我", "表扬我", "夸我", "辛苦了", "加班", "任务", "排期",
                                    "报价", "太贵", "砍价", "折扣", "优惠", "合同", "签单", "成交",
                                    "投诉", "差评", "退款", "回访", "谈条件", "让步", "底线", "谈不拢",
                                    "敬酒", "饭局", "酒桌", "冷场", "没话聊", "第一次见面", "加个微信",
                                    "帮我个忙", "麻烦您", "在吗", "借钱", "还我", "周转", "手头紧",
                                    "不去", "约我", "烦死了", "气死我了", "吐槽", "委屈",
                                    "我买了", "升职了", "考过了", "晒一下",
                                    "催婚", "什么时候结婚", "要孩子", "你看人家", "人家孩子",
                                    "转给你", "养生", "@所有人", "群里说", "表个态",
                                    "回晚了", "没回你", "已读不回", "你怎么不回", "误会", "想多",
                                    "自我介绍", "辞职", "离职", "抢功", "白干", "尾款", "打款",
                                    "失恋", "分手了", "白事", "丧事", "去世", "父母生病", "检查出"]

    private static func load() {
        guard !loaded else { return }
        loaded = true
        guard let url = Bundle.main.url(forResource: "GeneralSOP", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let meta = root["meta"] as? [String: Any] {
            let g = (meta["全局禁词"] as? [String]) ?? []
            let a = (meta["去AI味禁词"] as? [String]) ?? []
            ban = g
            if !a.isEmpty { aiBan = a }
            if let m = meta["句子长度上限"] as? Int, m > 0 { maxLen = m }
        }
        if let modes = root["模式"] as? [[String: Any]] {
            for m in modes {
                if let k = m["key"] as? String, let n = m["name"] as? String { modeNames[k] = n }
            }
        }
        if let ss = root["scenes"] as? [[String: Any]] {
            scenes = ss.map { s in
                Scene(mode: (s["mode"] as? String) ?? "",
                      key: (s["key"] as? String) ?? "",
                      name: (s["name"] as? String) ?? "",
                      keywords: (s["keywords"] as? [String]) ?? [],
                      lines: (s["lines"] as? [String: [String]]) ?? [:])
            }
        }
    }

    /// 语气档：对上 / 平级 / 亲近
    static func toneKey(_ text: String) -> String {
        let has: ([String]) -> Bool = { ws in ws.contains { text.contains($0) } }
        if has(["领导", "老板", "上司", "经理", "总监", "客户", "甲方", "面试", "老师", "您", "总"]) {
            return "formal"
        }
        if has(["我妈", "我爸", "妈", "爸", "姑", "姨", "舅", "叔", "奶奶", "爷爷", "家里", "老婆", "老公"]) {
            return "close"
        }
        return "peer"
    }

    private static func toneName(_ key: String) -> String {
        switch key {
        case "formal": return "对上"
        case "close": return "亲近"
        default: return "平级"
        }
    }

    static func plan(_ raw: String) -> Result? {
        load()
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, !scenes.isEmpty else { return nil }
        guard gateWords.contains(where: { text.contains($0) }) else { return nil }

        var best: Scene?
        var bestScore = 0
        for s in scenes {
            var sc = 0
            for k in s.keywords where text.contains(k) {
                sc += k.count >= 3 ? 3 : 2
            }
            if sc > bestScore { bestScore = sc; best = s }
        }
        // 阈值 4：只有一个两字词命中时不出手，宁可不管也不要瞎接
        guard let scene = best, bestScore >= 4 else { return nil }

        let tone = toneKey(text)
        var pool = scene.lines[tone] ?? []
        pool = pool.filter { line in !ban.contains { line.contains($0) } }
        pool = pool.filter { line in line.count <= maxLen && !aiBan.contains { line.contains($0) } }
        guard !pool.isEmpty else { return nil }

        turn += 1
        let n = min(5, pool.count)
        var picked: [String] = []
        var idx = (turn * 2 + text.count) % pool.count
        while picked.count < n {
            picked.append(pool[idx % pool.count])
            idx += 1
            if idx > pool.count * 3 { break }
        }

        let modeName = modeNames[scene.mode] ?? scene.mode
        let badge = "🧩 接话SOP · \(modeName) · \(scene.name) · \(toneName(tone))"
        return Result(badge: badge, replies: uniq(picked))
    }

    private static func uniq(_ xs: [String]) -> [String] {
        var seen = Set<String>()
        return xs.filter { seen.insert($0).inserted }
    }
}
