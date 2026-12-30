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
    var corpus: [String: [String]] = [:]   // 运行时从 CorpusDB.json 合并，JSON 里可以没有

    var isParseMode: (String) -> Bool { { parseIds.contains($0) } }

    // 关键修复：自定义解码，任一字段缺失都用默认值兜底。
    // 系统自动合成的 Codable 解码遇到缺失的非 Optional 字段会抛 keyNotFound，
    // 整个 PersonaDB 解码失败 → 走空库 → 分组/宫格全部消失、按钮变灰。
    enum CodingKeys: String, CodingKey {
        case groups, parseIds, genericDemo, stages, stageDesc, demos, corpus
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        groups      = try c.decodeIfPresent([ModeGroup].self, forKey: .groups) ?? []
        parseIds    = try c.decodeIfPresent([String].self, forKey: .parseIds) ?? []
        genericDemo = try c.decodeIfPresent([String].self, forKey: .genericDemo) ?? []
        stages      = try c.decodeIfPresent([String].self, forKey: .stages) ?? ["暧昧期", "热恋期", "冷静期", "分手边缘"]
        stageDesc   = try c.decodeIfPresent([String: String].self, forKey: .stageDesc) ?? [:]
        demos       = try c.decodeIfPresent([String: [String]].self, forKey: .demos) ?? [:]
        corpus      = try c.decodeIfPresent([String: [String]].self, forKey: .corpus) ?? [:]
    }

    // 自定义 init(from:) 后编译器不再自动合成成员初始化器，这里显式补回（空库 fallback 用）
    init(groups: [ModeGroup], parseIds: [String], genericDemo: [String],
         stages: [String], stageDesc: [String: String], demos: [String: [String]],
         corpus: [String: [String]] = [:]) {
        self.groups = groups
        self.parseIds = parseIds
        self.genericDemo = genericDemo
        self.stages = stages
        self.stageDesc = stageDesc
        self.demos = demos
        self.corpus = corpus
    }
}

enum PersonaStore {
    static let shared: PersonaDB = {
        guard let url = Bundle.main.url(forResource: "PersonaDB", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              var db = try? JSONDecoder().decode(PersonaDB.self, from: data)
        else {
            return PersonaDB(groups: [], parseIds: [], genericDemo: [], stages: [], stageDesc: [:], demos: [:])
        }
        // 加载真实开源话术库并合并
        if let cUrl = Bundle.main.url(forResource: "CorpusDB", withExtension: "json"),
           let cData = try? Data(contentsOf: cUrl),
           let corpus = try? JSONDecoder().decode([String: [String]].self, from: cData) {
            db.corpus = corpus
        }
        return db
    }()

    /// 取某模式的候选：真实话术优先随机轮换，不足则补手写演示
    static func replies(id: String, n: Int = 3) -> [String] {
        let real = shared.corpus[id] ?? []
        let hand = shared.demos[id] ?? []
        let pool = real.count >= n ? real : real + hand
        if pool.isEmpty { return Array(shared.genericDemo.prefix(n)) }
        return Array(pool.shuffled().prefix(n))
    }

    /// 内置分组 + 本机自定义人设分组（与网页版「🎭 我的」一致）
    static func allGroups() -> [ModeGroup] {
        var groups = shared.groups
        let custom = SharedStore.customPersonas
        if !custom.isEmpty {
            groups.append(ModeGroup(name: "🎭 我的", modes: custom))
        }
        return groups
    }

    static func mode(id: String) -> ModeItem? {
        for g in allGroups() {
            if let m = g.modes.first(where: { $0.id == id }) { return m }
        }
        return nil
    }
}

// MARK: - 本地存储（自签兼容版：不使用 App Group，避免 entitlement 与证书不匹配导致键盘被系统杀掉）
// 主 App 与键盘扩展是两个独立进程，各自用 UserDefaults.standard 存自己的配置。
// 键盘内提供 ⚙️ 设置面板直接配置 API Key，不再依赖主 App 写入共享区。

// MARK: - 免费 API 一键预设（智谱 BigModel / 本地 Ollama）
enum ApiPreset: String, CaseIterable {
    case zhipu = "zhipu"
    case ollama = "ollama"

