import Foundation
import AVFoundation

// MARK: - 双模式

enum VoiceChangerMode: String, CaseIterable, Identifiable {
    case pc = "pc"
    case local = "local"
    case ai = "ai"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .pc:    return "连电脑"
        case .local: return "本机"
        case .ai:    return "AI"
        }
    }
}

// MARK: - 目标音色

struct VoiceOption: Identifiable, Hashable {
    let id: String        // 本地音色为 local_xxx；AI 音色为 ElevenLabs voice_id
    let name: String
    let emoji: String
    let direction: String // 男→女 / 女→男

    // 本地免费模式的音频参数（pitch 为音分，100 = 1 个半音）
    var pitch: Float = 0
    var low: Float = 0
    var mid: Float = 0
    var presence: Float = 0
    var air: Float = 0
    var lowpass: Float = 9000
    var eqProfile: String = "legacy"  // legacy = 4 段；z4 / z4b = 6 段复刻电脑端 Z4 频谱
    var isLocal: Bool = false
}

enum VoiceChangerError: LocalizedError {
    case noKey
    case noRecording
    case http(Int, String)
    case emptyAudio
    case localProcess(String)
    case pcOffline(String)

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "未配置 ElevenLabs API Key。请切到「本地免费」模式，或点 ⚙️ 填写 Key"
        case .noRecording:
            return "请先录音"
        case .pcOffline(let host):
            return "连不上电脑（\(host)）。三件事检查：①电脑上双击了「启动手机变声服务.bat」；②手机和电脑连的是同一个 WiFi；③电脑防火墙弹窗点了允许。"
        case .http(let code, let msg):
            switch code {
            case 401: return "API Key 无效（401），请检查 ElevenLabs Key"
            case 403: return "无权使用该音色（403），免费账户只能用官方预置音色"
            case 429: return "免费额度已用完（429），可切到本地免费模式或下月重试"
            case 422: return "音频不符合要求（422），请重录一段更清晰的声音"
            default:  return "变声失败（\(code)）：\(String(msg.prefix(160)))"
            }
        case .emptyAudio:
            return "服务返回的音频为空，请重试"
        case .localProcess(let msg):
            return "本地变声失败：\(msg)"
        }
    }
}

// MARK: - 变声引擎

enum VoiceChanger {

