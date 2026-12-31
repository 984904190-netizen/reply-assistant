import SwiftUI
import UIKit

/// 📖 接话手册（v87）：把《中国式接话智慧》《回话公式》《好好接话》《所谓情商高就是会说话》
/// 等书的章节主题落成的技巧 + 可直接发的回话，做成随时能翻的离线手册。
/// 内容来源见 Shared/CorpusExtZD.json 的 meta，句子是编写稿，不是原书摘抄。
struct HandbookView: View {

    @Environment(\.presentationMode) private var presentation

    struct Formula: Identifiable {
        let id = UUID()
        let name: String
        let steps: [String]
        let note: String
    }

    struct Technique: Identifiable {
        let id = UUID()
        let principle: String
        let formula: String
        let example: String
    }

    struct Scene: Identifiable {
        let id = UUID()
        let key: String
        let name: String
        let books: String
        let when: String
        let techniques: [Technique]
        let lines: [String]
    }

    @State private var formulas: [Formula] = []
    @State private var scenes: [Scene] = []
    @State private var rules: [String] = []
    @State private var copied = ""
    @State private var keyword = ""

    private var filtered: [Scene] {
        let k = keyword.trimmingCharacters(in: .whitespaces)
        guard !k.isEmpty else { return scenes }
        return scenes.filter { $0.name.contains(k) || $0.when.contains(k) || $0.books.contains(k) || $0.lines.contains { $0.contains(k) } }
    }