    var title: String {
        switch self {
        case .zhipu: return "🆓 智谱 BigModel（永久免费）"
        case .ollama: return "💻 本地 Ollama（离线免费）"
        }
    }
    var base: String {
        switch self {
        case .zhipu: return "https://open.bigmodel.cn/api/paas/v4/chat/completions"
        case .ollama: return "http://localhost:11434/v1/chat/completions"
        }
    }
    var model: String {
        switch self {
        case .zhipu: return "glm-4.7-flash"
        case .ollama: return "qwen2.5:1.5b"
        }
    }
    /// 智谱保留用户自己的 Key；Ollama 不校验 Key，填占位值即可让开关生效
    var fixedKey: String? {
        switch self {
        case .zhipu: return nil
        case .ollama: return "ollama"
        }
    }
    var note: String {
        switch self {
        case .zhipu: return "已填入智谱免费地址与 glm-4.7-flash，并开启在线起草（离线库逐条校验）。请把在 bigmodel.cn 申请的 API Key 粘贴到上方 Key 栏（官方标价 0 元，长期免费）。"
        case .ollama: return "已填入本机 Ollama，默认关闭在线、走纯离线精选真人库（秒回且质量最稳）。想试本地模型可手动打开下方在线开关；真机连电脑请把 localhost 改为电脑局域网 IP。"
        }
    }
    /// 智谱在线质量好，默认开；本地 1.5B CPU 推理慢且易答非所问，默认关（纯离线）
    var defaultOnline: Bool {
        switch self {
        case .zhipu: return true
        case .ollama: return false
        }
    }
}

enum SharedStore {
    private static var d: UserDefaults { .standard }

    static var apiPreset: String {
        get { d.string(forKey: "api_preset") ?? "zhipu" }
        set { d.set(newValue, forKey: "api_preset") }
    }
    static var apiKey: String {
        get { d.string(forKey: "api_key") ?? "" }
        set { d.set(newValue, forKey: "api_key") }
    }
    static var apiBase: String {
        get { d.string(forKey: "api_base") ?? ApiPreset.zhipu.base }
        set { d.set(newValue, forKey: "api_base") }
    }
    static var apiModel: String {
        get { d.string(forKey: "api_model") ?? ApiPreset.zhipu.model }
        set { d.set(newValue, forKey: "api_model") }
    }

    /// 一键应用免费预设；主 App 与键盘各自写入本机 UserDefaults
    static func applyPreset(_ p: ApiPreset) {
        apiPreset = p.rawValue
        apiBase = p.base
        apiModel = p.model
        if let k = p.fixedKey { apiKey = k }
        smartOnline = p.defaultOnline
    }

    /// ElevenLabs API Key（AI 变声用，与文本大模型 Key 分开存，只存本机）
    static var elevenKey: String {
        get { d.string(forKey: "eleven_key") ?? "" }
        set { d.set(newValue, forKey: "eleven_key") }
    }

    /// 变声模式：local = 本机免费（默认，录完直接女变男，免 Key 免联网）；pc = 连同一 WiFi 的电脑；ai = 云端 AI
    static var voiceMode: String {
        get { d.string(forKey: "voice_mode") ?? "local" }
        set { d.set(newValue, forKey: "voice_mode") }
    }

    // MARK: 火山引擎（文字转语音 / 声优男声）

