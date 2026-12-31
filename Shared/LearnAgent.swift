import Foundation
import Combine

/// 学习体（LearnAgent）
/// 定位：把 SOP 里学到的「技巧 + 场景 + 真人句」按对方的话重排成能直接发出去的句子，
/// 并且把你自己教给它的真人原话存进本地库，越用越像真人。
/// 三条硬规矩：只收真人说过的原话；一句不超过 30 字；AI 味词一律不收。
/// 不联网、不自动编句，库里的每一句都能追到来源。
struct LearnedItem: Codable, Identifiable {
    var id: String
    var text: String
    var modeId: String
    var modeName: String
    var source: String
    var addedAt: Double
    var hits: Int
}

final class LearnStore: ObservableObject {
    static let shared = LearnStore()
    @Published private(set) var items: [LearnedItem] = []

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("LearnStore.json")
    }

    private init() { load() }

    private func load() {
        guard let d = try? Data(contentsOf: fileURL) else { return }
        items = (try? JSONDecoder().decode([LearnedItem].self, from: d)) ?? []
    }

    private func persist() {
        guard let d = try? JSONEncoder().encode(items) else { return }
        try? d.write(to: fileURL, options: .atomic)
    }

    enum Reject: String {
        case empty = "先写一句真人说过的原话"
        case tooLong = "超过 30 字，拆短一点再教"
        case aiFlavor = "这句像 AI 写的，换一句真人原话"
        case duplicate = "库里已经有这句了"
    }

    @discardableResult
    func absorb(_ text: String, modeId: String, modeName: String, source: String) -> Reject? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .empty }
        guard t.count <= 30 else { return .tooLong }
        guard !LearnAgent.looksAI(t) else { return .aiFlavor }
        guard !items.contains(where: { $0.text == t }) else { return .duplicate }
        items.insert(LearnedItem(id: UUID().uuidString,
                                 text: t,
                                 modeId: modeId,
                                 modeName: modeName,
                                 source: source.isEmpty ? "自己收录" : source,
                                 addedAt: Date().timeIntervalSince1970,
                                 hits: 0), at: 0)
        persist()
        return nil
    }

    func boost(_ text: String) {
        guard let i = items.firstIndex(where: { $0.text == text }) else { return }
        items[i].hits += 1
        persist()
    }

    func forMode(_ modeId: String, limit: Int = 2) -> [LearnedItem] {
        let list = items.filter { $0.modeId == modeId }
            .sorted { $0.hits == $1.hits ? $0.addedAt > $1.addedAt : $0.hits > $1.hits }
        return Array(list.prefix(limit))
    }

    func remove(_ id: String) {
        items.removeAll { $0.id == id }
        persist()
    }

    var count: Int { items.count }
    var modeCount: Int { Set(items.map { $0.modeId }).count }
}

enum LearnAgent {
    struct Plan {
        let modeId: String
        let badge: String
        let when: String
        let reason: String
        let techs: [String]
        let replies: [String]
        let learnedCount: Int
    }

    /// 出现这些词就当成 AI 腔，不收进库
    static let aiFlavor = ["首先", "其次", "值得", "本质上", "希望我们", "综上所述",
                           "总的来说", "值得注意的是", "希望对你有所帮助", "让我们", "赋能", "闭环"]

    static func looksAI(_ t: String) -> Bool {
        aiFlavor.contains { t.contains($0) }
    }

    /// 学习体出句：智能判模式 → 先放你教过的句子 → 再补内置句 → 附两条技巧
    static func plan(_ raw: String) -> Plan? {
        guard let m = ModeSOP.matchSmart(raw) else { return nil }
        return plan(raw: raw, modeId: m.id, hitText: m.hit, score: m.score,
                    group: ModeSOP.groupName(m.id), name: ModeSOP.modeName(m.id))
    }

