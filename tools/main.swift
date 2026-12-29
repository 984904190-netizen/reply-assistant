// CI / 本机自检入口：直接在 macOS runner 上跑一遍 VoiceDSP，量基频，不靠耳朵。
// 编译：swiftc -O App/VoiceDSP.swift tools/main.swift -o dsp_selftest
import Foundation
import Darwin

func measure(semi: Float, thick: Float, bright: Float) -> (Double, Double) {
    let fs = 48000.0
    let src = VoiceDSP.syntheticFemale(fs: fs)
    var p = VoiceDSP.Params()
    p.semi = semi
    p.thick = thick
    p.bright = bright
    p.gateDB = -90
    p.comp = 0
    let out = VoiceDSP(fs: fs).process(src, p: p)
    let skip = src.count / 4
    let fIn = VoiceDSP.f0Median(Array(src[skip...]), fs: fs)
    let fOut = VoiceDSP.f0Median(Array(out[skip...]), fs: fs)
    print(String(format: "CASE semi=%+.1f  输入 %.1f Hz → 输出 %.1f Hz  实测比 %.3f  理论 %.3f  时长 %.2fs",
                 semi, fIn, fOut, fOut / max(fIn, 1e-9), pow(2.0, Double(semi) / 12.0),
                 Double(out.count) / fs))
    return (fIn, fOut)
}

// 1) 整体自检（App 里点「音质自检」跑的是同一个函数）
let r = VoiceDSP.selfTest()
print("SELFTEST " + r.text)

// 2) 三档男声各自的实测比
var ok = r.ok
for (semi, thick, bright) in [(-7.5, Float(6), Float(-4.5)), (-5.5, 4, -3), (-4.0, 2, -1.5)] {
    let (fIn, fOut) = measure(semi: Float(semi), thick: thick, bright: bright)
    let expect = pow(2.0, semi / 12.0)
    if abs(fOut / max(fIn, 1e-9) - expect) > 0.06 || fIn < 150 || fIn > 300 { ok = false }
}

// 3) 边界：非整数长度、静音段、超短输入不能崩
let edge = VoiceDSP(fs: 48000).process([Float](repeating: 0, count: 12345), p: VoiceDSP.Params())
print("EDGE 长度 12345 → 输出 \(edge.count)（应等于输入）")
if edge.count != 12345 { ok = false }

print(ok ? "SELFTEST_OK" : "SELFTEST_FAIL")
exit(ok ? 0 : 1)
