import SwiftUI
import AppKit
import UniformTypeIdentifiers

// MARK: - 语言选项
struct Lang: Identifiable, Hashable {
    let id = UUID()
    let name: String   // 显示名
    let code: String   // pdf2zh 用的代码
}

let sourceLangs: [Lang] = [
    Lang(name: "English 英语", code: "en"),
    Lang(name: "简体中文", code: "zh"),
    Lang(name: "日本語", code: "ja"),
    Lang(name: "한국어", code: "ko"),
    Lang(name: "Français", code: "fr"),
    Lang(name: "Deutsch", code: "de"),
]

let targetLangs: [Lang] = [
    Lang(name: "简体中文", code: "zh"),
    Lang(name: "繁體中文", code: "zh-TW"),
    Lang(name: "English 英语", code: "en"),
    Lang(name: "日本語", code: "ja"),
    Lang(name: "한국어", code: "ko"),
]

// MARK: - 定位 pdf2zh 可执行文件
func findPdf2zh() -> String? {
    let home = NSHomeDirectory()
    let candidates = [
        "\(home)/.local/bin/pdf2zh",
        "/opt/homebrew/bin/pdf2zh",
        "/usr/local/bin/pdf2zh",
    ]
    for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
        return c
    }
    return nil
}

// MARK: - 翻译运行器
@MainActor
final class Runner: ObservableObject {
    @Published var inputURL: URL?
    @Published var srcLang: Lang = sourceLangs[0]
    @Published var dstLang: Lang = targetLangs[0]
    @Published var isRunning = false
    @Published var progress: Double = 0          // 0...1
    @Published var status: String = "选择一个 PDF 开始"
    @Published var dualURL: URL?                  // 中外对照
    @Published var monoURL: URL?                  // 纯译文
    @Published var logTail: String = ""
    @Published var done = false

    private var process: Process?

    var hasResult: Bool { dualURL != nil || monoURL != nil }