    /// 本地免费音色：不联网、不注册、不花钱；变调 + EQ 共振峰补偿。
    /// 效果比 AI 模式略有处理感，但完全免费且隐私不出本机。
    static let localVoices: [VoiceOption] = [
        /// Z4 · 去重音综合终版（用户听感确认首选，一键直出默认档）
        /// 对应电脑端 Z4_去重音_综合终版.wav / *_综合终版_去重音.wav：
        /// 单次 RVC key -18 + 宽带 EQ + 100-260Hz 低频重击轻压，F0 94.1Hz，
        /// 掩蔽比 +7.9dB，低频重击帧占比 4.8%（Z3 6.3%，参考 3.3%）。
        /// iOS 系统引擎不支持 RVC 与包络轻压，这里用 6 段 EQ 复刻 Z4 频谱曲线做参数近似。
        VoiceOption(id: "local_male_Z4_clean",  name: "Z4 去重音", emoji: "⭐", direction: "女→男",
                    pitch: -1500, low: 1.5, mid: 13.0, presence: 2.0, air: 4.0, lowpass: 12000,
                    eqProfile: "z4", isLocal: true),
        /// Z4b · 去重音更稳档（字头更平，备选；电脑端 200Hz 多削 1dB、低频再收一档）
        VoiceOption(id: "local_male_Z4b_steady", name: "Z4b 更稳", emoji: "🎩", direction: "女→男",
                    pitch: -1500, low: 1.0, mid: 13.0, presence: 2.0, air: 4.0, lowpass: 12000,
                    eqProfile: "z4b", isLocal: true),
        /// A · 自然清亮男声（旧版首选，保留不删）
        /// 对应电脑端 A_自然清亮男声_首选.wav：F0 121.5Hz / 重心 479Hz / HNR +3.7dB。
        /// iOS 系统引擎不支持保共振峰与 RVC，这里是按声学特征做的参数近似，少降半音换自然不压。
        VoiceOption(id: "local_male_A_natural",   name: "A 自然清亮", emoji: "⭐", direction: "女→男",
                    pitch: -1100, low: 1.5, mid: 3.5, presence: 2.5, air: 1.5, lowpass: 14000, isLocal: true),
        /// S1 · 磁性清晰男声（均衡版）
        /// 对应 S1_磁性清晰男声_均衡版.wav：F0 96.7Hz / 重心 477Hz / HNR +0.1dB。
        VoiceOption(id: "local_male_S1_magnetic", name: "S1 磁性清晰", emoji: "🎩", direction: "女→男",
                    pitch: -1400, low: 2.0, mid: 3.5, presence: 2.0, air: 1.0, lowpass: 12000, isLocal: true),
        /// R1 · 低沉磁性男声（更沉版）
        /// 对应 R1_低沉磁性男声_更沉版.wav：F0 93.9Hz / 重心 418Hz / HNR -2.2dB。
        VoiceOption(id: "local_male_R1_deep",     name: "R1 低沉磁性", emoji: "🎧", direction: "女→男",
                    pitch: -1500, low: 2.5, mid: 3.0, presence: 1.5, air: 0.5, lowpass: 10000, isLocal: true),
        /// F · 明亮不闷男声（旧版对照，保留不删）
        /// 对应 F_明亮不闷男声_旧版对照.wav：F0 108.7Hz / 重心 1043Hz，高频偏亮，留作对照。
        VoiceOption(id: "local_male_F_bright",    name: "F 明亮不闷", emoji: "👨", direction: "女→男",
                    pitch: -1250, low: 0.0, mid: 4.0, presence: 4.0, air: 3.0, lowpass: 16000, isLocal: true),
        /// 磁性低音（视频同款声线）：按用户真实录音 F0≈220Hz / 重心≈2840Hz 定标，
        /// 降到参考视频王一博原声段 F0≈83Hz / 重心≈1223Hz：
        /// 改用 -14 半音 + 中高频补偿（iOS 系统引擎不支持保共振峰，-17 会发闷），F0≈98Hz；
        /// 要更低且清晰用电脑端 Rubber Band -F 保共振峰脚本。
        /// 走系统 AVAudioUnitTimePitch 原生引擎，不用手写 WSOLA，避免大降调金属噪音。
        VoiceOption(id: "local_male_magnetic", name: "磁性低音", emoji: "🎩", direction: "女→男",
                    pitch: -1400, low: 2.0, mid: 2.5, presence: 2.0, air: 1.0, lowpass: 12000, isLocal: true),
        /// 一键女变男：对齐 101 Hz 男声模板（用户原声 184 Hz → -10 半音 ≈ 103 Hz），
        /// 本机DSP免联网免Key，录完直接点就能出男声。
        VoiceOption(id: "local_male_direct",   name: "女变男声", emoji: "🧔", direction: "女→男",
                    pitch: -1000, low: 6.0, mid: 2.0, presence: -2.5, air: -2.5, lowpass: 8000, isLocal: true),
        VoiceOption(id: "local_female_warm",   name: "温柔女声", emoji: "👩", direction: "男→女",
                    pitch: 520,  low: -7, mid: -2, presence: 5, air: 8,  isLocal: true),
        VoiceOption(id: "local_female_bright", name: "甜美女声", emoji: "👧", direction: "男→女",
                    pitch: 680,  low: -8, mid: -3, presence: 7, air: 9,  isLocal: true),
        VoiceOption(id: "local_male_deep",     name: "低沉男声", emoji: "🧔", direction: "女→男",
                    pitch: -700, low: 5,  mid: 2,  presence: -1.5, air: -2, isLocal: true),
        VoiceOption(id: "local_male_warm",     name: "磁性男声", emoji: "👨", direction: "女→男",
                    pitch: -520, low: 3.5, mid: 1, presence: -1,   air: -1.5, isLocal: true),
        VoiceOption(id: "local_male_young",    name: "青年男声", emoji: "👦", direction: "女→男",
                    pitch: -380, low: 2,  mid: 1,  presence: 0,    air: -1, isLocal: true)
    ]

