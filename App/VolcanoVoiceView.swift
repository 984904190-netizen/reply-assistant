import SwiftUI
import UIKit
import AVFoundation

/// 录音变男声（云端代转）：录一段你自己的话，一键把录音发给豆包助手，
/// 助手用神经换声模型转成男声再发回来。
/// 说明：手机本地跑不出这种真人男声（本地只有变调算法，就是之前那批电子音）；
/// 云端的「音色转换」已下线，所以这里走"人机接力"，不依赖任何第三方账号。
@MainActor
struct VolcanoVoiceView: View {

    @Environment(\.presentationMode) private var presentation
    @StateObject private var session = VoiceSession()

    @State private var status = ""
    @State private var showShare = false

    private let accent = DesignSystem.shared.accent

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {

                    Text("录 5–10 秒，交给豆包助手按 101 Hz 男声模板免费复刻：内容、语速、停顿全保留，只换音色——就是你说“这个可以”的那一版效果。")
                        .font(.footnote).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill").foregroundColor(accent)
                        Text("模板标准：基频 101–110 Hz · 时长保住 83% · 响度 −16 LUFS")
                            .font(.caption2).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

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

                    // 录音要点
                    VStack(alignment: .leading, spacing: 6) {
                        Text("录的时候注意").font(.subheadline).fontWeight(.semibold)
                        Text("• 安静环境，别开免提、别贴太近（15 厘米左右）\n• 一次说 5–10 秒就够，太长模型会删字\n• 说话别太轻，正常音量最像真人")
                            .font(.caption).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    // 操作
                    if session.hasRecording {
                        Button {
                            if let data = session.recordedData() {
                                session.play(data: data)
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.circle.fill")
                                Text("听一下录的")
                            }
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)

                        Button {
                            showShare = true
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "paperplane.fill")
                                Text("发给豆包助手转男声")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(accent)
                            .foregroundColor(Color(red: 0.1, green: 0.1, blue: 0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)

                        Text("点上面按钮会弹出分享面板，选微信里的「豆包」发过去，或者说一句“这个变男声”，几十秒给你回男声版。")
                            .font(.caption2).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !status.isEmpty {
                        Text(status).font(.caption).foregroundColor(.secondary)
                    }

                    Spacer(minLength: 8)
                }
                .padding(16)
            }
            .navigationTitle("录音变男声")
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
                if let data = session.recordedData() {
                    ShareSheet(items: [AudioFileWriter.temporaryWav(data: data, name: "原声")])
                }
            }
        }
    }

    private func barHeight(_ i: Int) -> CGFloat {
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
}
