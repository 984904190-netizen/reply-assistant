import Foundation
import AVFoundation

/// 火山引擎「流式音色转换」（VoiceConversion）：
/// 把你录的一段话换成目标音色说出来，**内容、语速、语气都是你原来的**，只换音色。
/// 文档：wss://openspeech.bytedance.com/api/v1/voice_conv/ws
/// 输入必须 16k / 16bit / 小端 / 单声道 PCM；输出按 encoding=wav、rate=24000 请求。
///
/// 协议要点（二进制帧，大端）：
///   [0] 高 4 位协议版本(1)、低 4 位 header 大小(1 => 4 字节)
///   [1] 高 4 位消息类型、低 4 位 flags
///   [2] 高 4 位序列化方式、低 4 位压缩方式
///   [3] 保留
///   [4..7] payload 长度（UInt32 大端）
///   [8..11] sequence（Audio-only 帧才有，Int32 大端）
///   payload
enum VolcanoVCError: LocalizedError {
    case empty
    case missing(String)
    case badAudio(String)
    case server(String)
    case timeout
    case noAudio

    var errorDescription: String? {
        switch self {
        case .empty:
            return "录音是空的，先录一段"
        case .missing(let f):
            return "还缺 \(f)：去「文字转语音」页的凭据里填一下"
        case .badAudio(let m):
            return "音频预处理失败：\(m)"
        case .server(let m):
            return "火山返回错误：\(m)"
        case .timeout:
            return "等火山返回超时了，网络或额度可能有问题"
        case .noAudio:
            return "火山没返回音频"
        }
    }
}

enum VolcanoVC {
    static let endpoint = "wss://openspeech.bytedance.com/api/v1/voice_conv/ws"
    static let inRate: Double = 16000
    static let outRate: Int = 24000

    // MARK: - 对外入口

    /// 返回 24k 单声道 16bit WAV（已加头，可直接播放/分享）
    static func convert(wav: Data,
                        appid: String,
                        token: String,
                        cluster: String,
                        voiceType: String) async throws -> Data {
        guard !wav.isEmpty else { throw VolcanoVCError.empty }
        guard !appid.isEmpty else { throw VolcanoVCError.missing("AppID") }
        guard !token.isEmpty else { throw VolcanoVCError.missing("Access Token") }
        guard !voiceType.isEmpty else { throw VolcanoVCError.missing("音色 ID") }

        let pcm = try pcm16kMono(fromWav: wav)
        guard pcm.count > 1600 else { throw VolcanoVCError.badAudio("太短了") }
        let audio = try await runSocket(pcm: pcm, appid: appid, token: token,
                                        cluster: cluster, voiceType: voiceType)
        guard !audio.isEmpty else { throw VolcanoVCError.noAudio }
        return wavContainer(pcm: audio, rate: outRate)
    }

    // MARK: - 音频预处理：任意 wav → 16k 单声道 Int16 小端

