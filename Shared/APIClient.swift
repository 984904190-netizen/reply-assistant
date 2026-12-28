import Foundation

enum LLMError: LocalizedError {
    case noKey
    case http(String)

    var errorDescription: String? {
        switch self {
        case .noKey: return "未配置 API Key，请在设置里填写（键盘内点 ⚙️ 也能填）"
        case .http(let s): return "接口错误：\(s.prefix(200))"
        }
    }
}

/// OpenAI 兼容接口客户端（OpenAI / DeepSeek / Kimi / qwen-vl 等均可）
enum APIClient {

    /// 生成 3 条候选回复（解析模式则返回 原话→含义｜应对）
    static func generate(mode: ModeItem, context: String, theirMsg: String, stage: String) async throws -> [String] {
        let sys = buildPrompt(mode: mode, stage: stage)
        var user = ""
        if !context.isEmpty { user += "聊天上下文：\n\(context)\n\n" }
        user += "输入内容：\(theirMsg.isEmpty ? "（无，请根据上下文主动生成）" : theirMsg)\n当前模式：\(mode.name)"

        let body: [String: Any] = [
            "model": SharedStore.apiModel,
            "temperature": 0.9,
            "messages": [
                ["role": "system", "content": sys],
                ["role": "user", "content": user]
            ]
        ]
        return try await post(body: body)
    }

    /// 💘 丘比特陪练：陪用户练聊天，给出对方可能的 3 种回应 + 应对建议
    static func practice(context: String, theirMsg: String, stage: String) async throws -> [String] {
        let stageDesc = PersonaStore.shared.stageDesc[stage] ?? ""
        let sys = """
        你是「丘比特聊天陪练」。扮演用户正在聊天的对象，陪用户练习对话。
        当前阶段：\(stage)（\(stageDesc)）。
        输出 JSON 数组共 3 条：第1条是对方最可能的回应，第2条是对方另一个可能的回应（语气不同），第3条是给用户的一句具体应对建议。
        口语化、像真人聊天，不要说明书腔。只输出 JSON 数组。
        """
        let user = "聊天上下文：\n\(context)\n\n对方最新一句：\(theirMsg.isEmpty ? "（无，请主动开局）" : theirMsg)"
        let body: [String: Any] = [
            "model": SharedStore.apiModel,
            "temperature": 0.95,
            "messages": [
                ["role": "system", "content": sys],
                ["role": "user", "content": user]
            ]
        ]
        return try await post(body: body)
    }

    /// 📷 截图分析：图片以 base64 JPEG 发给支持视觉的模型
    static func analyzeScreenshot(base64: String, stage: String) async throws -> [String] {
        let stageDesc = PersonaStore.shared.stageDesc[stage] ?? ""
        let sys = """
        你是聊天截图分析师。仔细读图里的对话，输出 JSON 数组共 3 条：
        第1条：对方的态度与好感信号（要具体，指出图里哪句话说明了什么）；
        第2条：当前聊天的节奏问题（谁在追逐、有没有话题终结、情绪趋势）；
        第3条：下一步策略 + 一条可以直接复制发送的回复。
        当前阶段：\(stage)（\(stageDesc)）。口语化、直接给结论。只输出 JSON 数组。
        """
        let body: [String: Any] = [
            "model": SharedStore.apiModel,
            "temperature": 0.7,
            "messages": [
                ["role": "system", "content": sys],
                ["role": "user", "content": [
                    ["type": "text", "text": "请分析这张聊天截图，按上面 3 条输出。"],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(base64)"]]
                ]]
            ]
        ]
        return try await post(body: body)
    }