    /// 连电脑模式：把录音发到同 WiFi 电脑上那个已经调好参数的变声引擎，
    /// 走的是和电脑版一模一样的 WSOLA+共振峰滤波链路，音色比本机「变调」自然一档。
    /// id 里的后缀就是电脑端预设名（nature/deep/clear）。
    static let pcVoices: [VoiceOption] = [
        /// 电脑端 Z4 去重音链路（变声服务.py preset=z4/z4b）：单次 RVC male_us key -18
        /// + EQ_FINAL + 低频重击轻压 + 响度对齐，与「转换录音_清晰男声.bat」默认输出同一链路。
        /// 慢（约 35 秒/12 秒音频，另加约 10 秒模型加载），但音色是 RVC 真人男声底子。
        VoiceOption(id: "pc_z4",  name: "Z4 去重音·电脑RVC", emoji: "⭐", direction: "女→男"),
        VoiceOption(id: "pc_z4b", name: "Z4b 更稳·电脑RVC", emoji: "🎩", direction: "女→男"),
        VoiceOption(id: "pc_magnetic", name: "磁性低音·视频同款", emoji: "🎧", direction: "女→男"),
        VoiceOption(id: "pc_direct", name: "女变男声·直达", emoji: "🧔", direction: "女→男"),
        VoiceOption(id: "pc_nature", name: "男声·自然", emoji: "🎧", direction: "女→男"),
        VoiceOption(id: "pc_deep",   name: "男声·低沉", emoji: "🧔", direction: "女→男"),
        VoiceOption(id: "pc_clear",  name: "男声·清亮", emoji: "👨", direction: "女→男")
    ]

    /// 每个模式默认选中的第一个音色（放在这个 enum 里，避免主线程隔离的类型在属性初始化时引用静态方法）
    /// 进入某个模式时默认选中的音色：一律先给「女→男」那一档。
    /// 这个 App 的主用途就是把女生的话变成男声，默认落在女声上是反的。
    static func firstVoice(for mode: VoiceChangerMode) -> VoiceOption {
        let list: [VoiceOption]
        switch mode {
        case .pc:    list = pcVoices
        case .local: list = localVoices
        case .ai:    list = voices
        }
        return list.first { dirKey($0.direction) == "女→男" } ?? list[0]
    }

    /// 方向标签在几个数组里写法不统一（有的带空格），比较前统一去掉空格，
    /// 否则界面上按「女 → 男」分组筛不到任何音色，列表会是空的。
    static func dirKey(_ s: String) -> String {
        s.replacingOccurrences(of: " ", with: "")
    }

    // MARK: 连电脑变声（局域网）
    /// 电脑那边 `变声服务.py` 提供 POST /convert?preset=xxx，返回 48k 单声道 wav。
    static func convertPC(base: String, preset: String, wav: Data) async throws -> Data {
        guard !wav.isEmpty else { throw VoiceChangerError.noRecording }
        let host = normalizeHost(base)
        guard let url = URL(string: "http://\(host)/convert?preset=\(preset)") else {
            throw VoiceChangerError.http(0, "电脑地址格式不对，例：192.168.1.37:8765")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        // Z4/Z4b 走电脑端 RVC 神经换声，长录音可能要几分钟，放宽到 10 分钟
        req.timeoutInterval = 600
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = wav

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else {
                let msg = String(data: data, encoding: .utf8) ?? "未知错误"
                throw VoiceChangerError.http(code, msg)
            }
            guard !data.isEmpty else { throw VoiceChangerError.emptyAudio }
            return data
        } catch let e as VoiceChangerError {
            throw e
        } catch {
            throw VoiceChangerError.pcOffline(host)
        }
    }

