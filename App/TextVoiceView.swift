import SwiftUI
import UIKit
import AVFoundation

/// 文字转语音：打字 → 男声念出来。
/// 两档：普通男声（稳重）／声优男声（年轻、情绪足）。
/// 引擎是火山引擎语音合成，需要 AppID + AccessToken；Key 只存本机。
@MainActor
struct TextVoiceView: View {

    enum Style: String, CaseIterable, Identifiable {
        case male = "男声"
        case actor = "声优男声"
        var id: String { rawValue }
    }

    @Environment(\.presentationMode) private var presentation
    @State private var text = ""
    @State private var style: Style = .male

    init(initialStyle: Style = .male) {
        _style = State(initialValue: initialStyle)
    }
    @State private var speed: Double = 1.0
    @State private var appid = SharedStore.volcanoAppID
    @State private var token = SharedStore.volcanoToken
    @State private var cluster = SharedStore.volcanoCluster
    @State private var maleVoice = SharedStore.ttsMaleVoice
    @State private var actorVoice = SharedStore.ttsActorVoice

    @State private var busy = false
    @State private var status = ""
    @State private var result: Data?
    @State private var player: AVAudioPlayer?
    @State private var showCreds = false
    @State private var showShare = false

    private let accent = DesignSystem.shared.accent

    private var voiceID: String {
        style == .male ? maleVoice : actorVoice
    }
    private var presets: [(id: String, name: String)] {
        style == .male ? VolcanoTTS.malePresets : VolcanoTTS.actorPresets
    }
    private var ready: Bool {
        !appid.isEmpty && !token.isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {

                    // 文字输入
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("要说的话").font(.subheadline).fontWeight(.semibold)
                            Spacer()
                            Text("\(text.count)/300")
                                .font(.caption2).foregroundColor(.secondary)
                        }
                        TextEditor(text: $text)
                            .frame(minHeight: 120)
                            .padding(8)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .onChange(of: text) { v in
                                if v.count > 300 { text = String(v.prefix(300)) }
                            }
                        Text("一段话、一条回复、一整段话术都行，300 字以内一次读完。")
                            .font(.caption2).foregroundColor(.secondary)
                    }

                    // 风格
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("风格", selection: $style) {
                            ForEach(Style.allCases) { s in Text(s.rawValue).tag(s) }
                        }
                        .pickerStyle(.segmented)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.id) { p in
                                    Button {
                                        if style == .male { maleVoice = p.id } else { actorVoice = p.id }
                                        SharedStore.ttsMaleVoice = maleVoice
                                        SharedStore.ttsActorVoice = actorVoice
                                    } label: {
                                        Text(p.name)
                                            .font(.caption)
                                            .padding(.horizontal, 12).padding(.vertical, 7)
                                            .background(voiceID == p.id ? accent.opacity(0.28) : Color(.secondarySystemBackground))
                                            .foregroundColor(.primary)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Text("语速").font(.caption).foregroundColor(.secondary)
                            Slider(value: $speed, in: 0.6...1.4, step: 0.05)
                            Text(String(format: "%.2f", speed)).font(.caption2).monospacedDigit()
                        }
                    }

                    // 凭据
                    DisclosureGroup(isExpanded: $showCreds) {
                        VStack(alignment: .leading, spacing: 8) {
                            field("AppID", text: $appid, secure: false)
                            field("Access Token", text: $token, secure: true)
                            field("Cluster", text: $cluster, secure: false)
                            Text("控制台 → 语音技术 → 应用列表里能看到 AppID 和 Access Token。Cluster 一般就是 volcano_tts。点「保存」后只存在这台手机。")
                                .font(.caption2).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                SharedStore.volcanoAppID = appid
                                SharedStore.volcanoToken = token
                                SharedStore.volcanoCluster = cluster
                                SharedStore.ttsMaleVoice = maleVoice
                                SharedStore.ttsActorVoice = actorVoice
                                status = "已保存"
                            } label: {
                                Text("保存")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, 6)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "key.fill")
                            Text(appid.isEmpty ? "填火山引擎凭据（第一次要填）" : "火山引擎凭据")
                                .font(.subheadline).fontWeight(.semibold)
                        }
                    }
                    .padding(14)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // 生成
                    Button {
                        generate()
                    } label: {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(.black) }
                            Text(busy ? "生成中…" : "生成男声")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(ready ? accent : Color(.systemGray4))
                        .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(!ready || busy)

                    if !status.isEmpty {
                        Text(status)
                            .font(.caption)
                            .foregroundColor(status.hasPrefix("✅") ? .green : .secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if let data = result {
                        HStack(spacing: 10) {
                            Button {
                                play(data)
                            } label: {
                                Label("播放", systemImage: "play.circle.fill")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            Button {
                                showShare = true
                            } label: {
                                Label("分享/存文件", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("提示：文字转语音不用录音、不用变声，所以最干净、最像真人；变声那条（录音→男声）在「变声棚」里。")
                        .font(.caption2).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
            .navigationTitle("文字转语音")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { presentation.wrappedValue.dismiss() }
                }
            }
            .sheet(isPresented: $showShare) {
                if let data = result {
                    ShareSheet(items: [AudioFileWriter.temporaryWav(data: data, name: "男声朗读")])
                }
            }
        }
    }

    @ViewBuilder
    private func field(_ title: String, text binding: Binding<String>, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundColor(.secondary)
            if secure {
                SecureField(title, text: binding)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                TextField(title, text: binding)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private func generate() {
        let creds = VolcanoTTS.Creds(appid: appid, token: token, cluster: cluster,
                                     voiceType: voiceID, speed: speed)
        busy = true
        status = "请求火山引擎…"
        Task {
            do {
                let data = try await VolcanoTTS.synthesize(text: text, creds: creds)
                result = data
                status = "✅ 好了（\(max(1, data.count / 1024)) KB），点下面播放"
                play(data)
            } catch {
                status = "❌ " + (error.localizedDescription)
            }
            busy = false
        }
    }

    private func play(_ data: Data) {
        do {
            player = try AVAudioPlayer(data: data)
            player?.prepareToPlay()
            player?.play()
        } catch {
            // 24k/16k 的 wav 偶尔 AVAudioPlayer 不认，落盘再播
            let url = AudioFileWriter.temporaryWav(data: data, name: "male_tts")
            if let p = try? AVAudioPlayer(contentsOf: url) {
                player = p
                p.play()
            } else {
                status = "❌ 播放失败：\(error.localizedDescription)"
            }
        }
    }
}

/// wav 落盘 + 系统分享
enum AudioFileWriter {
    static func temporaryWav(data: Data, name: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)-\(Int(Date().timeIntervalSince1970)).wav")
        try? data.write(to: url)
        return url
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
