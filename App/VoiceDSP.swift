import Foundation
import AVFoundation

/// 电脑版 `变声核心.py` 的 Swift 移植（整段离线处理，和实时版同一套参数）
///
/// 链路：WSOLA 时间伸缩 + 重采样回读降调 → 男性声道近似滤波
///       （80 Hz 高通 / 170 Hz 低频搁架 / 3.2 kHz 削亮 / 8.5 kHz 低通）
///       → 噪声门 → 软压缩 → tanh 限幅
///
/// 和系统自带变调单元的区别：WSOLA 是重叠相加 + 相似度对齐，句尾和气声不会打嗝；
/// 后面的四段滤波负责把「小黄人」拉回成年男声的胸腔感。
final class VoiceDSP {

    let fs: Double

    init(fs: Double = 48000) { self.fs = fs }

    // MARK: - 双二阶（RBJ / Butterworth）

    private struct Biquad {
        var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
        var z1: Float = 0, z2: Float = 0

        mutating func process(_ x: Float) -> Float {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }

        mutating func run(_ x: [Float]) -> [Float] {
            var out = [Float](repeating: 0, count: x.count)
            for i in 0..<x.count { out[i] = process(x[i]) }
            return out
        }
    }

    private static func hp(_ fs: Double, _ f0: Double, q: Double = 0.70710678) -> Biquad {
        let w0 = 2 * Double.pi * f0 / fs
        let cw = cos(w0), alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        var b = Biquad()
        b.b0 = Float(((1 + cw) / 2) / a0)
        b.b1 = Float(-(1 + cw) / a0)
        b.b2 = b.b0
        b.a1 = Float(-2 * cw / a0)
        b.a2 = Float((1 - alpha) / a0)
        return b
    }

    private static func lp(_ fs: Double, _ f0: Double, q: Double = 0.70710678) -> Biquad {
        let w0 = 2 * Double.pi * f0 / fs
        let cw = cos(w0), alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        var b = Biquad()
        b.b0 = Float(((1 - cw) / 2) / a0)
        b.b1 = Float((1 - cw) / a0)
        b.b2 = b.b0
        b.a1 = Float(-2 * cw / a0)
        b.a2 = Float((1 - alpha) / a0)
        return b
    }

    private static func lowShelf(_ fs: Double, _ f0: Double, _ gainDB: Double, q: Double = 0.8) -> Biquad {
        let A = pow(10.0, gainDB / 40.0)
        let w0 = 2 * Double.pi * f0 / fs
        let cw = cos(w0), alpha = sin(w0) / (2 * q)
        let sqA = A.squareRoot()
        let b0 = A * ((A + 1) - (A - 1) * cw + 2 * sqA * alpha)
        let b1 = 2 * A * ((A - 1) - (A + 1) * cw)
        let b2 = A * ((A + 1) - (A - 1) * cw - 2 * sqA * alpha)
        let a0 = (A + 1) + (A - 1) * cw + 2 * sqA * alpha
        let a1 = -2 * ((A - 1) + (A + 1) * cw)
        let a2 = (A + 1) + (A - 1) * cw - 2 * sqA * alpha
        var b = Biquad()
        b.b0 = Float(b0 / a0); b.b1 = Float(b1 / a0); b.b2 = Float(b2 / a0)
        b.a1 = Float(a1 / a0); b.a2 = Float(a2 / a0)
        return b
    }

    private static func peak(_ fs: Double, _ f0: Double, _ gainDB: Double, q: Double = 1.0) -> Biquad {
        let A = pow(10.0, gainDB / 40.0)
        let w0 = 2 * Double.pi * f0 / fs
        let cw = cos(w0), alpha = sin(w0) / (2 * q)
        let b0 = 1 + alpha * A, b1 = -2 * cw, b2 = 1 - alpha * A
        let a0 = 1 + alpha / A, a1 = -2 * cw, a2 = 1 - alpha / A
        var b = Biquad()
        b.b0 = Float(b0 / a0); b.b1 = Float(b1 / a0); b.b2 = Float(b2 / a0)
        b.a1 = Float(a1 / a0); b.a2 = Float(a2 / a0)
        return b
    }

    // MARK: - WSOLA 变调