    func pick() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { setInput(url) }
    }

    func setInput(_ url: URL) {
        inputURL = url
        dualURL = nil; monoURL = nil; done = false
        progress = 0
        status = "已选择：\(url.lastPathComponent)"
    }

    func start() {
        guard let input = inputURL else { return }
        guard let bin = findPdf2zh() else {
            status = "❌ 找不到 pdf2zh，请先安装：uv tool install pdf2zh"
            return
        }
        let outDir = input.deletingLastPathComponent()
        let base = input.deletingPathExtension().lastPathComponent
        let dual = outDir.appendingPathComponent("\(base)-dual.pdf")
        let mono = outDir.appendingPathComponent("\(base)-mono.pdf")

        isRunning = true; done = false
        progress = 0
        dualURL = nil; monoURL = nil
        status = "正在翻译…"
        logTail = ""

        let task = Process()
        task.executableURL = URL(fileURLWithPath: bin)
        task.arguments = [
            input.path,
            "-s", "openai",
            "-li", srcLang.code,
            "-lo", dstLang.code,
            "-t", "4",
            "-o", outDir.path,
        ]
        var env = ProcessInfo.processInfo.environment
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONIOENCODING"] = "utf-8"
        task.environment = env

        let pipe = Pipe()
        task.standardError = pipe
        task.standardOutput = pipe
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            let pct = Self.lastPercent(in: chunk)
            Task { @MainActor in
                if let p = pct { self.progress = Double(p) / 100.0 }
                let trimmed = chunk.replacingOccurrences(of: "\r", with: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let last = trimmed.split(separator: "\n").last { self.logTail = String(last) }
            }
        }
        task.terminationHandler = { proc in
            Task { @MainActor in
                self.isRunning = false
                pipe.fileHandleForReading.readabilityHandler = nil
                if proc.terminationStatus == 0 {
                    self.progress = 1.0
                    self.status = "翻译完成"
                    self.done = true
                    let fm = FileManager.default
                    if fm.fileExists(atPath: dual.path) { self.dualURL = dual }
                    if fm.fileExists(atPath: mono.path) { self.monoURL = mono }
                } else {
                    self.status = "❌ 失败（退出码 \(proc.terminationStatus)）：\(self.logTail)"
                }
            }
        }
        do {
            try task.run(); self.process = task
        } catch {
            isRunning = false
            status = "❌ 启动失败：\(error.localizedDescription)"
        }
    }

    func cancel() {
        process?.terminate()
        status = "已取消"; isRunning = false
    }

    func open(_ url: URL?) {
        guard let url else { return }
        NSWorkspace.shared.open(url)
    }

    func reveal() {
        let url = dualURL ?? monoURL ?? inputURL?.deletingLastPathComponent()
        guard let url else { return }
        if url.hasDirectoryPath { NSWorkspace.shared.open(url) }
        else { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    nonisolated static func lastPercent(in text: String) -> Int? {
        var result: Int?
        let chars = Array(text)
        for (i, ch) in chars.enumerated() where ch == "%" {
            var j = i - 1, digits = ""
            while j >= 0, chars[j].isNumber { digits = String(chars[j]) + digits; j -= 1 }
            if let v = Int(digits) { result = v }
        }
        return result
    }
}

// MARK: - 视觉常量
private let accentGradient = LinearGradient(
    colors: [Color(red: 0.20, green: 0.45, blue: 0.95), Color(red: 0.10, green: 0.70, blue: 0.78)],
    startPoint: .topLeading, endPoint: .bottomTrailing)

// MARK: - 主界面
struct ContentView: View {
    @StateObject private var runner = Runner()
    @State private var dragOver = false

    var body: some View {
        VStack(spacing: 20) {
            header
            dropZone
            languageRow
            statusArea
            actionRow
        }
        .padding(26)
        .frame(width: 460)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // 顶部标题
    private var header: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(accentGradient)
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: "character.book.closed.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white))
                .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            VStack(alignment: .leading, spacing: 1) {
                Text("PDF 翻译器").font(.system(size: 19, weight: .bold))
                Text("保留排版的科学文档翻译").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    // 拖拽区
    private var dropZone: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(dragOver ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.06))
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.6, dash: [7]))
                .foregroundColor(dragOver ? .accentColor : .secondary.opacity(0.4))
            VStack(spacing: 10) {
                Image(systemName: runner.inputURL == nil ? "arrow.down.doc" : "doc.fill")
                    .font(.system(size: 36, weight: .light))
                    .foregroundStyle(runner.inputURL == nil ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(accentGradient))
                Text(runner.inputURL?.lastPathComponent ?? "拖入 PDF，或点击选择")
                    .font(.callout).fontWeight(runner.inputURL == nil ? .regular : .medium)
                    .foregroundColor(runner.inputURL == nil ? .secondary : .primary)
                    .lineLimit(1).truncationMode(.middle).padding(.horizontal, 24)
                if runner.inputURL == nil {
                    Text("支持 .pdf").font(.caption2).foregroundColor(.secondary.opacity(0.7))
                }
            }
        }
        .frame(height: 150)
        .contentShape(Rectangle())
        .onTapGesture { runner.pick() }
        .onDrop(of: [.fileURL], isTargeted: $dragOver) { providers in
            guard let p = providers.first else { return false }
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url, url.pathExtension.lowercased() == "pdf" {
                    Task { @MainActor in runner.setInput(url) }
                }
            }
            return true
        }
        .animation(.easeOut(duration: 0.15), value: dragOver)
    }

    // 语言选择
    private var languageRow: some View {
        HStack(spacing: 14) {
            langPicker(title: "源语言", selection: $runner.srcLang, options: sourceLangs)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.top, 16)
            langPicker(title: "目标语言", selection: $runner.dstLang, options: targetLangs)
        }
    }

    private func langPicker(title: String, selection: Binding<Lang>, options: [Lang]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundColor(.secondary)
            Picker("", selection: selection) {
                ForEach(options) { Text($0.name).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu)
            .frame(maxWidth: .infinity)
        }
    }

    // 状态 / 进度
    private var statusArea: some View {
        VStack(spacing: 6) {
            if runner.isRunning || (runner.progress > 0 && !runner.done) {
                ProgressView(value: runner.progress).tint(Color.accentColor)
            }
            HStack(spacing: 6) {
                if runner.done {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(.green)
                }
                Text(runner.status).font(.caption).foregroundColor(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer()
                if runner.isRunning {
                    Text("\(Int(runner.progress * 100))%")
                        .font(.caption.monospacedDigit()).foregroundColor(.secondary)
                }
            }
        }
        .frame(height: 30)
    }

    // 按钮区
    private var actionRow: some View {
        VStack(spacing: 12) {
            if runner.done && runner.hasResult {
                HStack(spacing: 10) {
                    if runner.dualURL != nil {
                        Button { runner.open(runner.dualURL) } label: {
                            Label("打开对照版", systemImage: "doc.on.doc")
                        }.buttonStyle(.borderedProminent)
                    }
                    if runner.monoURL != nil {
                        Button { runner.open(runner.monoURL) } label: {
                            Label("打开纯译文", systemImage: "doc.text")
                        }
                    }
                    Button { runner.reveal() } label: {
                        Label("Finder", systemImage: "folder")
                    }
                }
            }
            HStack {
                Spacer()
                if runner.isRunning {
                    Button("取消", role: .cancel) { runner.cancel() }
                } else {
                    Button {
                        runner.start()
                    } label: {
                        Text(runner.done ? "重新翻译" : "开始翻译")
                            .frame(minWidth: 90)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(runner.inputURL == nil)
                }
            }
        }
    }
}

@main
struct PDFTranslateApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