    var body: some View {
        NavigationView {
            List {
                if !formulas.isEmpty {
                    Section(header: Text("先用这四个公式")) {
                        ForEach(formulas) { f in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(f.name).font(.subheadline).fontWeight(.semibold)
                                ForEach(f.steps, id: \.self) { s in
                                    Text("· " + s).font(.caption).foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if !f.note.isEmpty {
                                    Text("例：" + f.note).font(.caption2).foregroundColor(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }

                Section(header: Text("场景（\(scenes.count) 个 · \(totalLines) 句可直接发）")) {
                    ForEach(filtered) { s in
                        NavigationLink {
                            sceneDetail(s)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s.name).font(.subheadline).fontWeight(.medium)
                                Text(s.when).font(.caption2).foregroundColor(.secondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }

                Section {
                    Text("技巧是读通这几本书的章节主题后提炼成的公式；回话是按场景分寸写的口语，能原样发出去。书上原文没有免费全文，这里不做摘抄冒充。")
                        .font(.caption2).foregroundColor(.secondary)
                }
                if !rules.isEmpty {
                    Section(header: Text("写回话的规矩（自己写也照这个来）")) {
                        ForEach(rules, id: \.self) { r in
                            Text(r).font(.caption).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .searchable(text: $keyword, prompt: "搜场景或句子里的话")
            .navigationTitle("📖 接话手册")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { presentation.wrappedValue.dismiss() }
                }
            }
            .overlay(alignment: .bottom) {
                if !copied.isEmpty {
                    Text("已复制：\(copied)")
                        .font(.caption).lineLimit(1)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                        .padding(.bottom, 22)
                }
            }
            .onAppear { load() }
        }
        .navigationViewStyle(.stack)
    }

    private var totalLines: Int { scenes.reduce(0) { $0 + $1.lines.count } }

    @ViewBuilder
    private func sceneDetail(_ s: Scene) -> some View {
        List {
            Section(header: Text(s.books)) {
                Text(s.when).font(.footnote).foregroundColor(.secondary)
            }
            Section(header: Text("说话技巧（\(s.techniques.count)）")) {
                ForEach(s.techniques) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.principle).font(.subheadline).fontWeight(.semibold)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(t.formula).font(.caption).foregroundColor(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if t.example != "—" && !t.example.isEmpty {
                            Text("例：" + t.example).font(.caption2).foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            Section(header: Text("可直接发的回话（\(s.lines.count)）")) {
                ForEach(s.lines, id: \.self) { line in
                    Button {
                        UIPasteboard.general.string = line
                        copied = line
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                            if copied == line { copied = "" }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Text(line).font(.callout).foregroundColor(.primary)
                                .fixedSize(horizontal: false, vertical: true)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 6)
                            Image(systemName: "doc.on.doc").font(.caption).foregroundColor(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle(s.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - 读取 JSON

    private func load() {
        guard scenes.isEmpty else { return }
        guard let url = Bundle.main.url(forResource: "CorpusExtZD", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        if let fs = root["formulas"] as? [[String: Any]] {
            formulas = fs.map { f in
                let name = (f["name"] as? String) ?? ""
                let steps = (f["steps"] as? [String]) ?? []
                let note = (f["例子"] as? String) ?? (f["适用"] as? String) ?? ""
                return Formula(name: name, steps: steps, note: note)
            }
        }

        if let meta = root["meta"] as? [String: Any],
           let rs = meta["去AI味规则"] as? [String] {
            rules = rs
        }

        if let ss = root["scenes"] as? [[String: Any]] {
            scenes = ss.map { s in
                let ts = (s["技巧"] as? [[String: Any]]) ?? []
                let techs = ts.map { t in
                    Technique(principle: (t["原则"] as? String) ?? "",
                              formula: (t["公式"] as? String) ?? "",
                              example: (t["例子"] as? String) ?? "—")
                }
                return Scene(key: (s["key"] as? String) ?? UUID().uuidString,
                             name: (s["name"] as? String) ?? "",
                             books: (s["books"] as? String) ?? "",
                             when: (s["何时用"] as? String) ?? "",
                             techniques: techs,
                             lines: (s["回话"] as? [String]) ?? [])
            }
        }

        // 恋爱固定 SOP：按阶段分行列出，标注哪一句只能在哪个阶段发
        if let lurl = Bundle.main.url(forResource: "LoveSOP", withExtension: "json"),
           let ldata = try? Data(contentsOf: lurl),
           let lroot = try? JSONSerialization.jsonObject(with: ldata) as? [String: Any],
           let ls = lroot["scenes"] as? [[String: Any]] {
            let order: [(String, String)] = [("new", "刚认识"), ("talk", "聊得开"), ("flirt", "暧昧"), ("together", "在一起")]
            for s in ls {
                let ts = (s["技巧"] as? [[String: Any]]) ?? []
                let techs = ts.map { t in
                    Technique(principle: (t["原则"] as? String) ?? "",
                              formula: (t["公式"] as? String) ?? "",
                              example: (t["例子"] as? String) ?? "—")
                }
                var flat: [String] = []
                if let byStage = s["lines"] as? [String: [String]] {
                    for (k, label) in order {
                        for l in (byStage[k] ?? []) { flat.append("[" + label + "] " + l) }
                    }
                }
                if flat.isEmpty { continue }
                scenes.append(Scene(key: "love_" + ((s["key"] as? String) ?? UUID().uuidString),
                                    name: "恋爱·" + ((s["name"] as? String) ?? ""),
                                    books: "恋爱回复固定 SOP（硬指标）",
                                    when: (s["何时用"] as? String) ?? "",
                                    techniques: techs,
                                    lines: flat))
            }
        }

        // 通用接话 SOP：职场 / 客户 / 谈判 / 社交 / 朋友 / 长辈 / 微信，按语气档分行
        if let gnurl = Bundle.main.url(forResource: "GeneralSOP", withExtension: "json"),
           let gndata = try? Data(contentsOf: gnurl),
           let gnroot = try? JSONSerialization.jsonObject(with: gndata) as? [String: Any],
           let gs = gnroot["scenes"] as? [[String: Any]] {
            var modeNames: [String: String] = [:]
            if let ms = gnroot["模式"] as? [[String: Any]] {
                for m in ms {
                    if let k = m["key"] as? String, let n = m["name"] as? String { modeNames[k] = n }
                }
            }
            let toneOrder: [(String, String)] = [("formal", "对上"), ("peer", "平级"), ("close", "亲近")]
            for s in gs {
                let ts = (s["技巧"] as? [[String: Any]]) ?? []
                let techs = ts.map { t in
                    Technique(principle: (t["原则"] as? String) ?? "",
                              formula: (t["公式"] as? String) ?? "",
                              example: (t["例子"] as? String) ?? "—")
                }
                var flat: [String] = []
                if let byTone = s["lines"] as? [String: [String]] {
                    for (k, label) in toneOrder {
                        for l in (byTone[k] ?? []) { flat.append("[" + label + "] " + l) }
                    }
                }
                if flat.isEmpty { continue }
                let mk = (s["mode"] as? String) ?? ""
                let prefix = modeNames[mk] ?? mk
                scenes.append(Scene(key: "gen_" + ((s["key"] as? String) ?? UUID().uuidString),
                                    name: prefix + "·" + ((s["name"] as? String) ?? ""),
                                    books: "通用接话固定 SOP（多模式 · 硬指标）",
                                    when: (s["何时用"] as? String) ?? "",
                                    techniques: techs,
                                    lines: flat))
            }
        }

        // 模式话术 SOP：职场/体制内/黑话/谋略/人情/长辈/砍价/生活/难题，按模式逐个列出
        if let mnurl = Bundle.main.url(forResource: "ModeSOP", withExtension: "json"),
           let mndata = try? Data(contentsOf: mnurl),
           let mnroot = try? JSONSerialization.jsonObject(with: mndata) as? [String: Any],
           let mm = mnroot["modes"] as? [[String: Any]] {
            for s in mm {
                let ts = (s["技巧"] as? [[String: Any]]) ?? []
                let techs = ts.map { t in
                    Technique(principle: (t["原则"] as? String) ?? "",
                              formula: (t["公式"] as? String) ?? "",
                              example: (t["例子"] as? String) ?? "—")
                }
                let flat = (s["lines"] as? [String]) ?? []
                if flat.isEmpty { continue }
                let g = (s["group"] as? String) ?? ""
                scenes.append(Scene(key: "mode_" + ((s["id"] as? String) ?? UUID().uuidString),
                                    name: (g.isEmpty ? "" : g + "·") + ((s["name"] as? String) ?? ""),
                                    books: "模式话术固定 SOP（硬指标）",
                                    when: (s["何时用"] as? String) ?? "",
                                    techniques: techs,
                                    lines: flat))
            }
        }
    }
}