    /// 健康检查：手机点「测试连接」时用，返回是否连通 + 电脑局域网地址
    static func pingPC(base: String) async -> (Bool, String) {
        let host = normalizeHost(base)
        guard let url = URL(string: "http://\(host)/health") else { return (false, "地址格式不对") }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { return (false, "电脑返回 \(code)") }
            if let any = try? JSONSerialization.jsonObject(with: data),
               let obj = any as? [String: Any],
               let ip = obj["host"] as? String {
                return (true, "已连上电脑 \(ip)")
            }
            return (true, "已连上电脑")
        } catch {
            return (false, "连不上 \(host)")
        }
    }

    /// 允许用户填 "192.168.1.37"、":8765"、带 http:// 前缀等写法
    static func normalizeHost(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for p in ["http://", "https://"] where s.lowercased().hasPrefix(p) {
            s = String(s.dropFirst(p.count))
        }
        if s.hasSuffix("/") { s = String(s.dropLast()) }
        if s.isEmpty { s = SharedStore.voicePCHost }
        if !s.contains(":") { s += ":8765" }
        return s
    }


    /// ElevenLabs 官方预置音色（AI 模式，免费账户可用）
    // MARK: 火山音色转换（把真人录音换成目标男声，保留语气）
    static let volcanoVoices: [VoiceOption] = [
        VoiceOption(id: "VC_BV006_streaming", name: "磁性男声", emoji: "🧔", direction: "女→男"),
        VoiceOption(id: "VC_BV102_streaming", name: "儒雅青年", emoji: "👨", direction: "女→男"),
        VoiceOption(id: "VC_BV123_streaming", name: "阳光青年", emoji: "👦", direction: "女→男"),
        VoiceOption(id: "VC_BV004_streaming", name: "开朗青年", emoji: "🙂", direction: "女→男"),
        VoiceOption(id: "VC_BV411_streaming", name: "解说小帅", emoji: "🎬", direction: "女→男"),
        VoiceOption(id: "VC_BV222_streaming", name: "北京小伙儿", emoji: "🧢", direction: "女→男")
    ]

    static let voices: [VoiceOption] = [
        VoiceOption(id: "EXAVITQu4vr4xnSDxMaL", name: "温柔女声", emoji: "👩", direction: "男→女"),
        VoiceOption(id: "21m00Tcm4TlvDq8ikWAM", name: "自然女声", emoji: "👧", direction: "男→女"),
        VoiceOption(id: "MF3mGyEYCl7XYWbV9V6O", name: "成熟女声", emoji: "💃", direction: "男→女"),
        VoiceOption(id: "7bsVn7FNHHcjVR0M2O1o", name: "低沉男声", emoji: "🧔", direction: "女→男"),
        VoiceOption(id: "TxGEqnHWrfWFTfGW9XjX", name: "磁性男声", emoji: "👨", direction: "女→男"),
        VoiceOption(id: "29vD33N1CtxCmqQRPOHJ", name: "青年男声", emoji: "👦", direction: "女→男")
    ]

    // MARK: 本地免费变声
    /// 全部走系统 AVAudioUnitTimePitch + AVAudioUnitEQ 原生引擎。
    /// 手写 WSOLA 在 -10 半音以下会出现严重相位叠加伪影（相邻帧相关转负、频谱平坦度翻 20 倍），
    /// 听感就是金属电音噪音；系统原生引擎在大降调下相位连续，干净得多。
    static func convertLocal(voice: VoiceOption, wav: Data) async throws -> Data {
        guard !wav.isEmpty else { throw VoiceChangerError.noRecording }
        return try await convertLocalLegacy(voice: voice, wav: wav)
    }

    /// 系统变调单元（本地免费模式统一入口）
    static func convertLocalLegacy(voice: VoiceOption, wav: Data) async throws -> Data {
        guard !wav.isEmpty else { throw VoiceChangerError.noRecording }

        let task = Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let inURL = fm.temporaryDirectory.appendingPathComponent("vc_in_\(UUID().uuidString).wav")
            let outURL = fm.temporaryDirectory.appendingPathComponent("vc_out_\(UUID().uuidString).wav")
            defer {
                try? fm.removeItem(at: inURL)
                try? fm.removeItem(at: outURL)
            }
            try wav.write(to: inURL)

            let inputFile = try AVAudioFile(forReading: inURL)
            let format = inputFile.processingFormat
            let outputFile = try AVAudioFile(forWriting: outURL, settings: inputFile.fileFormat.settings)

            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            let pitchNode = AVAudioUnitTimePitch()
            // voice.pitch 本身就是音分（100 = 1 个半音），不要再乘 100
            pitchNode.pitch = voice.pitch
            pitchNode.rate = 1.0
            pitchNode.overlap = 8

            let isZ4 = voice.eqProfile.hasPrefix("z4")
            let eq = AVAudioUnitEQ(numberOfBands: isZ4 ? 6 : 4)
            func band(_ index: Int,
                      type: AVAudioUnitEQFilterType,
                      freq: Float,
                      bw: Float,
                      gain: Float) {
                let b = eq.bands[index]
                b.filterType = type
                b.frequency = freq
                b.bandwidth = bw
                b.gain = gain
                b.bypass = false
            }
            if isZ4 {
                // 6 段复刻电脑端 Z4 / Z4b 的 EQ_FINAL：150Hz +1.5 / 200Hz -5.0(-6.0) /
                // 700Hz +13 / 1300Hz +11 / 3300Hz +2 / 6000Hz +4，削桶音、补胸腔吐字、保泛音不过亮
                let bucket: Float = voice.eqProfile == "z4b" ? -6.0 : -5.0
                band(0, type: .lowShelf,   freq: 150,  bw: 1.5, gain: voice.low)
                band(1, type: .parametric, freq: 200,  bw: 1.1, gain: bucket)
                band(2, type: .parametric, freq: 700,  bw: 2.0, gain: voice.mid)
                band(3, type: .parametric, freq: 1300, bw: 2.2, gain: 11.0)
                band(4, type: .parametric, freq: 3300, bw: 2.2, gain: voice.presence)
                band(5, type: .highShelf,  freq: 6000, bw: 0.5, gain: voice.air)
            } else {
                band(0, type: .lowShelf, freq: 180,  bw: 0.5, gain: voice.low)
                if voice.pitch < 0 {
                    // 女→男：对齐 Rubber Band 定标出的磁性低音 EQ（150Hz 厚 / 1.5k / 2.8k 提清晰度）
                    band(1, type: .parametric, freq: 1500, bw: 1.0, gain: voice.mid)
                    band(2, type: .parametric, freq: 2800, bw: 1.2, gain: voice.presence)
                } else {
                    band(1, type: .parametric, freq: 700,  bw: 1.0, gain: voice.mid)
                    band(2, type: .parametric, freq: 2200, bw: 1.2, gain: voice.presence)
                }
                band(3, type: .highShelf, freq: 5200, bw: 0.5, gain: voice.air)
            }

            engine.attach(player)
            engine.attach(pitchNode)
            engine.attach(eq)
            engine.connect(player, to: pitchNode, format: format)
            engine.connect(pitchNode, to: eq, format: format)
            engine.connect(eq, to: engine.mainMixerNode, format: format)
            engine.prepare()

            let lock = NSLock()
            var writeError: Error?
            let done = DispatchSemaphore(value: 0)

            eq.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
                do {
                    try outputFile.write(from: buffer)
                } catch {
                    lock.lock()
                    writeError = error
                    lock.unlock()
                }
            }

            do {
                try engine.start()
                player.scheduleFile(inputFile, at: nil) {
                    done.signal()
                }
                player.play()

                let result = done.wait(timeout: .now() + 120)
                if result == .timedOut {
                    throw VoiceChangerError.localProcess("处理超时，请重录一段短一点的声音")
                }
                // 等最后一个 buffer 写完
                Thread.sleep(forTimeInterval: 0.15)
            } catch {
                engine.stop()
                eq.removeTap(onBus: 0)
                lock.lock()
                let e = writeError
                lock.unlock()
                throw VoiceChangerError.localProcess((e ?? error).localizedDescription)
            }

            engine.stop()
            eq.removeTap(onBus: 0)

            lock.lock()
            let e = writeError
            lock.unlock()
            if let e = e {
                throw VoiceChangerError.localProcess(e.localizedDescription)
            }

            return try Data(contentsOf: outURL)
        }
        return try await task.value
    }

    // MARK: ElevenLabs AI 变声
    /// 把录音上传到 ElevenLabs Voice Changer，返回变声后的 MP3 数据。
    /// 保留原话、节奏、情绪、停顿，只换音色——不是 TTS 念稿。
    static func convert(apiKey: String, voice: VoiceOption, wav: Data,
                        fileName: String = "voice.wav",
                        mime: String = "audio/wav") async throws -> Data {
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw VoiceChangerError.noKey
        }
        guard !wav.isEmpty else { throw VoiceChangerError.noRecording }

        let urlString = "https://api.elevenlabs.io/v1/voice-changer/\(voice.id)?output_format=mp3_44100_128"
        guard let url = URL(string: urlString) else {
            throw VoiceChangerError.http(0, "接口地址无效")
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "xi-api-key")

        let boundary = "----VoiceChangerBoundary\(UUID().uuidString)"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func appendLine(_ s: String) { body.append(Data(s.utf8)) }
        appendLine("--\(boundary)\r\n")
        appendLine("Content-Disposition: form-data; name=\"audio\"; filename=\"\(fileName)\"\r\n")
        appendLine("Content-Type: \(mime)\r\n\r\n")
        body.append(wav)
        appendLine("\r\n")
        appendLine("--\(boundary)\r\n")
        appendLine("Content-Disposition: form-data; name=\"model_id\"\r\n\r\n")
        appendLine("eleven_voice_changer_v2\r\n")
        appendLine("--\(boundary)--\r\n")
        req.httpBody = body

        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            let msg = String(data: data, encoding: .utf8) ?? "未知错误"
            throw VoiceChangerError.http(code, msg)
        }
        guard !data.isEmpty else { throw VoiceChangerError.emptyAudio }
        return data
    }
}

