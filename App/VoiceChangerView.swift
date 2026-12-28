import SwiftUI
import UIKit
import AVFoundation

/// 变声录音棚：双模式
/// - 本地免费：本机 DSP 变调 + EQ，免注册、免 Key、不联网
/// - 高质量 AI：ElevenLabs Voice Changer v2，真人声优级，需 Key
@MainActor
struct VoiceChangerView: View {
    private static let initialMode: VoiceChangerMode =
        VoiceChangerMode(rawValue: SharedStore.voiceMode) ?? .local

    @StateObject private var session = VoiceSession()
    @State private var apiKey = SharedStore.elevenKey
    @State private var mode: VoiceChangerMode = VoiceChangerView.initialMode
    @State private var selectedVoice: VoiceOption =
        VoiceChangerView.initialMode == .local ? VoiceChanger.localVoices[0] : VoiceChanger.voices[0]
    @State private var resultData: Data?
    @State private var processing = false
    @State private var status = ""
    @State private var showSettings = false
    @State private var showTools = false
    @Environment(\.presentationMode) private var presentation

    private let ds = DesignSystem.shared
    private let accent = DesignSystem.shared.accent
    private let pink = DesignSystem.shared.pink

    private var availableVoices: [VoiceOption] {
        mode == .local ? VoiceChanger.localVoices : VoiceChanger.voices
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {

                    // 模式切换
                    VStack(spacing: 8) {
                        Picker("变声模式", selection: $mode) {
                            ForEach(VoiceChangerMode.allCases) { m in
                                Text(m.title).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: mode) { newMode in
                            SharedStore.voiceMode = newMode.rawValue
                            selectedVoice = newMode == .local
                                ? VoiceChanger.localVoices[0]
                                : VoiceChanger.voices[0]
                            resultData = nil
                            status = ""
                            session.stopPlayback()
                        }
                    }

                    // 免注册工具箱入口
                    Button {
                        showTools = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "globe.americas.fill")
                                .font(.system(size: 18))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("更多免注册变声工具")
                                    .font(.subheadline).fontWeight(.semibold)
                                Text("网页版 + 电脑本机，点开即用")
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    // 说明卡
                    VStack(spacing: 6) {
                        Text(mode == .local ? "🎙️ 本地免费变声" : "🎙️ 真人级 AI 变声")
                            .font(.title3).fontWeight(.bold)
                        Text(mode == .local
                             ? "不注册、不要 Key、不联网、完全免费。录一段话换个声音说，本地处理，音频不上传。"
                             : "保留你原本的语气、情绪和节奏，只换音色。不是机器人念稿，需联网和 Key。")
                            .font(.caption).foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 2)

                    // 音色选择
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("选择目标音色").font(.headline)
                            Spacer()
                            Text(mode == .local ? "导出 WAV" : "导出 MP3")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        ForEach(["男 → 女", "女 → 男"], id: \.self) { dir in
                            let list = availableVoices.filter { $0.direction == dir }
                            if !list.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(dir).font(.caption).foregroundColor(.secondary)
                                    HStack(spacing: 8) {
                                        ForEach(list) { v in
                                            Button {
                                                selectedVoice = v
                                                resultData = nil
                                                status = ""
                                            } label: {
                                                VStack(spacing: 3) {
                                                    Text(v.emoji).font(.system(size: 22))
                                                    Text(v.name).font(.caption2)
                                                }
                                                .frame(maxWidth: .infinity, minHeight: 62)
                                                .background(selectedVoice.id == v.id ? accent : Color(.systemBackground))
                                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                                .overlay(RoundedRectangle(cornerRadius: 12)
                                                    .stroke(selectedVoice.id == v.id
                                                            ? Color(red: 0.9, green: 0.72, blue: 0)
                                                            : Color(.systemGray4), lineWidth: 1))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // 录音区
                    VStack(spacing: 12) {
                        Text(session.isRecording ? "● 录音中" : (session.hasRecording ? "录音完成" : "点击开始录音"))
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundColor(session.isRecording ? .red : .primary)

                        Text(session.durationText)
                            .font(.system(size: 34, weight: .light, design: .monospaced))
                            .foregroundColor(session.isRecording ? .red : .primary)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 4).fill(Color(.systemGray5))
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(accent)
                                    .frame(width: max(0, geo.size.width * levelRatio))
                            }
                        }
                        .frame(height: 8)
                        .opacity(session.isRecording ? 1 : 0.35)

                        HStack(spacing: 14) {
                            Button {
                                if session.isRecording {
                                    session.stopRecording()
                                } else {
                                    Task { await session.startRecording() }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: session.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                                        .font(.system(size: 26))
                                    Text(session.isRecording ? "停止" : (session.hasRecording ? "重录" : "开始录音"))
                                        .font(.headline)
                                }
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(session.isRecording ? pink : accent)
                                .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                            }

                            if session.hasRecording && !session.isRecording {
                                Button {
                                    session.play(data: session.recordedData() ?? Data())
                                } label: {
                                    Image(systemName: "play.circle.fill").font(.system(size: 30))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(ds.card)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: ds.shadowColor, radius: 8, x: 0, y: 3)

                    // 变声按钮
                    Button {
                        convertVoice()
                    } label: {
                        HStack(spacing: 8) {
                            if processing {
                                ProgressView().progressViewStyle(.circular)
                            }
                            Text(processing ? "变声中…" : (mode == .local ? "✨ 本地免费变声" : "✨ AI 变声"))
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(session.hasRecording && !processing ? accent : Color(.systemGray4))
                        .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(!session.hasRecording || processing || session.isRecording)

                    // 结果区
                    if let result = resultData {
                        VStack(spacing: 12) {
                            Text("✅ 变声完成").font(.headline)
                            HStack(spacing: 16) {
                                Button {
                                    if session.playing() { session.stopPlayback() }
                                    else { session.play(data: result) }
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: session.playing() ? "stop.fill" : "play.fill")
                                        Text(session.playing() ? "停止" : "试听")
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color(.systemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    shareAudio(result)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "square.and.arrow.up")
                                        Text("导出/分享")
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(accent)
                                    .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                            Text("分享时选「存储到文件」或微信/信息，即可发语音消息")
                                .font(.caption2).foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(16)
                        .background(ds.card)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: ds.shadowColor, radius: 8, x: 0, y: 3)
                    }

                    if !status.isEmpty {
                        Text(status)
                            .font(.footnote)
                            .foregroundColor(status.hasPrefix("❌") ? .red : .secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    if !session.errorMessage.isEmpty {
                        Text("⚠️ \(session.errorMessage)")
                            .font(.footnote).foregroundColor(.orange)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    // 模式说明
                    VStack(spacing: 4) {
                        if mode == .local {
                            Text("✅ 完全本机处理，不上传、不注册、不花钱")
                            Text("本地模式是变调 + 音色补偿，效果自然度和 AI 模式有差距")
                        } else {
                            Text("💡 免费账户每月约 10 分钟额度，单次最长 60 秒")
                            Text("真人声优级效果，需联网。Key 只存本机，不上传。")
                        }
                    }
                    .font(.caption2).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 20)
                }
                .padding(.horizontal, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("变声棚")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("⚙️") { showSettings = true }
                }
            }
            .sheet(isPresented: $showSettings) {
                VoiceKeySettings(apiKey: $apiKey, mode: $mode)
            }
            .sheet(isPresented: $showTools) {
                VoiceToolsView()
            }
        }
        .navigationViewStyle(.stack)
    }

    private var levelRatio: CGFloat {
        let l = session.level
        if l <= -60 { return 0 }
        return CGFloat(min(1, max(0, (l + 60) / 50)))
    }

    private func convertVoice() {
        guard let wav = session.recordedData() else {
            status = "❌ 请先录音"
            return
        }
        if mode == .ai &&
            SharedStore.elevenKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            status = "❌ AI 模式需点右上角 ⚙️ 填写 ElevenLabs Key；或切到「本地免费」模式"
            return
        }

        processing = true
        status = ""
        resultData = nil
        session.stopPlayback()

        let currentMode = mode
        let currentVoice = selectedVoice

        Task {
            do {
                let output: Data
                if currentMode == .local {
                    output = try await VoiceChanger.convertLocal(voice: currentVoice, wav: wav)
                } else {
                    output = try await VoiceChanger.convert(
                        apiKey: SharedStore.elevenKey,
                        voice: currentVoice,
                        wav: wav
                    )
                }
                await MainActor.run {
                    resultData = output
                    processing = false
                    status = currentMode == .local
                        ? "已用本地免费「\(currentVoice.name)」完成变声，未联网"
                        : "已用 AI「\(currentVoice.name)」完成变声"
                }
            } catch {
                await MainActor.run {
                    status = "❌ \(error.localizedDescription)"
                    processing = false
                }
            }
        }
    }

    /// 导出/分享：本地模式为 WAV，AI 模式为 MP3
    private func shareAudio(_ data: Data) {
        let ext = mode == .local ? "wav" : "mp3"
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("变声_\(selectedVoice.name)_\(Int(Date().timeIntervalSince1970)).\(ext)")
        do {
            try data.write(to: url)
        } catch {
            status = "❌ 保存失败：\(error.localizedDescription)"
            return
        }
        guard let vc = topViewController() else { return }
        let activity = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let pop = activity.popoverPresentationController {
            pop.sourceView = vc.view
            pop.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        vc.present(activity, animated: true)
    }

    private func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes
        guard let windowScene = scenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
              let window = windowScene.windows.first(where: { $0.isKeyWindow }),
              var top = window.rootViewController else { return nil }
        while let presented = top.presentedViewController {
            top = presented
        }
        return top
    }
}

/// 变声专用的 Key 设置（仅 AI 模式需要）
struct VoiceKeySettings: View {
    @Binding var apiKey: String
    @Binding var mode: VoiceChangerMode
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("ElevenLabs API Key（高质量 AI 模式用）")) {
                    SecureField("粘贴 Key", text: $apiKey)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Text("本地免费模式不需要 Key。\nAI 模式获取步骤：\n1. 打开 elevenlabs.io 注册（免费）\n2. Profile → API Keys → Create New Key\n3. 复制粘贴到上面\n\n免费账户每月约 10 分钟变声额度。Key 只存本机。")
                        .font(.caption).foregroundColor(.secondary)
                }
                Section {
                    Button("切到本地免费模式（不需要 Key）") {
                        mode = .local
                        SharedStore.voiceMode = VoiceChangerMode.local.rawValue
                        presentation.wrappedValue.dismiss()
                    }
                    Link("去 ElevenLabs 官网注册", destination: URL(string: "https://elevenlabs.io")!)
                }
            }
            .navigationTitle("变声设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("保存") {
                        SharedStore.elevenKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                        presentation.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
