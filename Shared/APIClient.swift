import Foundation

enum LLMError: LocalizedError {
    case noKey
    case http(String)

    var errorDescription: String? {
        switch self {
        case .noKey: return "未配置 API Key，请在主 App 的「设置」里填写"
        case .http(let s): return "接口错误：\(s.prefix(200))"
        }
    }
}

/// OpenAI 兼容接口客户端（OpenAI / DeepSeek / Kimi / qwen-vl 等均可）
enum APIClient {

    /// 生成 3 条候选回复（解析模式则返回 [真实含义, 潜台词, 应对建议]）
    static func generate(mode: ModeItem, context: String, theirMsg: String, stage: String) async throws -> [String] {
        let key = SharedStore.apiKey
        guard !key.isEmpty else { throw LLMError.noKey }
        let base = SharedStore.apiBase
        let model = SharedStore.apiModel

        let sys = buildPrompt(mode: mode, stage: stage)
        var user = ""
        if !context.isEmpty { user += "聊天上下文：\n\(context)\n\n" }
        user += "输入内容：\(theirMsg.isEmpty ? "（无，请根据上下文主动生成）" : theirMsg)\n当前模式：\(mode.name)"

        var req = URLRequest(url: URL(string: base)!)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let body: [String: Any] = [
            "model": model,
            "temperature": 0.9,
            "messages": [
                ["role": "system", "content": sys],
                ["role": "user", "content": user]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
            throw LLMError.http(String(data: data, encoding: .utf8) ?? "网络错误")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String
        else { throw LLMError.http("返回格式异常") }
        return parseStringArray(text)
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
        if let arr = try? JSONSerialization.jsonObject(with: Data(t.utf8)) as? [String], arr.count == 3 {
            return arr
        }
        // 兜底：按行拆
        let lines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count > 4 }
        return Array(lines.prefix(3))
    }
}