// MARK: - 上传前处理（省 AI 额度）

/// 云端的免费额度按“上传音频时长”扣，所以这三件事是实打实省额度：
/// 掐掉首尾静音、超过 60 秒截断、转 44.1k 单声道 AAC（体积小、上传快）。
enum VoiceAudioPrep {
    static let maxSeconds: Double = 60

    static func prepareForUpload(wav: Data) throws -> Data {
        let fm = FileManager.default
        let inURL = fm.temporaryDirectory.appendingPathComponent("prep_in_\(UUID().uuidString).wav")
        let outURL = fm.temporaryDirectory.appendingPathComponent("prep_out_\(UUID().uuidString).m4a")
        defer {
            try? fm.removeItem(at: inURL)
            try? fm.removeItem(at: outURL)
        }
        try wav.write(to: inURL)

        let file = try AVAudioFile(forReading: inURL)
        let fmt = file.processingFormat
        guard let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(file.length)) else {
            throw VoiceChangerError.localProcess("读取录音失败")
        }
        try file.read(into: buf)
        let n = Int(buf.frameLength)
        guard n > 0 else { throw VoiceChangerError.noRecording }

        var x = [Float](repeating: 0, count: n)
        let ch = max(1, Int(fmt.channelCount))
        for c in 0..<ch {
            let p = buf.floatChannelData![c]
            for i in 0..<n { x[i] += p[i] }
        }
        if ch > 1 {
            let k = 1 / Float(ch)
            for i in 0..<n { x[i] *= k }
        }