    /// 把 x 的音高乘 2^(semitones/12)，时长不变。semitones < 0 降调（女→男）。
    func pitchShift(_ x: [Float], semitones: Float) -> [Float] {
        if abs(semitones) < 0.05 { return x }
        let r = pow(2.0, Double(semitones) / 12.0)
        let N = 1024, Hs = 512, search = 192
        let head = N - Hs
        let n = x.count
        guard n > N + search * 2 else { return x }

        var win = [Float](repeating: 0, count: N)
        for i in 0..<N {
            win[i] = Float(0.5 - 0.5 * cos(2 * Double.pi * Double(i) / Double(N)))
        }
        let Ha = Double(Hs) * r

        var out = [Float](repeating: 0, count: n * 3 + N + Hs * 4)
        var wpos = 0
        var pos = 0.0
        var prev: [Float]?

        while true {
            let nominal = Int(pos)
            if nominal + N + search + 1 > n { break }

            var cand = nominal
            if let tpl = prev, nominal - search >= 0, nominal + search + head <= n {
                let lo = nominal - search
                var te = 0.0
                for i in 0..<head { let v = Double(tpl[i]); te += v * v }
                var best = -Double.greatestFiniteMagnitude
                var bestIdx = nominal
                // 相似度搜索每 2 个采样取一个候选：手机上快一倍，对齐精度肉眼/耳朵都分不出来
                for off in stride(from: 0, through: 2 * search, by: 2) {
                    let b = lo + off
                    var c = 0.0, en = 0.0
                    for i in 0..<head {
                        let a = Double(x[b + i])
                        c += a * Double(tpl[i])
                        en += a * a
                    }
                    let score = c / ((en * te).squareRoot() + 1e-9)
                    if score > best { best = score; bestIdx = b }
                }
                cand = bestIdx
            }

            if cand < 0 || cand + N > n {
                cand = nominal
                if cand < 0 || cand + N > n { break }
            }

            if wpos + N > out.count { out.append(contentsOf: [Float](repeating: 0, count: N + Hs * 2)) }
            for i in 0..<N { out[wpos + i] += x[cand + i] * win[i] }
            prev = Array(x[(cand + Hs)..<(cand + N)])
            wpos += Hs
            pos = Double(cand) + Ha
        }

        guard wpos > 1 else { return x }

        // 重采样回读：步长 r，输出仍是 n 个采样（时长不变）
        var y = [Float](repeating: 0, count: n)
        let limit = Double(wpos - 1)
        for i in 0..<n {
            let idx = Double(i) * r
            if idx >= limit { break }
            let i0 = Int(idx)
            let f = Float(idx - Double(i0))
            let a = out[i0]
            let b = out[min(i0 + 1, wpos - 1)]
            y[i] = a * (1 - f) + b * f
        }
        return y
    }

    // MARK: - 整条链

    struct Params {
        var semi: Float = -5.5
        var thick: Float = 4.0     // 170 Hz 低频搁架增益（dB）
        var bright: Float = -3.0   // 3.2 kHz 增益（dB，负=削亮）
        var lowpass: Float = 8500
        var gateDB: Float = -58
        var comp: Float = 0.55
        var gain: Float = 1.0
    }

    func process(_ x: [Float], p: Params) -> [Float] {
        if x.isEmpty { return x }

        // 1) 变调
        var y = pitchShift(x, semitones: p.semi)

        // 2) 男性声道近似滤波
        let cut = min(p.lowpass, Float(fs / 2 * 0.95))
        var f1 = VoiceDSP.hp(fs, 80)
        var f2 = VoiceDSP.lowShelf(fs, 170, Double(p.thick))
        var f3 = VoiceDSP.peak(fs, 3200, Double(p.bright))
        var f4 = VoiceDSP.lp(fs, Double(cut))
        var out = [Float](repeating: 0, count: y.count)
        for i in 0..<y.count {
            var v = f1.process(y[i])
            v = f2.process(v)
            v = f3.process(v)
            v = f4.process(v)
            out[i] = v
        }
        y = out

        // 3) 噪声门 + 软压缩 + 限幅（按 512 点一块，和实时版一致）
        let block = 512
        let gateThr = Float(pow(10.0, Double(p.gateDB) / 20.0))
        var gateEnv = Float(0)
        let gA: Float = 0.995
        let compThr: Float = 0.1
        var env = Float(0)
        var i = 0
        while i < y.count {
            let end = min(i + block, y.count)
            for k in i..<end {
                gateEnv = gA * gateEnv + (1 - gA) * abs(y[k])
                if gateEnv < gateThr {
                    let g = max(0, gateEnv / gateThr)
                    y[k] = y[k] * pow(g, 1.5)
                }
            }
            var sum: Float = 0
            for k in i..<end { sum += y[k] * y[k] }
            let e = (sum / Float(end - i)).squareRoot() + 1e-9
            env = 0.85 * env + 0.15 * e
            var g: Float = 1
            if env > compThr {
                let ratio = 1.0 + 2.0 * p.comp
                g = pow(compThr / env, 1 - 1 / ratio)
            }
            for k in i..<end {
                y[k] = tanh(y[k] * g * p.gain * 1.05) * 0.97
            }
            i = end
        }
        return y
    }

