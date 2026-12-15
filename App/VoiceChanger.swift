import Foundation
import AVFoundation

// MARK: - 目标音色（ElevenLabs 官方预置音色，免费账户可用）

struct VoiceOption: Identifiable, Hashable {
    let id: String        // ElevenLabs voice_id
    let name: String
    let emoji: String
    let direction: String // 男→女 / 女→男
}

enum VoiceChangerError: LocalizedError {
    case noKey
    case noRecording
    case http(Int, String)
    case emptyAudio

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "未配置 ElevenLabs API Key。请在 ⚙️ 设置里填写（免费注册即可，每月约 10 分钟额度）"
        case .noRecording:
            return "请先录音"
        case .http(let code, let msg):
            switch code {
            case 401: return "API Key 无效（401），请检查 ElevenLabs Key"
            case 403: return "无权使用该音色（403），免费账户只能用官方预置音色"
            case 429: return "免费额度已用完（429），下月重置或升级套餐"
            case 422: return "音频不符合要求（422），请重录一段更清晰的声音"
            default:  return "变声失败（\(code)）：\(String(msg.prefix(160)))"
            }
        case .emptyAudio:
            return "服务返回的音频为空，请重试"
        }
    }
}

// MARK: - 变声网络引擎

enum VoiceChanger {

    /// 官方预置音色（免费账户即可用）。男变女选女声，女变男选男声。
    static let voices: [VoiceOption] = [
        VoiceOption(id: "EXAVITQu4vr4xnSDxMaL", name: "温柔女声", emoji: "👩", direction: "男→女"),
        VoiceOption(id: "21m00Tcm4TlvDq8ikWAM", name: "自然女声", emoji: "👧", direction: "男→女"),
        VoiceOption(id: "MF3mGyEYCl7XYWbV9V6O", name: "成熟女声", emoji: "💃", direction: "男→女"),
        VoiceOption(id: "7bsVn7FNHHcjVR0M2O1o", name: "低沉男声", emoji: "🧔", direction: "女→男"),
        VoiceOption(id: "TxGEqnHWrfWFTfGW9XjX", name: "磁性男声", emoji: "👨", direction: "女→男"),
        VoiceOption(id: "29vD33N1CtxCmqQRPOHJ", name: "青年男声", emoji: "👦", direction: "女→男")
    ]

    /// 把录音上传到 ElevenLabs Voice Changer，返回变声后的 MP3 数据。
    /// 保留原话、节奏、情绪、停顿，只换音色——不是 TTS 念稿。
    static func convert(apiKey: String, voice: VoiceOption, wav: Data) async throws -> Data {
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
        appendLine("Content-Disposition: form-data; name=\"audio\"; filename=\"voice.wav\"\r\n")
        appendLine("Content-Type: audio/wav\r\n\r\n")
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

    private let maxDuration: TimeInterval = 60   // 免费额度有限，单次限 60 秒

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

        // 设置音频会话：录音 + 播放都可用
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
        try? session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("voice_\(Int(Date().timeIntervalSince1970)).wav")
        recordURL = url

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000,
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
            // startRecording 运行在 @MainActor，Timer 回调也在主 RunLoop，无需再切线程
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