        let sr = fmt.sampleRate
        // 掐首尾静音
        let thr: Float = 0.006
        var s = 0, e = n - 1
        while s < n && abs(x[s]) < thr { s += 1 }
        while e > s && abs(x[e]) < thr { e -= 1 }
        if e > s {
            let pad = Int(0.12 * sr)
            s = max(0, s - pad)
            e = min(n - 1, e + pad)
            x = Array(x[s...e])
        }
        // 限 60 秒
        let cap = Int(maxSeconds * sr)
        if x.count > cap { x = Array(x[0..<cap]) }
        guard !x.isEmpty else { throw VoiceChangerError.noRecording }

        let srcFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sr,
                                   channels: 1, interleaved: false)!
        guard let srcBuf = AVAudioPCMBuffer(pcmFormat: srcFmt, frameCapacity: AVAudioFrameCount(x.count)) else {
            throw VoiceChangerError.localProcess("缓冲区创建失败")
        }
        srcBuf.frameLength = AVAudioFrameCount(x.count)
        for i in 0..<x.count { srcBuf.floatChannelData![0][i] = x[i] }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64000
        ]
        let outFile = try AVAudioFile(forWriting: outURL, settings: settings,
                                      commonFormat: .pcmFormatFloat32, interleaved: false)

        if abs(sr - 44100) < 1 {
            try outFile.write(from: srcBuf)
        } else {
            let dstFmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44100,
                                       channels: 1, interleaved: false)!
            guard let conv = AVAudioConverter(from: srcFmt, to: dstFmt) else {
                throw VoiceChangerError.localProcess("无法转换采样率")
            }
            let capOut = AVAudioFrameCount(Double(x.count) * 44100 / sr + 8192)
            guard let dstBuf = AVAudioPCMBuffer(pcmFormat: dstFmt, frameCapacity: capOut) else {
                throw VoiceChangerError.localProcess("缓冲区创建失败")
            }
            var fed = false
            var err: NSError?
            conv.convert(to: dstBuf, error: &err) { _, status in
                if fed { status.pointee = .endOfStream; return nil }
                fed = true
                status.pointee = .haveData
                return srcBuf
            }
            if let err = err { throw VoiceChangerError.localProcess(err.localizedDescription) }
            try outFile.write(from: dstBuf)
        }
        return try Data(contentsOf: outURL)
    }
}

