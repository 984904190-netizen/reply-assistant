import Foundation
import Combine

/// 联网学习包：外部（我这边联网搜到的真实做法与真人句）打包成 JSON，手机导入后并入学习体。
/// 不重装 App 也能涨；导入同样过三闸：≤30 字、不带 AI 腔、去重。
struct PackDialogue: Codable {
    var say: String
    var reply: String
}

struct PackMode: Codable {
    var id: String
    var name: String
    var group: String?
    var when: String?
    var lines: [String]
    var techs: [String]?
    var dialogues: [PackDialogue]?
}

struct PackBatch: Codable {
    var ver: String
    var date: String?
    var note: String?
    var modes: [PackMode]
}

struct PackFile: Codable {
    var packName: String?
    var version: String
    var date: String?
    var batches: [PackBatch]
}

final class LearnPackStore: ObservableObject {
    static let shared = LearnPackStore()

    /// 固定地址（公开仓库，不带 token）。api 接口最稳，raw 作备用
    static let remoteURLs = [
        "https://api.github.com/repos/984904190-netizen/reply-assistant/contents/LearnPack.json",
        "https://raw.githubusercontent.com/984904190-netizen/reply-assistant/main/LearnPack.json",
    ]
    static var remoteURLString: String { remoteURLs[0] }