    /// 指定模式出句（手动挑模式、或教完一句立刻看效果）
    static func plan(raw: String, modeId: String) -> Plan? {
        let group = ModeSOP.groupName(modeId)
        let name = ModeSOP.modeName(modeId)
        let score = ModeSOP.score(raw, modeId: modeId)
        let hit = ModeSOP.hitWord(raw, modeId: modeId)
        return plan(raw: raw, modeId: modeId, hitText: hit, score: score, group: group, name: name)
    }

    private static func plan(raw: String, modeId: String, hitText: String, score: Int,
                            group: String, name: String) -> Plan? {
        let base = ModeSOP.plan(modeId: modeId, hint: raw)
        let learned = LearnStore.shared.forMode(modeId)
        let packed = LearnPackStore.shared.lines(for: modeId)
        let paired = LearnPackStore.shared.dialogueReply(modeId: modeId, input: raw).map { [$0] } ?? []
        var pool = paired + learned.map { $0.text } + packed + (base?.replies ?? [])
        var seen = Set<String>()
        pool = pool.filter { $0.count <= 30 && seen.insert($0).inserted }
        guard !pool.isEmpty else { return nil }

        var reason = hitText.isEmpty ? "按你说的内容判到这个模式" : "命中「\(hitText)」\(score) 分"
        reason += learned.isEmpty ? " · 这个模式你还没教过，先看内置句" : " · 有 \(learned.count) 句是你教的"
        let badge = group.isEmpty ? "🧠 学习体 · \(name)" : "🧠 学习体 · \(group) · \(name)"
        return Plan(modeId: modeId,
                    badge: badge,
                    when: ModeSOP.when(modeId),
                    reason: reason,
                    techs: Array((LearnPackStore.shared.techs(for: modeId) + ModeSOP.tips(modeId)).prefix(2)),
                    replies: Array(pool.prefix(4)),
                    learnedCount: learned.count)
    }
}


// MARK: - 训练面板（自动学习统计）

struct TrainingStat {
    let modeId: String
    let group: String
    let name: String
    let learned: Int
    let target: Int
    var progress: Double {
        guard target > 0 else { return 0 }
        return min(1, Double(learned) / Double(target))
    }
}

extension LearnAgent {
    /// 训练目标：每个常用模式练到 6 句（够轮换、不重复）
    static func training(target: Int = 6) -> [TrainingStat] {
        let detailed = ModeSOP.allModesDetailed()
        let counts = ModeSOP.allModes()
        let linesOf = Dictionary(uniqueKeysWithValues: counts.map { ($0.id, $0.lines.count) })
        return detailed.map { m in
            TrainingStat(modeId: m.id,
                         group: m.group,
                         name: m.name,
                         learned: LearnStore.shared.forMode(m.id, limit: 99).count,
                         target: target)
        }
        .filter { (linesOf[$0.modeId] ?? 0) >= 6 }
    }

    /// 下一批该练哪些：还没练满的，先补句少的、内置句多的模式
    static func recommendTraining(limit: Int = 4) -> [TrainingStat] {
        let linesOf = Dictionary(uniqueKeysWithValues: ModeSOP.allModes().map { ($0.id, $0.lines.count) })
        return training()
            .filter { $0.learned < $0.target }
            .sorted { a, b in
                if a.learned != b.learned { return a.learned < b.learned }
                let la = linesOf[a.modeId] ?? 0
                let lb = linesOf[b.modeId] ?? 0
                if la != lb { return la > lb }
                return a.modeId < b.modeId
            }
            .prefix(limit)
            .map { $0 }
    }

    /// 只看你自己的句子：这个模式你常用哪些开头（纯统计，不生成新句）
    static func profileHead(modeId: String, minCount: Int = 2) -> String? {
        let mine = LearnStore.shared.forMode(modeId, limit: 99).map { $0.text }
        guard mine.count >= minCount else { return nil }
        var heads: [String: Int] = [:]
        for t in mine {
            let h = String(t.prefix(3))
            heads[h, default: 0] += 1
        }
        let top = heads.filter { $0.value >= minCount }
            .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }
            .prefix(2)
            .map { "「\($0.key)…」\($0.value) 句" }
        return top.isEmpty ? nil : top.joined(separator: "、")
    }
}