// MARK: - 录音 / 播放管理

@MainActor
final class VoiceSession: ObservableObject {
    @Published var isRecording = false
    @Published var duration: TimeInterval = 0
    @Published var level: Float = -60
    @Published var errorMessage = ""

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var recordURL: URL?

    private let maxDuration: TimeInterval = 60

    var hasRecording: Bool { recordURL != nil }
    var durationText: String {
        String(format: "%02d:%02d", Int(duration) / 60, Int(duration) % 60)
    }

    func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    func startRecording() async {
        errorMessage = ""
        guard await requestPermission() else {
            errorMessage = "麦克风权限被拒绝。请到 设置 → 隐私与安全性 → 麦克风 里打开本 App"
            return
        }

        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice_\(Int(Date().timeIntervalSince1970)).wav")
        recordURL = url

        // 48 kHz：16k 会把 8 kHz 以上的气声、齿音全砍掉，变完就发闷、有塑料味
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        do {
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.isMeteringEnabled = true
            r.record()
            recorder = r
            isRecording = true
            duration = 0
            timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                guard let self = self, let rec = self.recorder else { return }
                self.duration = rec.currentTime
                rec.updateMeters()
                self.level = rec.averagePower(forChannel: 0)
                if rec.currentTime >= self.maxDuration { self.stopRecording() }
            }
        } catch {
            errorMessage = "录音启动失败：\(error.localizedDescription)"
        }
    }

    func stopRecording() {
        recorder?.stop()
        recorder = nil
        timer?.invalidate()
        timer = nil
        isRecording = false
    }

    func recordedData() -> Data? {
        guard let url = recordURL else { return nil }
        return try? Data(contentsOf: url)
    }

    func discardRecording() {
        if let url = recordURL { try? FileManager.default.removeItem(at: url) }
        recordURL = nil
        duration = 0
    }

    func play(data: Data) {
        do {
            player = try AVAudioPlayer(data: data)
            player?.prepareToPlay()
            player?.play()
        } catch {
            errorMessage = "播放失败：\(error.localizedDescription)"
        }
    }

    func playing() -> Bool { player?.isPlaying ?? false }

    func stopPlayback() { player?.stop() }
}

// MARK: - 火山引擎 文字转语音（真男声 / 声优男声）

/// 火山引擎「语音合成」HTTP 接口：POST https://openspeech.bytedance.com/api/v1/tts
/// 凭据：AppID + AccessToken，来自控制台「语音技术 → 应用列表」；
/// Cluster 语音合成一般填 volcano_tts。
/// 返回的是 base64 编码的整段音频，这里解码后直接给 AVAudioPlayer / 分享用。
enum VolcanoTTSError: LocalizedError {
    case emptyText
    case missingCreds(String)
    case badStatus(Int, String)
    case service(String)
    case noAudio(String)

