import SwiftUI

/// The in-app user guide (content generated from tools/manual.py, shared with the web build).
/// Chapters expand and collapse; sub-sections fold too; search filters everything.
struct UserGuideView: View {
    @Environment(\.vjTheme) var theme
    @State private var open: Set<String> = []
    @State private var query = ""

    private var chapters: [UserGuide.Chapter] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return UserGuide.chapters }
        return UserGuide.chapters.filter { c in
            (c.title + " " + c.summary).lowercased().contains(q) || c.blocks.contains { UserGuideView.text($0).lowercased().contains(q) }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button("Expand all") { open = Set(UserGuide.chapters.map(\.id)) }
                        Button("Collapse all") { open = [] }
                        Spacer()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    if query.isEmpty {
                        DisclosureGroup("Contents") {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(UserGuide.chapters.enumerated()), id: \.offset) { i, c in
                                    Button("\(i + 1). \(c.title)") {
                                        open.insert(c.id)
                                        withAnimation { proxy.scrollTo(c.id, anchor: .top) }
                                    }
                                    .font(.system(size: 14))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                        }
                        .font(.system(size: 13, weight: .bold))
                        .padding(10).background(RoundedRectangle(cornerRadius: 8).fill(theme.panel2))
                    }
                    ForEach(chapters) { c in
                        let n = (UserGuide.chapters.firstIndex(of: c) ?? 0) + 1
                        DisclosureGroup(isExpanded: Binding(get: { open.contains(c.id) || !query.isEmpty }, set: { if $0 { open.insert(c.id) } else { open.remove(c.id) } })) {
                            ChapterBody(blocks: c.blocks).padding(.leading, 6).padding(.top, 4)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(n). \(c.title)").font(.system(size: 17, weight: .bold)).foregroundStyle(theme.text)
                                Text(c.summary).font(.system(size: 12)).foregroundStyle(theme.muted)
                            }
                            .padding(.vertical, 6)
                        }
                        .id(c.id)
                        Divider().overlay(theme.line)
                    }
                }
                .padding(20)
                .tint(theme.accent)
            }
        }
        .background(theme.panel)
        .searchable(text: $query, prompt: "Search the guide")
        .navigationTitle("User guide")
        .navigationBarTitleDisplayMode(.inline)
    }

    static func text(_ b: UserGuide.Block) -> String {
        switch b {
        case .heading(let s), .paragraph(let s), .code(let s): return s
        case .bullets(let a): return a.joined(separator: " ")
        case .table(let r): return r.flatMap { $0 }.joined(separator: " ")
        }
    }
}

/// Blocks of one chapter; each sub-heading starts a foldable section.
private struct ChapterBody: View {
    @Environment(\.vjTheme) var theme
    let blocks: [UserGuide.Block]

    private struct Section: Identifiable { let id: Int; let title: String?; let blocks: [UserGuide.Block] }
    private var sections: [Section] {
        var out: [Section] = []
        var title: String? = nil, cur: [UserGuide.Block] = []
        for b in blocks {
            if case .heading(let h) = b {
                if title != nil || !cur.isEmpty { out.append(Section(id: out.count, title: title, blocks: cur)) }
                title = h; cur = []
            } else { cur.append(b) }
        }
        out.append(Section(id: out.count, title: title, blocks: cur))
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(sections) { s in
                if let t = s.title {
                    SubSection(title: t, blocks: s.blocks)
                } else {
                    BlockList(blocks: s.blocks)
                }
            }
        }
    }
}

private struct SubSection: View {
    @Environment(\.vjTheme) var theme
    let title: String
    let blocks: [UserGuide.Block]
    @State private var expanded = true
    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            BlockList(blocks: blocks).padding(.top, 4)
        } label: {
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(theme.accent)
        }
    }
}

private struct BlockList: View {
    @Environment(\.vjTheme) var theme
    let blocks: [UserGuide.Block]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, b in
                switch b {
                case .heading(let s):
                    Text(s).font(.system(size: 15, weight: .bold)).foregroundStyle(theme.accent)
                case .paragraph(let s):
                    rich(s).font(.system(size: 14)).foregroundStyle(theme.text).fixedSize(horizontal: false, vertical: true)
                case .bullets(let items):
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(items.indices, id: \.self) { i in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("•").foregroundStyle(theme.accent)
                                rich(items[i]).font(.system(size: 14)).foregroundStyle(theme.text).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                case .code(let s):
                    ScrollView(.horizontal) {
                        Text(s).font(.system(size: 12, design: .monospaced)).foregroundStyle(theme.text).textSelection(.enabled).padding(10)
                    }
                    .background(RoundedRectangle(cornerRadius: 6).fill(theme.bg))
                case .table(let rows):
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                        ForEach(rows.indices, id: \.self) { r in
                            GridRow {
                                ForEach(rows[r].indices, id: \.self) { c in
                                    rich(rows[r][c])
                                        .font(.system(size: r == 0 ? 12 : 13, weight: r == 0 ? .semibold : .regular))
                                        .foregroundStyle(r == 0 ? theme.muted : theme.text)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            if r == 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 6).fill(theme.panel2))
                }
            }
        }
    }

    /// **bold**, *italic* and `code` via Markdown.
    private func rich(_ s: String) -> Text {
        if let a = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) { return Text(a) }
        return Text(s)
    }
}
