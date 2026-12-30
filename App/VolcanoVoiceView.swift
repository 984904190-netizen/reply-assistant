import SwiftUI
import UIKit
import AVFoundation

/// 火山换声（独立页面）：录一段你自己的话 → 换成目标男声。
/// 和「本机」档的区别：内容、语速、语气都是你原来的，只换音色，走云端音色转换。
@MainActor
struct VolcanoVoiceView: View {

    @Environment(\.presentationMode) private var presentation
    @StateObject private var session = VoiceSession()

    @State private var voices = VoiceChanger.volcanoVoices
    @State private var selected: VoiceOption = VoiceChanger.volcanoVoices[0]
    @State private var appid = SharedStore.volcanoAppID
    @State private var token = SharedStore.volcanoToken
    @State private var cluster = SharedStore.volcanoVCCluster
    @State private var showCreds = false

    @State private var busy = false
    @State private var status = ""
    @State private var result: Data?
    @State private var showShare = false

    private let accent = DesignSystem.shared.accent

    private var ready: Bool {
        !appid.isEmpty && !token.isEmpty && session.hasRecording
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {

                    Text("录你的一段话，换成男声说出来。说的内容、语速、停顿都保留，只有音色变了。")
                        .font(.footnote).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    // 录音区
                    VStack(spacing: 12) {
                        HStack(spacing: 6) {
                            ForEach(0..<24, id: \.self) { i in
                                Capsule()
                                    .fill(Color(.systemGray4))
                                    .frame(width: 4, height: barHeight(i))
                            }
                        }
                        .frame(height: 42)
                        .frame(maxWidth: .infinity)

                        Text(session.durationText)
                            .font(.title3).monospacedDigit()

                        HStack(spacing: 12) {
                            Button {
                                Task {
                                    if session.hasRecording {
                                        session.discardRecording()
                                        result = nil
                                        status = ""
                                    } else {
                                        let ok = await session.requestPermission()
                                        if ok { await session.startRecording() }
                                        else { status = "❌ 没拿到麦克风权限，去系统设置里开一下" }
                                    }
                                }
                            } label: {
                                Label(session.isRecording ? "取消" : (session.hasRecording ? "重录" : "开始录音"),
                                      systemImage: session.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)

                            if session.hasRecording {
                                Button {
                                    session.stopRecording()
                                } label: {
                                    Label("停止", systemImage: "stop.fill")
                                        .frame(maxWidth: .infinity, minHeight: 46)
                                        .background(Color(.secondarySystemBackground))
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                    // 目标音色
                    VStack(alignment: .leading, spacing: 8) {
                        Text("换成谁的声音").font(.subheadline).fontWeight(.semibold)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 108), spacing: 8)], spacing: 8) {
                            ForEach(voices, id: \.id) { v in
                                Button {
                                    selected = v
                                    SharedStore.volcanoVCVoice = v.id
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(v.emoji)
                                        Text(v.name).font(.caption).lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .background(selected.id == v.id ? accent.opacity(0.3) : Color(.secondarySystemBackground))
                                    .foregroundColor(.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Text("音色 ID：\(selected.id)")
                            .font(.caption2).foregroundColor(.secondary)
                    }

                    // 凭据
                    DisclosureGroup(isExpanded: $showCreds) {
                        VStack(alignment: .leading, spacing: 8) {
                            credField("AppID", text: $appid, secure: false)
                            credField("Access Token", text: $token, secure: true)
                            credField("Cluster（换声一般 volcano_vc）", text: $cluster, secure: false)
                            Button {
                                SharedStore.volcanoAppID = appid
                                SharedStore.volcanoToken = token
                                SharedStore.volcanoVCCluster = cluster
                                status = "已保存"
                            } label: {
                                Text("保存")
                                    .fontWeight(.semibold)
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            Text("和「文字转语音」用同一套 AppID / Token，填过一次就不用再填。")
                                .font(.caption2).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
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
                        convert()
                    } label: {
                        HStack(spacing: 8) {
                            if busy { ProgressView().tint(.black) }
                            Text(busy ? "换声处理中…" : "换成男声")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(ready && !busy ? accent : Color(.systemGray4))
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
                                session.play(data: data)
                            } label: {
                                Label("播放", systemImage: "play.circle.fill")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            Button { showShare = true } label: {
                                Label("分享/存文件", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("火山换声")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") {
                        session.stopPlayback()
                        presentation.wrappedValue.dismiss()
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let data = result {
                    ShareSheet(items: [AudioFileWriter.temporaryWav(data: data, name: "换声男声")])
                }
            }
        }
    }

    private func barHeight(_ i: Int) -> CGFloat {
        // 简单的电平示意，录音时按 session.level 起伏
        let base: CGFloat = 6
        guard session.isRecording else { return base }
        let raw: Float = (session.level + 60.0) / 50.0
        let clamped: Float = max(0.0, min(1.0, raw))
        let lvl: CGFloat = CGFloat(clamped)
        let step: Int = (i * 37) % 11
        let wobble: CGFloat = CGFloat(step) / 11.0
        let factor: CGFloat = 0.4 + 0.6 * wobble
        let amp: CGFloat = 34.0
        let extra: CGFloat = amp * lvl * factor
        return base + extra
    }

    @ViewBuilder
    private func credField(_ title: String, text binding: Binding<String>, secure: Bool) -> some View {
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

    private func convert() {
        guard let wav = session.recordedData() else {
            status = "❌ 先录一段"
            return
        }
        busy = true
        status = "正在上传给火山…"
        let voiceType = selected.id
        Task {
            do {
                let out = try await VolcanoVC.convert(wav: wav,
                                                      appid: appid,
                                                      token: token,
                                                      cluster: cluster,
                                                      voiceType: voiceType)
                result = out
                status = "✅ 好了（\(max(1, out.count / 1024)) KB，\(selected.name)），点下面播放"
                session.play(data: out)
            } catch {
                status = "❌ " + error.localizedDescription
            }
            busy = false
        }
    }
}