    @Published private(set) var pack: PackFile?
    @Published private(set) var isChecking = false
    @Published private(set) var updateState = ""

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("LearnPack.json")
    }

    private init() { load() }

    private func load() {
        guard let d = try? Data(contentsOf: fileURL),
              let p = try? JSONDecoder().decode(PackFile.self, from: d) else { return }
        pack = p
    }

    private func persist() {
        guard let p = pack, let d = try? JSONEncoder().encode(p) else { return }
        try? d.write(to: fileURL, options: .atomic)
    }

    /// 从剪贴板/文件文本导入，返回一句人话结果
    func importText(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "剪贴板里没有内容" }
        guard let data = trimmed.data(using: .utf8) else { return "这段文本读不出来" }
        return importData(data)
    }

    func importData(_ data: Data) -> String {
        guard let incoming = try? JSONDecoder().decode(PackFile.self, from: data) else {
            return "不是学习包格式，检查一下是不是拿错了文件"
        }
        var dropped = 0
        var cleanBatches: [PackBatch] = []
        for b in incoming.batches {
            var modes: [PackMode] = []
            for m in b.modes {
                var seen = Set<String>()
                let ok = m.lines.filter { line in
                    let s = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    let pass = !s.isEmpty && s.count <= 30 && !LearnAgent.looksAI(s)
                    if !pass { dropped += 1 }
                    return pass && seen.insert(s).inserted
                }
                modes.append(PackMode(id: m.id, name: m.name, group: m.group,
                                      when: m.when, lines: ok, techs: m.techs,
                                      dialogues: m.dialogues))
            }
            cleanBatches.append(PackBatch(ver: b.ver, date: b.date, note: b.note, modes: modes))
        }

        // 同一版本覆盖，其他批次保留
        var kept = (pack?.batches ?? []).filter { old in
            !cleanBatches.contains { $0.ver == old.ver }
        }
        kept.append(contentsOf: cleanBatches)
        kept.sort { $0.ver > $1.ver }
        pack = PackFile(packName: incoming.packName ?? pack?.packName ?? "嘴替联网学习包",
                        version: incoming.version,
                        date: incoming.date,
                        batches: kept)
        persist()
        let tail = dropped > 0 ? "，挡掉 \(dropped) 句不合规的" : ""
        return "已装入 \(batchCount) 批 / \(lineCount) 句\(tail)"
    }

    func lines(for modeId: String) -> [String] {
        guard let p = pack else { return [] }
        return p.batches.flatMap { b in
            b.modes.filter { $0.id == modeId }.flatMap { $0.lines }
        }
    }

    func techs(for modeId: String) -> [String] {
        guard let p = pack else { return [] }
        return p.batches.flatMap { b in
            b.modes.filter { $0.id == modeId }.flatMap { $0.techs ?? [] }
        }
    }


    // MARK: - 真人对话样本

    private func grams(_ text: String) -> Set<String> {
        let chars = Array(text)
        guard chars.count > 1 else { return Set(chars.map { String($0) }) }
        var out = Set<String>()
        for i in 0..<(chars.count - 1) {
            out.insert(String(chars[i]) + String(chars[i + 1]))
        }
        return out
    }

    func dialogues(for modeId: String) -> [PackDialogue] {
        guard let p = pack else { return [] }
        return p.batches.flatMap { b in
            b.modes.filter { $0.id == modeId }.flatMap { $0.dialogues ?? [] }
        }
    }

    var dialogueCount: Int {
        guard let p = pack else { return 0 }
        return p.batches.reduce(0) { $0 + $1.modes.reduce(0) { $0 + ($1.dialogues?.count ?? 0) } }
    }

    /// 输入与某段「对方说的」够像，就把那段对话里真人接的那句顶上来
    func dialogueReply(modeId: String, input: String) -> String? {
        let list = dialogues(for: modeId)
        guard !list.isEmpty else { return nil }
        let me = grams(input)
        guard !me.isEmpty else { return nil }
        var best: (String, Double)?
        for d in list {
            let other = grams(d.say)
            guard !other.isEmpty else { continue }
            let inter = Double(me.intersection(other).count)
            let score = inter / Double(min(me.count, other.count))
            if score >= 0.34, score > (best?.1 ?? 0) {
                best = (d.reply, score)
            }
        }
        return best?.0
    }

    var batchCount: Int { pack?.batches.count ?? 0 }

    var lineCount: Int {
        guard let p = pack else { return 0 }
        return p.batches.reduce(0) { $0 + $1.modes.reduce(0) { $0 + $1.lines.count } }
    }

    var version: String { pack?.version ?? "未导入" }

    // MARK: - 自己联网更新

    /// GitHub contents 接口的返回壳
    private struct ContentsPayload: Codable {
        var content: String
        var encoding: String?
    }

    /// 既能读纯 JSON，也能读 contents 接口的 base64 壳
    private func unpack(_ data: Data) -> Data? {
        if (try? JSONDecoder().decode(PackFile.self, from: data)) != nil { return data }
        if let box = try? JSONDecoder().decode(ContentsPayload.self, from: data) {
            let clean = box.content.replacingOccurrences(of: "\n", with: "")
            if let inner = Data(base64Encoded: clean),
               (try? JSONDecoder().decode(PackFile.self, from: inner)) != nil {
                return inner
            }
        }
        return nil
    }

    /// 拉线上包：成功合并返回一句提示，失败返回空（离线照用旧库）
    @MainActor
    @discardableResult
    func checkForUpdate() async -> String {
        if isChecking { return "" }
        isChecking = true
        defer { isChecking = false }

        for urlString in Self.remoteURLs {
            guard let url = URL(string: urlString) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            req.cachePolicy = .reloadIgnoringLocalCacheData
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

            do {
                let (raw, resp) = try await URLSession.shared.data(for: req)
                guard let code = (resp as? HTTPURLResponse)?.statusCode, code == 200 else { continue }
                guard let data = unpack(raw),
                      let incoming = try? JSONDecoder().decode(PackFile.self, from: data) else { continue }

                let incomingLines = incoming.batches.reduce(0) { a, b in
                    a + b.modes.reduce(0) { $0 + $1.lines.count }
                }
                if let cur = pack, cur.version == incoming.version, lineCount == incomingLines {
                    updateState = "已是最新 \(incoming.version) · \(lineCount) 句"
                    return ""
                }
                let msg = importData(data)
                updateState = "\(incoming.version) 已更新 · \(msg)"
                return updateState
            } catch {
                continue
            }
        }
        updateState = pack == nil ? "没连上，先粘贴导入" : "没连上，离线照用现有的"
        return ""
    }

    // MARK: - 全自动联网训练

    private static let autoAtKey = "LearnPackAutoCheckAt"
    private static let autoTimesKey = "LearnPackAutoRounds"

    /// 给用户看的一句话：上次自己联网学是什么时候、一共跑了几轮
    var autoCheckText: String {
        let times = UserDefaults.standard.integer(forKey: Self.autoTimesKey)
        guard let at = UserDefaults.standard.object(forKey: Self.autoAtKey) as? Date else {
            return "还没自动学过，下次打开会自动拉"
        }
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return "上次自动学 \(f.string(from: at)) · 已自动跑 \(times) 轮"
    }

    /// 打开 App、回到前台、隔一段时间都会走这里：够了间隔就真去联网拉一次
    /// 默认 0.5 小时——电脑端每小时刷新一轮学习包，手机半小时拉一次就够跟上
    @MainActor
    func autoCheckIfDue(minGapHours: Double = 0.5) async {
        if isChecking { return }
        let last = UserDefaults.standard.object(forKey: Self.autoAtKey) as? Date
        if let last, Date().timeIntervalSince(last) < minGapHours * 3600 { return }
        await checkForUpdate()
        UserDefaults.standard.set(Date(), forKey: Self.autoAtKey)
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: Self.autoTimesKey) + 1,
                                  forKey: Self.autoTimesKey)
        objectWillChange.send()
    }
}