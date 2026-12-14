import Foundation

/// 拼音引擎：把用户输入的字母串解析成中文候选。
///
/// 数据来源：
/// - 单字表：《现代汉语频率词典》字频表 × pinyin-data 全字符拼音表
/// - 词组表：phrase-pinyin-data 词组拼音 × jieba 词频
///
/// 核心是「音节切分」：输入 "nihao" 时先尝试整串命中词组（→ 你好）；
/// 命中不到就按最长音节切分成 ni + hao，再用单字表组合候选。
enum PinyinEngine {

    // MARK: - 数据

    struct DB: Decodable {
        let v: Int
        let syl: [String]
        let c: [String: String]     // 音节 -> 候选字串（已按字频排序）
        let cp: [String: String]    // 音节前缀 -> 候选字串
        let p: [String: [String]]   // 音节串 -> 候选词
        let pp: [String: [String]]  // 音节串前缀 -> 候选词
    }

    private static var db: DB?
    private static var syllableSet: Set<String>?

    /// 加载拼音库。主 App 与键盘扩展各自打包一份 PinyinDB.json。
    static func load() -> DB {
        if let db = db { return db }
        guard let url = Bundle.main.url(forResource: "PinyinDB", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let d = try? JSONDecoder().decode(DB.self, from: data)
        else {
            let empty = DB(v: 0, syl: [], c: [:], cp: [:], p: [:], pp: [:])
            db = empty
            return empty
        }
        db = d
        return d
    }

    /// 预热拼音库，避免首次输入时的解码延迟。
    static func warmUp() {
        _ = load()
        _ = legalSyllables
    }

    /// 合法音节集合（缓存，避免每次切分都重建）
    private static var legalSyllables: Set<String> {
        if let s = syllableSet { return s }
        let s = Set(load().syl)
        syllableSet = s
        return s
    }

    // MARK: - 音节切分

    /// 把字母串切分成音节序列（最长音节优先的贪心）。
    static func segment(_ s: String) -> [String] {
        let legal = legalSyllables
        let chars = Array(s)
        var result: [String] = []
        var i = 0
        while i < chars.count {
            var matched = false
            for len in stride(from: min(6, chars.count - i), through: 1, by: -1) {
                let piece = String(chars[i..<(i + len)])
                if legal.contains(piece) {
                    result.append(piece)
                    i += len
                    matched = true
                    break
                }
            }
            if !matched {
                result.append(String(chars[i]))
                i += 1
            }
        }
        return result
    }

    // MARK: - 候选生成

    /// 给定已输入的字母串（如 "nihao"），返回候选中文，按优先级排序。
    static func candidates(for input: String, limit: Int = 24) -> [String] {
        let s = input.lowercased().trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty,
              s.allSatisfy({ $0.isLetter && $0.isASCII }) else { return [] }
        let d = load()
        var out: [String] = []
        var seen = Set<String>()

        func push(_ w: String) {
            guard !w.isEmpty, !seen.contains(w) else { return }
            seen.insert(w)
            out.append(w)
        }

        // A. 整串直接命中词组（"nihao" → 你好）
        if let words = d.p[s] {
            for w in words { push(w) }
        }
        // B. 词组前缀命中（"niha" → 你好/你妈…，真输入法也会提示）
        if let words = d.pp[s] {
            for w in words { push(w) }
        }

        let segs = segment(s)

        // C. 前缀单字（"n" → 拿/那/哪…，这是输入单个字母时的候选来源）
        if let chars = d.cp[s], !chars.isEmpty {
            for ch in chars.prefix(14) { push(String(ch)) }
        }

        // D. 最长词前缀 + 余下单字（"nihaoshijie" → 你好 + 世/时/事…）
        if segs.count >= 2 {
            for k in stride(from: segs.count - 1, through: 1, by: -1) {
                let prefix = segs[0..<k].joined()
                guard let words = d.p[prefix], !words.isEmpty else { continue }
                let rest = segs[k...].joined()
                let restCands = wordCandidates(rest, limit: 5)
                for w in words.prefix(3) {
                    push(w)
                    for r in restCands { push(w + r) }
                }
                break
            }
        }

        // E. 逐音节单字：单音节铺开候选字；多音节做组合
        if segs.count == 1 {
            for ch in (d.c[segs[0]] ?? "").prefix(16) { push(String(ch)) }
        } else if segs.count <= 5 {
            var lists: [[String]] = []
            for seg in segs {
                lists.append((d.c[seg] ?? "").prefix(5).map(String.init))
            }
            if lists.allSatisfy({ !$0.isEmpty }) {
                var idx = [Int](repeating: 0, count: lists.count)
                var guardCount = 0
                while guardCount < 48 {
                    guardCount += 1
                    push(idx.enumerated().map { lists[$0.offset][$0.element] }.joined())
                    var i = lists.count - 1
                    while i >= 0 {
                        idx[i] += 1
                        if idx[i] < lists[i].count { break }
                        idx[i] = 0
                        i -= 1
                    }
                    if i < 0 { break }
                }
            }
        }

        return Array(out.prefix(limit))
    }

    /// 一个音节串的整体候选（优先整词，否则单字首选项）。
    static func wordCandidates(_ s: String, limit: Int = 8) -> [String] {
        let d = load()
        if let words = d.p[s], !words.isEmpty { return Array(words.prefix(limit)) }
        let segs = segment(s)
        var out: [String] = []
        for seg in segs {
            if let ch = (d.c[seg] ?? "").first { out.append(String(ch)) }
        }
        return out.isEmpty ? [] : [out.joined()]
    }
}
