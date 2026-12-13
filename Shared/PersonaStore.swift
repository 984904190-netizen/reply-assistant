import Foundation

// MARK: - 模式库数据模型（与网页版/安卓版共用同一套 PersonaDB.json）

struct ModeItem: Codable, Identifiable, Hashable {
    let id: String
    let em: String
    let name: String
    let desc: String
}

struct ModeGroup: Codable, Identifiable, Hashable {
    let name: String
    let modes: [ModeItem]
    var id: String { name }
}

struct PersonaDB: Codable {
    let groups: [ModeGroup]
    let parseIds: [String]
    let genericDemo: [String]
    let stages: [String]
    let stageDesc: [String: String]
    let demos: [String: [String]]

    var isParseMode: (String) -> Bool { { parseIds.contains($0) } }
}

enum PersonaStore {
    static let shared: PersonaDB = {
        guard let url = Bundle.main.url(forResource: "PersonaDB", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let db = try? JSONDecoder().decode(PersonaDB.self, from: data)
        else {
            return PersonaDB(groups: [], parseIds: [], genericDemo: [], stages: [], stageDesc: [:], demos: [:])
        }
        return db
    }()
}

// MARK: - App Group 共享存储（主 App 与键盘扩展之间共享配置与上下文）

enum SharedStore {
    static let appGroupId = "group.com.replybuddy.shared"
    private static var d: UserDefaults { UserDefaults(suiteName: appGroupId) ?? .standard }

    static var apiKey: String {
        get { d.string(forKey: "api_key") ?? "" }
        set { d.set(newValue, forKey: "api_key") }
    }
    static var apiBase: String {
        get { d.string(forKey: "api_base") ?? "https://api.openai.com/v1/chat/completions" }
        set { d.set(newValue, forKey: "api_base") }
    }
    static var apiModel: String {
        get { d.string(forKey: "api_model") ?? "gpt-4o-mini" }
        set { d.set(newValue, forKey: "api_model") }
    }
    static var stage: String {
        get { d.string(forKey: "stage") ?? "暧昧期" }
        set { d.set(newValue, forKey: "stage") }
    }

    /// 聊天上下文（最近 N 条，跨 App/键盘共享）——对标心动嘴替的上下文记忆
    static func historyMessages() -> [(role: String, text: String)] {
        guard let arr = d.array(forKey: "history") as? [[String: String]] else { return [] }
        return arr.compactMap { item in
            guard let r = item["role"], let t = item["text"] else { return nil }
            return (r, t)
        }
    }

    static func appendHistory(role: String, text: String) {
        var arr = (d.array(forKey: "history") as? [[String: String]]) ?? []
        arr.append(["role": role, "text": text])
        if arr.count > 50 { arr = Array(arr.suffix(50)) }   // 保留最近 50 条
        d.set(arr, forKey: "history")
    }

    static func clearHistory() { d.removeObject(forKey: "history") }

    /// 把上下文拼成文本块（喂给大模型）
    static func contextText(limit: Int = 30) -> String {
        let msgs = historyMessages().suffix(limit)
        guard !msgs.isEmpty else { return "" }
        return msgs.map {
            "\($0.role == "them" ? "对方" : "我")：\($0.text)"
        }.joined(separator: "\n")
    }
}
