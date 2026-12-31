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
    @State private var pcHost = SharedStore.voicePCHost
    @State private var selectedVoice: VoiceOption =
        VoiceChanger.firstVoice(for: VoiceChangerView.initialMode)
    @State private var resultData: Data?
    @State private var processing = false
    @State private var status = ""
    @State private var showSettings = false
    @State private var showTools = false
    @State private var pcState = ""
    @State private var testing = false
    @State private var selfTestText = ""
    @State private var selfTestRunning = false
    @State private var showTextVoice = false
    @State private var showTextMale = false
    @State private var showTextActor = false
    @State private var showVolcanoVoice = false
    @Environment(\.presentationMode) private var presentation

    private let ds = DesignSystem.shared
    private let accent = DesignSystem.shared.accent
    private let pink = DesignSystem.shared.pink

    private var availableVoices: [VoiceOption] {
        switch mode {
        case .pc:    return VoiceChanger.pcVoices
        case .local: return VoiceChanger.localVoices
        case .ai:    return VoiceChanger.voices
        }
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
                            selectedVoice = VoiceChanger.firstVoice(for: newMode)
                            resultData = nil
                            status = ""
                            session.stopPlayback()
                        }
                    }

                    // 一键 Z4 去重音：本机直达，免 Key 免联网；下方本机列表还有 Z4b/A/S1/R1/F 可切
                    Button {
                        oneTapFemaleToMale()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "waveform.and.mic")
                                .font(.title3)
                                .foregroundColor(accent)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Z4 去重音 · 一键直出")
                                    .font(.subheadline).fontWeight(.semibold)
                                Text("本机免联网，另有 Z4b 更稳 / A 自然 / S1 磁性 / R1 低沉可切；录完点一下直接出")
                                    .font(.caption2).foregroundColor(.secondary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            if processing {
                                ProgressView().progressViewStyle(.circular)
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(processing || session.isRecording)

                    // 三张模式卡片：文字转男声 / 文字转声优男声 / 录音变男声
                    Button {
                        showTextMale = true
                    } label: {
                        modeCard(icon: "text.bubble.fill", tint: accent,
                                 title: "文字转男声",
                                 detail: "打一段字，直接念成稳重男声；不用录音、不用变声，最像真人")
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $showTextMale) { TextVoiceView(initialStyle: .male) }

                    Button {
                        showTextActor = true
                    } label: {
                        modeCard(icon: "theatermasks.fill", tint: pink,
                                 title: "文字转声优男声",
                                 detail: "同样的字，换成年轻、情绪更足的声优男声；可调语速")
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $showTextActor) { TextVoiceView(initialStyle: .actor) }

                    // 火山换声（独立页面）：你自己的录音 → 目标男声，保留语气
                    Button {
                        showVolcanoVoice = true
                    } label: {
                        modeCard(icon: "paperplane.fill", tint: accent,
                                 title: "录音变男声 · 模板复刻",
                                 detail: "按 101 Hz 男声模板免费复刻，录 5–10 秒发助手即可；手机本地跑不出真人男声")
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $showVolcanoVoice) { VolcanoVoiceView() }

                    // AI 档缺 Key 时的落地引导（注册 → 建 Key → 粘贴，三步）
                    if mode == .ai && SharedStore.elevenKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 9) {
                            Text("AI 变声要一个免费 Key，30 秒能搞定")
                                .font(.subheadline).fontWeight(.semibold)
                            Text("1. 打开 elevenlabs.io，用邮箱免费注册\n2. 右上头像 → Profile → API Keys → Create New Key\n3. 复制那串 Key，回来点下面的「粘贴 Key」")
                                .font(.caption).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 10) {
                                Link(destination: URL(string: "https://elevenlabs.io")!) {
                                    Text("去注册")
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(Color(.secondarySystemBackground))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                Button {
                                    pasteKey()
                                } label: {
                                    Text("粘贴 Key")
                                        .fontWeight(.semibold)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(accent)
                                        .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                            Text("免费档每月约 10 分钟、单次 60 秒；Key 只存这台手机，不上传。")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    // 电脑连接状态（只在「连电脑」模式显示）
                    if mode == .pc {
                        HStack(spacing: 10) {
                            Image(systemName: pcState.hasPrefix("✅") ? "wifi" : "wifi.exclamationmark")
                                .foregroundColor(pcState.hasPrefix("✅") ? .green : .orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("电脑：\(pcHost)")
                                    .font(.footnote).fontWeight(.semibold)
                                Text(pcState.isEmpty ? "还没测过" : pcState)
                                    .font(.caption2).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button(testing ? "测试中…" : "测试连接") { testPC() }
                                .font(.footnote)
                                .disabled(testing)
                        }
                        .padding(12)
                        .background(Color(.systemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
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
                        Text(modeTitle)
                            .font(.title3).fontWeight(.bold)
                        Text(modeDesc)
                            .font(.caption).foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 2)

                    // 音色选择
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("选择目标音色").font(.headline)
                            Spacer()
                            Text(mode == .ai ? "导出 MP3" : "导出 WAV")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        ForEach(["女→男", "男→女"], id: \.self) { dir in
                            let list = availableVoices.filter { VoiceChanger.dirKey($0.direction) == dir }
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

                        // 当前选中的是哪一档，写清楚，避免录完才发现选错方向
                        HStack(spacing: 4) {
                            Text("当前：")
                            Text("\(selectedVoice.emoji) \(selectedVoice.name)")
                                .fontWeight(.semibold)
                            Text("（\(VoiceChanger.dirKey(selectedVoice.direction))）")
                        }
                        .font(.caption2)
                        .foregroundColor(.secondary)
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
                            Text(processing ? "变声中…" : modeButtonTitle)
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
                        if mode == .pc {
                            Text("🖥 走的是电脑上那套调好参数的引擎（WSOLA 变调 + 共振峰滤波）")
                            Text("手机录音 → 发到电脑变声 → 回传男声。电脑要开着服务、同一 WiFi。")
                            Text("当前电脑：\(pcHost)，点右上角 ⚙️ 可改地址、测连接")
                        } else if mode == .local {
                            Text("✅ 完全本机处理，不上传、不注册、不花钱")
                            Text("默认「磁性低音」改为 -14 半音 + 中高频补偿，系统引擎不支持保共振峰，少降 3 半音换清晰度、不发闷；想要更低沉且不闷，用电脑端保共振峰转换脚本")
                        } else {
                            Text("💡 免费账户每月约 10 分钟额度，单次最长 60 秒")
                            Text("真人声优级效果，需联网。Key 只存本机，不上传。")
                        }
                    }
                    .font(.caption2).foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 20)

                    // 音质自检：不听声也能确认算法在这台手机上真跑对了
                    if mode == .local {
                        VStack(spacing: 8) {
                            Button {
                                runSelfTest()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "waveform.path.ecg")
                                    Text(selfTestRunning ? "自检中…" : "音质自检（量基频）")
                                }
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Color(.systemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .disabled(selfTestRunning)

                            if !selfTestText.isEmpty {
                                Text(selfTestText)
                                    .font(.caption2).foregroundColor(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                        }
                        .padding(.bottom, 24)
                    }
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
                VoiceKeySettings(apiKey: $apiKey, mode: $mode, pcHost: $pcHost)
            }
            .sheet(isPresented: $showTools) {
                VoiceToolsView()
            }
        }
        .navigationViewStyle(.stack)
    }

    private func modeCard(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(tint)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline).fontWeight(.semibold)
                Text(detail)
                    .font(.caption2).foregroundColor(.secondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var modeTitle: String {
        switch mode {
        case .pc:    return "🖥 连电脑变声"
        case .local: return "🎙️ 本地免费变声"
        case .ai:    return "🎙️ 真人级 AI 变声"
        }
    }

    private var modeDesc: String {
        switch mode {
        case .pc:
            return "录音从手机发到电脑换完传回来。Z4 / Z4b 走电脑端 RVC 神经换声（和「转换录音_清晰男声.bat」同链路，音色最像真人男声，约 35 秒/12 秒音频，慢请等一下）；其余几档走 DSP 变调，几秒就回。不花钱。"
        case .local:
            return "不注册、不要 Key、不联网、完全免费。默认就是「磁性低音」，录一段话点变声直接出低沉磁性男声，音频不上传。"
        case .ai:
            return "最像真人的一档：保留你原本的语气、停顿和情绪，只换音色。免费档每月约 10 分钟，单次 60 秒。"
        }
    }

    private var modeButtonTitle: String {
        switch mode {
        case .pc:    return "🖥 发去电脑变声"
        case .local: return "✨ 本地免费变声"
        case .ai:    return "✨ AI 变声"
        }
    }

    private func pasteKey() {
        let s = (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else {
            status = "❌ 剪贴板里没有文字，先把 Key 复制下来"
            return
        }
        guard s.count > 20 else {
            status = "❌ 这段看着不像 Key（太短），确认复制的是完整那一串"
            return
        }
        apiKey = s
        SharedStore.elevenKey = s
        status = "✅ 已保存 Key，直接录音 → 点变声就行"
    }

    private func runSelfTest() {
        selfTestRunning = true
        selfTestText = ""
        Task {
            let r = await Task.detached(priority: .userInitiated) { VoiceDSP.selfTest() }.value
            await MainActor.run {
                selfTestText = (r.ok ? "✅ " : "⚠️ ") + r.text
                selfTestRunning = false
            }
        }
    }

    private func testPC() {
        SharedStore.voicePCHost = pcHost
        testing = true
        pcState = ""
        let host = pcHost
        Task {
            let (ok, msg) = await VoiceChanger.pingPC(base: host)
            await MainActor.run {
                pcState = (ok ? "✅ " : "❌ ") + msg
                testing = false
            }
        }
    }

    private var levelRatio: CGFloat {
        let l = session.level
        if l <= -60 { return 0 }
        return CGFloat(min(1, max(0, (l + 60) / 50)))
    }

    /// 一键女变男：强制落到本机首选「Z4 去重音」档（localVoices[0]），不依赖当前模式与 Key
    private func oneTapFemaleToMale() {
        mode = .local
        SharedStore.voiceMode = VoiceChangerMode.local.rawValue
        selectedVoice = VoiceChanger.localVoices[0]
        guard session.hasRecording else {
            status = "先点「开始录音」说几句，再点这张卡直接出男声"
            return
        }
        convertVoice()
    }

    private func convertVoice() {
        guard let wav = session.recordedData() else {
            status = "❌ 请先录音"
            return
        }
        if mode == .ai &&
            SharedStore.elevenKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            status = "❌ 先在上面那张卡里注册并「粘贴 Key」，30 秒的事；也可以先切「本机」或「连电脑」"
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
                switch currentMode {
                case .pc:
                    let preset = currentVoice.id.hasPrefix("pc_")
                        ? String(currentVoice.id.dropFirst(3))
                        : "nature"
                    output = try await VoiceChanger.convertPC(
                        base: SharedStore.voicePCHost,
                        preset: preset,
                        wav: wav
                    )
                case .local:
                    output = try await VoiceChanger.convertLocal(voice: currentVoice, wav: wav)
                case .ai:
                    // 先掐静音、限 60 秒、转 44.1k AAC，再上传，省额度也省流量
                    let prepared = try VoiceAudioPrep.prepareForUpload(wav: wav)
                    output = try await VoiceChanger.convert(
                        apiKey: SharedStore.elevenKey,
                        voice: currentVoice,
                        wav: prepared,
                        fileName: "voice.m4a",
                        mime: "audio/mp4"
                    )
                }
                await MainActor.run {
                    resultData = output
                    processing = false
                    switch currentMode {
                    case .pc:
                        status = "已在电脑上完成变声（\(currentVoice.name)），音频已回到手机"
                        pcState = "✅ 已连上电脑"
                    case .local:
                        status = "已用本地免费「\(currentVoice.name)」完成变声，未联网"
                    case .ai:
                        status = "已用 AI「\(currentVoice.name)」完成变声"
                    }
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
        let ext = mode == .ai ? "mp3" : "wav"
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

/// 变声专用设置：电脑地址（连电脑模式）+ ElevenLabs Key（AI 模式）
struct VoiceKeySettings: View {
    @Binding var apiKey: String
    @Binding var mode: VoiceChangerMode
    @Binding var pcHost: String
    @Environment(\.presentationMode) private var presentation
    @State private var testMsg = ""
    @State private var testing = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("电脑变声服务地址（连电脑模式用）")) {
                    TextField("192.168.1.37:8765", text: $pcHost)
                        .keyboardType(.URL)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    Button(testing ? "测试中…" : "测试连接") {
                        testing = true
                        testMsg = ""
                        let h = pcHost
                        Task {
                            let (ok, msg) = await VoiceChanger.pingPC(base: h)
                            await MainActor.run {
                                testMsg = (ok ? "✅ " : "❌ ") + msg
                                testing = false
                            }
                        }
                    }
                    .disabled(testing)
                    if !testMsg.isEmpty {
                        Text(testMsg).font(.caption)
                    }
                    Text("电脑上双击「启动手机变声服务.bat」，窗口里会打印这串地址；手机和电脑连同一个 WiFi 才能用。这个地址只存本机。")
                        .font(.caption).foregroundColor(.secondary)
                }

                Section(header: Text("ElevenLabs API Key（高质量 AI 模式用）")) {
                    SecureField("粘贴 Key", text: $apiKey)
                        .autocapitalization(.none).disableAutocorrection(true)
                    Text("本地免费模式不需要 Key。\nAI 模式获取步骤：\n1. 打开 elevenlabs.io 注册（免费）\n2. Profile → API Keys → Create New Key\n3. 复制粘贴到上面\n\n免费账户每月约 10 分钟变声额度。Key 只存本机。")
                        .font(.caption).foregroundColor(.secondary)
                }
                Section {
                    Button("用电脑变声（音色最好，不花钱）") {
                        mode = .pc
                        SharedStore.voiceMode = VoiceChangerMode.pc.rawValue
                        SharedStore.voicePCHost = pcHost
                        presentation.wrappedValue.dismiss()
                    }
                    Button("切到本地免费模式（电脑没开时用）") {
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
                        SharedStore.voicePCHost = pcHost
                        presentation.wrappedValue.dismiss()
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