    var errorDescription: String? {
        switch self {
        case .emptyText:
            return "先输入要读的文字"
        case .missingCreds(let f):
            return "还缺 \(f)，去火山控制台复制一下"
        case .badStatus(let code, let body):
            return "请求失败（HTTP \(code)）：\(body)"
        case .service(let msg):
            return msg
        case .noAudio(let msg):
            return "没拿到音频：\(msg)"
        }
    }
}

enum VolcanoTTS {
    static let endpoint = "https://openspeech.bytedance.com/api/v1/tts"

    struct Creds {
        var appid: String
        var token: String
        var cluster: String
        var voiceType: String
        var speed: Double
        var pitch: Double
        var volume: Double

        init(appid: String, token: String, cluster: String,
             voiceType: String, speed: Double = 1.0,
             pitch: Double = 1.0, volume: Double = 1.0) {
            self.appid = appid
            self.token = token
            self.cluster = cluster
            self.voiceType = voiceType
            self.speed = speed
            self.pitch = pitch
            self.volume = volume
        }
    }

    /// 常用男声音色（示例值，随时可改成控制台里看到的 ID）
    static let malePresets: [(id: String, name: String)] = [
        ("zh_male_beijingxiaoye_moon_bigtts", "北京小爷·偏低沉"),
        ("zh_male_jieshuonansheng_mars_bigtts", "解说男声·稳"),
        ("zh_male_M392_conversation_wvae_bigtts", "对话男声·自然"),
        ("zh_male_yangguangqingnian_moon_bigtts", "阳光青年·亮")
    ]

    /// 声优取向的男声（情绪更足、更年轻）
    static let actorPresets: [(id: String, name: String)] = [
        ("zh_male_yangguangqingnian_moon_bigtts", "阳光青年"),
        ("zh_male_beijingxiaoye_moon_bigtts", "北京小爷"),
        ("zh_male_jieshuonansheng_mars_bigtts", "解说男声"),
        ("zh_male_M392_conversation_wvae_bigtts", "对话男声")
    ]

    static func synthesize(text: String, creds: Creds) async throws -> Data {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { throw VolcanoTTSError.emptyText }
        guard !creds.appid.isEmpty else { throw VolcanoTTSError.missingCreds("AppID") }
        guard !creds.token.isEmpty else { throw VolcanoTTSError.missingCreds("Access Token") }
        guard !creds.voiceType.isEmpty else { throw VolcanoTTSError.missingCreds("音色 ID") }

        let payload: [String: Any] = [
            "app": [
                "appid": creds.appid,
                "token": creds.token,
                "cluster": creds.cluster.isEmpty ? "volcano_tts" : creds.cluster
            ],
            "user": ["uid": "replyassistant"],
            "audio": [
                "voice_type": creds.voiceType,
                "encoding": "wav",
                "speed_ratio": creds.speed,
                "volume_ratio": creds.volume,
                "pitch_ratio": creds.pitch,
                "rate": 24000
            ],
            "request": [
                "reqid": UUID().uuidString,
                "text": body,
                "text_type": "plain",
                "operation": "query"
            ]
        ]

        guard let url = URL(string: endpoint) else { throw VolcanoTTSError.service("接口地址无效") }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 45
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // 火山官方要求的就是这个写法：Bearer;<token>
        req.setValue("Bearer;\(creds.token)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw VolcanoTTSError.badStatus(status, String(data: data.prefix(200), encoding: .utf8) ?? "")
        }
        let code = (obj["code"] as? Int) ?? (obj["code"] as? NSNumber)?.intValue ?? -1
        let message = (obj["message"] as? String) ?? "未知错误"
        guard code == 3000 else {
            throw VolcanoTTSError.service("火山返回 code=\(code)：\(message)")
        }
        guard let b64 = obj["data"] as? String, let audio = Data(base64Encoded: b64) else {
            throw VolcanoTTSError.noAudio(message)
        }
        return audio
    }
}