    static func pcm16kMono(fromWav data: Data) throws -> Data {
        let fm = FileManager.default
        let url = fm.temporaryDirectory.appendingPathComponent("vc_in_\(UUID().uuidString).wav")
        try data.write(to: url)
        defer { try? fm.removeItem(at: url) }

        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) } catch {
            throw VolcanoVCError.badAudio(error.localizedDescription)
        }
        guard let outFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                            sampleRate: inRate,
                                            channels: 1,
                                            interleaved: true) else {
            throw VolcanoVCError.badAudio("建不出 16k 格式")
        }
        guard let converter = AVAudioConverter(from: file.processingFormat, to: outFormat) else {
            throw VolcanoVCError.badAudio("不支持这个采样率")
        }

        let frames = AVAudioFrameCount(file.length)
        guard frames > 0, let inBuf = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                       frameCapacity: frames) else {
            throw VolcanoVCError.badAudio("读不到音频")
        }
        try file.read(into: inBuf)

        // 输出容量按采样率换算再多给一点余量
        let outCap = AVAudioFrameCount(Double(frames) * inRate / file.processingFormat.sampleRate + 4096)
        guard let outBuf = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: outCap) else {
            throw VolcanoVCError.badAudio("输出缓冲建不出来")
        }

        var supplied = false
        var convError: NSError?
        converter.convert(to: outBuf, error: &convError) { _, status in
            if supplied {
                status.pointee = .endOfStream
                return nil
            }
            supplied = true
            status.pointee = .haveData
            return inBuf
        }
        if let e = convError { throw VolcanoVCError.badAudio(e.localizedDescription) }
        guard let ch = outBuf.int16ChannelData?[0] else { throw VolcanoVCError.badAudio("转换结果为空") }
        let n = Int(outBuf.frameLength)
        guard n > 0 else { throw VolcanoVCError.badAudio("转换结果为空") }
        return Data(bytes: ch, count: n * 2)
    }

    // MARK: - WebSocket 会话

    private static func runSocket(pcm: Data, appid: String, token: String,
                                  cluster: String, voiceType: String) async throws -> Data {
        guard let url = URL(string: endpoint) else { throw VolcanoVCError.server("接口地址无效") }
        var req = URLRequest(url: url)
        req.timeoutInterval = 60
        req.setValue("Bearer;\(token)", forHTTPHeaderField: "Authorization")

        let task = URLSession.shared.webSocketTask(with: req)
        task.resume()
        defer { task.cancel(with: .normalClosure, reason: nil) }

        // 1. 首包：full client request（JSON）
        let payload: [String: Any] = [
            "app": ["appid": appid, "token": token, "cluster": cluster],
            "user": ["uid": "replyassistant"],
            "audio": [
                "voice": "other",
                "voice_type": voiceType,
                "encoding": "pcm",
                "rate": outRate,
                "volume_ratio": 1.0,
                "pitch_ratio": 1.0
            ],
            "request": ["reqid": UUID().uuidString, "operation": "submit", "sequence": 0]
        ]
        let json = try JSONSerialization.data(withJSONObject: payload)
        try await task.send(.data(frame(msgType: 0b0001, flags: 0b0000,
                                        json: true, payload: json, sequence: nil)))

        // 2. 等首包 ACK（正常是空 payload 的 audio-only 响应；错包会带错误码）
        var gotAck = false
        var waited = 0.0
        while !gotAck {
            if waited > 20 { throw VolcanoVCError.timeout }
            let msg = try await receive(task, timeout: 20)
            waited += 1
            switch msg {
            case .error(let m): throw VolcanoVCError.server(m)
            case .audio(_, let final):
                gotAck = true
                if final { break }
            case .other: gotAck = true
            }
        }

        // 3. 分包送 PCM（100ms 一包），最后一包 sequence 取负、flags=0b0011
        let chunk = 3200            // 16000Hz * 2 字节 * 0.1s
        var offset = 0
        var seq: Int32 = 1
        while offset < pcm.count {
            let end = min(offset + chunk, pcm.count)
            let part = pcm.subdata(in: offset..<end)
            let isLast = end >= pcm.count
            try await task.send(.data(frame(msgType: 0b0010,
                                           flags: isLast ? 0b0011 : 0b0001,
                                           json: false,
                                           payload: part,
                                           sequence: isLast ? -seq : seq)))
            offset = end
            seq += 1
        }

        // 4. 收结果，直到最后一帧（flags 低位为 2/3 表示 sequence < 0）
        var out = Data()
        var rounds = 0
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline {
            rounds += 1
            let msg = try await receive(task, timeout: 30)
            switch msg {
            case .error(let m):
                throw VolcanoVCError.server(m)
            case .audio(let data, let final):
                out.append(data)
                if final { return out }
            case .other:
                continue
            }
            if rounds > 2000 { break }
        }
        if out.isEmpty { throw VolcanoVCError.timeout }
        return out
    }

    private enum Incoming {
        case audio(Data, Bool)   // (音频, 是否最后一包)
        case error(String)
        case other
    }

    private static func receive(_ task: URLSessionWebSocketTask,
                                timeout: Double) async throws -> Incoming {
        let msg: URLSessionWebSocketTask.Message = try await withThrowingTaskGroup(of: URLSessionWebSocketTask.Message.self) { group in
            group.addTask { try await task.receive() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                throw VolcanoVCError.timeout
            }
            guard let first = try await group.next() else { throw VolcanoVCError.timeout }
            group.cancelAll()
            return first
        }

        let data: Data
        switch msg {
        case .data(let d): data = d
        case .string(let s): data = Data(s.utf8)
        @unknown default: return .other
        }
        return parse(data)
    }

    /// 解析服务端二进制帧
    private static func parse(_ data: Data) -> Incoming {
        guard data.count >= 4 else { return .other }
        let b = [UInt8](data)
        let headerSize = Int(b[0] & 0x0F) * 4
        guard headerSize >= 4, data.count >= headerSize else { return .other }
        let msgType = (b[1] >> 4) & 0x0F
        let flags = b[1] & 0x0F
        var off = headerSize

        // 错误帧：payload = 4B 错误码 + 4B 消息长度 + 消息
        if msgType == 0b1111 {
            guard data.count >= off + 8 else { return .error("未知错误") }
            let code = readUInt32(b, off)
            let len = Int(readUInt32(b, off + 4))
            let start = off + 8
            let text = (start + len <= b.count)
                ? String(decoding: b[start..<(start + len)], as: UTF8.self)
                : "code \(code)"
            return .error("code \(code)：\(text)")
        }

        // 带 sequence 的帧：先跳过 4 字节
        if flags == 0b0001 || flags == 0b0010 || flags == 0b0011 {
            off += 4
        }
        guard data.count >= off + 4 else { return .other }
        let len = Int(readUInt32(b, off))
        off += 4
        guard len >= 0, data.count >= off + len else { return .other }
        let payload = data.subdata(in: off..<(off + len))
        let final = (flags == 0b0010 || flags == 0b0011)
        if msgType == 0b1011 {
            return .audio(payload, final)
        }
        return .other
    }

    private static func readUInt32(_ b: [UInt8], _ i: Int) -> UInt32 {
        (UInt32(b[i]) << 24) | (UInt32(b[i + 1]) << 16) | (UInt32(b[i + 2]) << 8) | UInt32(b[i + 3])
    }

    /// 组帧
    private static func frame(msgType: UInt8, flags: UInt8,
                              json: Bool, payload: Data, sequence: Int32?) -> Data {
        var d = Data()
        d.append(UInt8(0b0001 << 4 | 0b0001))          // 版本 1 / header 4 字节
        d.append(UInt8(msgType << 4 | (flags & 0x0F)))
        d.append(UInt8((json ? 0b0001 : 0b0000) << 4)) // 序列化 / 无压缩
        d.append(0)                                    // reserved
        var size = UInt32(payload.count).bigEndian
        withUnsafeBytes(of: &size) { d.append(contentsOf: $0) }
        if let s = sequence {
            var v = s.bigEndian
            withUnsafeBytes(of: &v) { d.append(contentsOf: $0) }
        }
        d.append(payload)
        return d
    }

    /// 裸 PCM（16bit 单声道）套一个 WAV 头
    static func wavContainer(pcm: Data, rate: Int) -> Data {
        var d = Data()
        let byteRate = UInt32(rate * 2)
        let dataSize = UInt32(pcm.count)
        d.append(contentsOf: Array("RIFF".utf8))
        d.append(le32(36 + dataSize))
        d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8))
        d.append(le32(16))
        d.append(le16(1))            // PCM
        d.append(le16(1))            // 单声道
        d.append(le32(UInt32(rate)))
        d.append(le32(byteRate))
        d.append(le16(2))            // block align
        d.append(le16(16))           // 16 bit
        d.append(contentsOf: Array("data".utf8))
        d.append(le32(dataSize))
        d.append(pcm)
        return d
    }

    private static func le32(_ v: UInt32) -> Data {
        var x = v.littleEndian
        return withUnsafeBytes(of: &x) { Data($0) }
    }

    private static func le16(_ v: UInt16) -> Data {
        var x = v.littleEndian
        return withUnsafeBytes(of: &x) { Data($0) }
    }
}