    // MARK: - 文件级入口

    /// 读任意采样率的单声道/立体声音频文件 → 48k 单声道 → 变声 → 写 48k 16bit WAV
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

    // MARK: - 自检（不依赖听感，直接量基频）

    /// 40 ms 自相关测基频，取中位数（人声 70~400 Hz）
    static func f0Median(_ x: [Float], fs: Double) -> Double {
        let n = Int(0.04 * fs)
        guard x.count > n * 2 else { return 0 }
        var vals: [Double] = []
        var i = 0
        while i + n <= x.count {
            let seg = Array(x[i..<(i + n)])
            var rms = 0.0
            for v in seg { rms += Double(v) * Double(v) }
            rms = (rms / Double(n)).squareRoot()
            if rms > 1e-3 {
                var mean = 0.0
                for v in seg { mean += Double(v) }
                mean /= Double(n)
                let s = seg.map { Double($0) - mean }
                let lo = Int(fs / 400), hi = min(Int(fs / 70), n - 1)
                var bestK = lo, bestV = -Double.greatestFiniteMagnitude
                var zero: Double = 0
                for k in 0..<n { zero += s[k] * s[k] }
                for k in lo..<hi {
                    var ac = 0.0
                    for j in 0..<(n - k) { ac += s[j] * s[j + k] }
                    if ac > bestV { bestV = ac; bestK = k }
                }
                if zero > 0, bestV > 0.3 * zero, bestK > 0 {
                    vals.append(fs / Double(bestK))
                }
            }
            i += n / 2
        }
        if vals.isEmpty { return 0 }
        vals.sort()
        return vals[vals.count / 2]
    }

    /// 合成一段近女声的谐波信号（和电脑版同一个测试信号思路）
    static func syntheticFemale(fs: Double = 48000, dur: Double = 2.0, f0: Double = 215.0) -> [Float] {
        let n = Int(fs * dur)
        var sig = [Double](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / fs
            let inst = f0 * (1 + 0.03 * sin(2 * Double.pi * 0.7 * t))
            phase += 2 * Double.pi * inst / fs
            var v = 0.0
            for h in 1...15 { v += sin(Double(h) * phase) / Double(h) }
            sig[i] = v
        }
        var y = sig
        for (fc, bw, g) in [(550.0, 90.0, 1.0), (1200.0, 110.0, 0.7), (2600.0, 160.0, 0.45), (3600.0, 220.0, 0.25)] {
            let r = exp(-Double.pi * bw / fs)
            let b0 = 1 - r
            let a1 = -2 * r * cos(2 * Double.pi * fc / fs)
            let a2 = r * r
            var x1 = 0.0, y1 = 0.0, y2 = 0.0
            for i in 0..<n {
                let xin = sig[i]
                let outv = b0 * xin - a1 * y1 - a2 * y2
                x1 = xin; y2 = y1; y1 = outv
                y[i] += g * outv
            }
            _ = x1
        }
        var peak = 0.0
        for v in y { peak = max(peak, abs(v)) }
        let k = 0.35 / (peak + 1e-9)
        return y.map { Float($0 * k) }
    }

    /// 跑一遍完整自检，返回给人看的结论（App 里和 CI 里都用这个）
    static func selfTest() -> (text: String, ok: Bool) {
        let fs = 48000.0
        let src = syntheticFemale(fs: fs)
        var p = Params()
        p.semi = -5.5
        p.thick = 4
        p.bright = -3
        p.gateDB = -90
        p.comp = 0

        let t0 = Date()
        let out = VoiceDSP(fs: fs).process(src, p: p)
        let ms = Date().timeIntervalSince(t0) * 1000

        let skip = src.count / 4
        let fIn = VoiceDSP.f0Median(Array(src[skip...]), fs: fs)
        let fOut = VoiceDSP.f0Median(Array(out[skip...]), fs: fs)
        let ratio = fOut / max(fIn, 1e-9)
        let expect = pow(2.0, -5.5 / 12.0)
        let ok = abs(ratio - expect) < 0.06 && out.count == src.count

        let text = String(format: "输入 %.1f Hz → 输出 %.1f Hz，实测比 %.3f（理论 %.3f），时长 %.2fs，耗时 %.0f ms",
                          fIn, fOut, ratio, expect, Double(out.count) / fs, ms)
        return (text, ok)
    }
}
