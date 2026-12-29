import Foundation
import AVFoundation

/// 文件级入口：读任意采样率的音频 → 48k 单声道 → VoiceDSP 处理 → 写 48k 16bit WAV
/// 单独一个文件，是因为 VoiceDSP.swift 要保持“纯数学、不依赖 AVFoundation”，
/// 这样同一份算法能直接在本机（Windows/macOS 命令行）编译跑基频自检。
extension VoiceDSP {

    static func convertFile(input: URL, output: URL, p: Params) throws {
        let inFile = try AVAudioFile(forReading: input)
        let inFmt = inFile.processingFormat
        let frames = AVAudioFrameCount(inFile.length)
        guard frames > 0, let inBuf = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: frames) else {
            throw NSError(domain: "VoiceDSP", code: 1, userInfo: [NSLocalizedDescriptionKey: "音频为空"])
        }
        try inFile.read(into: inBuf)

        let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000,
                                   channels: 1, interleaved: false)!
        var mono: [Float]

        if abs(inFmt.sampleRate - 48000) < 1 && inFmt.channelCount == 1 {
            let src = inBuf.floatChannelData![0]
            mono = Array(UnsafeBufferPointer(start: src, count: Int(inBuf.frameLength)))
        } else {
            guard let conv = AVAudioConverter(from: inFmt, to: target) else {
                throw NSError(domain: "VoiceDSP", code: 2, userInfo: [NSLocalizedDescriptionKey: "无法转换音频格式"])
            }
            let ratio = 48000.0 / inFmt.sampleRate
            let cap = AVAudioFrameCount(Double(inBuf.frameLength) * ratio + 4096)
            guard let outBuf = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: cap) else {
                throw NSError(domain: "VoiceDSP", code: 3, userInfo: [NSLocalizedDescriptionKey: "缓冲区创建失败"])
            }
            var fed = false
            var err: NSError?
            conv.convert(to: outBuf, error: &err) { _, status in
                if fed { status.pointee = .endOfStream; return nil }
                fed = true
                status.pointee = .haveData
                return inBuf
            }
            if let err = err { throw err }
            let src = outBuf.floatChannelData![0]
            mono = Array(UnsafeBufferPointer(start: src, count: Int(outBuf.frameLength)))
        }

        guard !mono.isEmpty else {
            throw NSError(domain: "VoiceDSP", code: 4, userInfo: [NSLocalizedDescriptionKey: "音频解码为空"])
        }

        let engine = VoiceDSP(fs: 48000)
        let y = engine.process(mono, p: p)

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let outFile = try AVAudioFile(forWriting: output, settings: settings,
                                      commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let buf = AVAudioPCMBuffer(pcmFormat: outFile.processingFormat,
                                         frameCapacity: AVAudioFrameCount(y.count)) else {
            throw NSError(domain: "VoiceDSP", code: 5, userInfo: [NSLocalizedDescriptionKey: "输出缓冲区创建失败"])
        }
        buf.frameLength = AVAudioFrameCount(y.count)
        let dst = buf.floatChannelData![0]
        for i in 0..<y.count { dst[i] = max(-1, min(1, y[i])) }
        try outFile.write(from: buf)
    }
}