    /// 🪄 智能模式：在线模型生成 → 离线库安全校验 → 不足补齐 → 异常自动降级离线
    /// 离线库永远握有最终放行权：关系称谓、语域、解读体、方向全部先过 guardReply。
    static func smartGenerate(text: String) async -> (badge: String, replies: [String], online: Bool) {
        let s = SmartReply.suggest(text: text, n: 6)
        let offline = s.replies.map { $0.text }
        let badge = "🪄 \(s.relationEm)\(s.relationName) ｜ 模式："
            + s.ranked.prefix(3).map { SmartReply.name($0.id) }.joined(separator: "、")
        guard SharedStore.smartOnline && !SharedStore.apiKey.isEmpty else {
            return (badge + " ｜ 离线", offline, false)
        }
        // 📦 v63 离线优先：离线精选库 + 真人语录库已经够数时，根本不联网。
        // 这样既省流量、避开免费档 429，也彻底杜绝模型瞎编。
        if SharedStore.offlineFirst && offline.count >= 6 {
            return (badge + " ｜ 离线精选（已够用）", offline, false)
        }
        do {
            let p = SmartReply.onlinePrompt(text: text)
            let raw = try await postMessages(system: p.system, user: p.user, temperature: 0.85)
            let merged = SmartReply.mergeGuarded(raw, offline: offline,
                                                 relationKey: s.relationKey,
                                                 decodeAsk: s.decodeAsk, want: 6)
            // 本地 1.5B 小模型实测易角色错乱、凭空编造：只要任意一条被离线校验拦下，
            // 整批草稿弃用，全部换成人工校验过的精选真人话，绝不把错话混进结果。
            let base = SharedStore.apiBase.lowercased()
            let isLocal = base.contains("localhost") || base.contains("127.0.0.1")
                || base.contains(":11434") || SharedStore.apiPreset == "ollama"
            let useMerged = !(isLocal && !merged.blocked.isEmpty)
            var finalReplies = useMerged ? merged.replies : offline
            var tag = raw.isEmpty ? "离线" : (useMerged ? "在线·已校验" : "本地模型未达标·纯精选")
            // 📦 v63 离线优先：在线结果只补缺口，离线条目整体排前。
            if SharedStore.offlineFirst {
                let onSet = Set(finalReplies.map { $0.replacingOccurrences(of: " ", with: "") })
                var mixed: [String] = []
                for o in offline where !mixed.contains(where: { $0.replacingOccurrences(of: " ", with: "") == o.replacingOccurrences(of: " ", with: "") }) {
                    mixed.append(o)
                }
                for o in finalReplies where !onSet.contains(o.replacingOccurrences(of: " ", with: "")) {
                    if !mixed.contains(where: { $0.replacingOccurrences(of: " ", with: "") == o.replacingOccurrences(of: " ", with: "") }) {
                        mixed.append(o)
                    }
                }
                finalReplies = Array(mixed.prefix(6))
                if offline.count >= 3 { tag = "离线精选 + 在线补足·已校验" }
            }
            return (badge + " ｜ " + tag, finalReplies, true)
        } catch {
            return (badge + " ｜ 离线（在线未连通）", offline, false)
        }
    }

    private static func postMessages(system: String, user: String, temperature: Double = 0.9) async throws -> [String] {
        let body: [String: Any] = [
            "model": SharedStore.apiModel,
            "temperature": temperature,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        return try await post(body: body)
    }

    /// 统一的 POST + 解析
    private static func post(body: [String: Any]) async throws -> [String] {
        let key = SharedStore.apiKey
        guard !key.isEmpty else { throw LLMError.noKey }
        guard let url = URL(string: SharedStore.apiBase) else { throw LLMError.http("接口地址无效：\(SharedStore.apiBase)") }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        // 本地 Ollama 1.5B 走 CPU 推理，首次加载可能超过 60s
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        // 免费档限流很紧（智谱约 1 并发），命中 429 / 1302 / 1305 自动退避重试
        var lastErr = ""
        for attempt in 0..<3 {
            if attempt > 0 {
                try await Task.sleep(nanoseconds: UInt64(attempt * 2_000_000_000))
            }
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = resp as? HTTPURLResponse
            let code = http?.statusCode ?? 0
            let msg = String(data: data, encoding: .utf8) ?? "网络错误"
            if code == 200 {
                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = obj["choices"] as? [[String: Any]],
                      let message = choices.first?["message"] as? [String: Any],
                      let text = message["content"] as? String
                else { throw LLMError.http("返回格式异常") }
                return parseStringArray(text)
            }
            lastErr = "HTTP \(code)：\(msg)"
            let retryable = code == 429 || (500..<600).contains(code)
                || msg.contains("\"1302\"") || msg.contains("\"1305\"")
            if !retryable || attempt == 2 { break }
        }
        throw LLMError.http(lastErr)
    }

    /// 模式提示词（与网页版逻辑一致：普通模式 3 条回复；解析模式输出 原话→含义｜应对）
    static func buildPrompt(mode: ModeItem, stage: String) -> String {
        let stageDesc = PersonaStore.shared.stageDesc[stage] ?? ""
        let jsonRule = "严格只输出 JSON 数组，格式 [\"内容1\",\"内容2\",\"内容3\"]，不要输出任何其他文字或代码块标记。"

        if PersonaStore.shared.parseIds.contains(mode.id) {
            return """
            \(mode.desc)
            对当前关系阶段的分寸要求：\(stage)（\(stageDesc)）。
            输出 JSON 数组共3条：第1条是「原话 → 真实含义」的解析，第2条是补充的潜台词/信号，第3条是可直接使用的应对话术。
            \(jsonRule)
            """
        }
        return """
        你是聊天回复助手。当前模式：\(mode.name)。人设要求：\(mode.desc)。
        当前关系阶段：\(stage)（\(stageDesc)），分寸感要匹配这个阶段。
        根据聊天上下文，为「我」生成3条可直接发送的回复，角度不同、长短有变化，自然口语化，不要加序号以外的任何说明。
        \(jsonRule)
        """
    }

    /// 容错解析模型输出（去掉 ```json 围栏、截取最外层数组）
    static func parseStringArray(_ text: String) -> [String] {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let s = t.firstIndex(of: "["), let e = t.lastIndex(of: "]"), s < e {
            t = String(t[s...e])
        }
        if let arr = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String], !arr.isEmpty {
            return Array(arr.prefix(3))
        }
        // 兜底：按行拆
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count > 4 }
        return Array(lines.prefix(3))
    }
}