    /// 火山引擎语音合成 AppID（控制台 → 语音技术 → 应用列表）
    static var volcanoAppID: String {
        get { d.string(forKey: "volcano_appid") ?? "" }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "volcano_appid") }
    }

    /// 火山引擎 Access Token（只存本机，不上传）
    static var volcanoToken: String {
        get { d.string(forKey: "volcano_token") ?? "" }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "volcano_token") }
    }

    /// Cluster，语音合成一般填 volcano_tts
    static var volcanoCluster: String {
        get {
            let v = d.string(forKey: "volcano_cluster") ?? ""
            return v.isEmpty ? "volcano_tts" : v
        }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "volcano_cluster") }
    }

    /// 普通男声音色 ID
    static var ttsMaleVoice: String {
        get {
            let v = d.string(forKey: "tts_male_voice") ?? ""
            return v.isEmpty ? "zh_male_beijingxiaoye_moon_bigtts" : v
        }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "tts_male_voice") }
    }

    /// 声优男声音色 ID（更有情绪、更年轻）
    static var ttsActorVoice: String {
        get {
            let v = d.string(forKey: "tts_actor_voice") ?? ""
            return v.isEmpty ? "zh_male_yangguangqingnian_moon_bigtts" : v
        }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "tts_actor_voice") }
    }

    /// 音色转换（变声）用的 Cluster，一般填 volcano_vc
    static var volcanoVCCluster: String {
        get {
            let v = d.string(forKey: "volcano_vc_cluster") ?? ""
            return v.isEmpty ? "volcano_vc" : v
        }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "volcano_vc_cluster") }
    }

    /// 音色转换的目标音色（VC_ 开头，火山音色列表里的 ID）
    static var volcanoVCVoice: String {
        get {
            let v = d.string(forKey: "volcano_vc_voice") ?? ""
            return v.isEmpty ? "VC_BV006_streaming" : v
        }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "volcano_vc_voice") }
    }

    /// 电脑变声服务的局域网地址（IP:端口），服务端默认监听 8765
    static var voicePCHost: String {
        get { d.string(forKey: "voice_pc_host") ?? "192.168.1.37:8765" }
        set { d.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "voice_pc_host") }
    }
    static var stage: String {
        get { d.string(forKey: "stage") ?? "暧昧期" }
        set { d.set(newValue, forKey: "stage") }
    }

    /// 🪄 智能识别开关：开启后点 ✨ 不再按手动模式生成，而是自动识别关系/意图出回复
    static var smartOn: Bool {
        get { d.bool(forKey: "smart_on") }
        set { d.set(newValue, forKey: "smart_on") }
    }

    /// 🪄 智能模式在线生成开关（默认开）：有 API Key 时在线写、离线库校验；无 Key 或断网自动离线
    static var smartOnline: Bool {
        get { d.object(forKey: "smart_online") as? Bool ?? true }
        set { d.set(newValue, forKey: "smart_online") }
    }

    /// 📦 离线优先开关（默认开）：离线精选库 + 真人语录库优先出稿，
    /// 在线模型只在离线条数不足时补足；关闭则恢复「在线先写、离线兜底」。
    static var offlineFirst: Bool {
        get { d.object(forKey: "offline_first") as? Bool ?? true }
        set { d.set(newValue, forKey: "offline_first") }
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

    /// 自定义人设（只存本机，不依赖 App Group）
    static var customPersonas: [ModeItem] {
        get {
            guard let data = d.data(forKey: "custom_personas"),
                  let arr = try? JSONDecoder().decode([ModeItem].self, from: data) else { return [] }
            return arr
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            d.set(data, forKey: "custom_personas")
        }
    }

    static func addCustomPersona(name: String, em: String, desc: String) -> ModeItem {
        let m = ModeItem(id: "c\(Int(Date().timeIntervalSince1970))", em: em.isEmpty ? "🎭" : em,
                         name: name.isEmpty ? "我的风格" : name,
                         desc: desc.isEmpty ? "用我自己的说话风格回复" : desc)
        var arr = customPersonas
        arr.append(m)
        customPersonas = arr
        return m
    }

    static func removeCustomPersona(id: String) {
        customPersonas = customPersonas.filter { $0.id != id }
    }

    /// 把上下文拼成文本块（喂给大模型）
    static func contextText(limit: Int = 30) -> String {
        let msgs = historyMessages().suffix(limit)
        guard !msgs.isEmpty else { return "" }
        return msgs.map {
            "\($0.role == "them" ? "对方" : "我")：\($0.text)"
        }.joined(separator: "\n")
    }
}
