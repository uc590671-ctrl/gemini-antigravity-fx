import AppKit

let args = CommandLine.arguments

if let idx = args.firstIndex(of: "--render-test"), idx + 1 < args.count {
    let outDir = args[idx + 1]
    FXOffscreenTester.renderContactSheets(outputDir: outDir)
    exit(0)
}

let silent = args.contains("--silent")
let bootHello = args.contains("--boot-hello")
var preview: FXMode? = nil
if let idx = args.firstIndex(of: "--preview"), idx + 1 < args.count {
    let v = args[idx + 1].lowercased()
    if v == "gemini" { preview = .gemini }
    else if v == "antigravity" || v == "ag" { preview = .antigravity }
    else if v == "chatgpt" || v == "gpt" { preview = .chatGPT }
    else if v == "hello" || v == "dede" { preview = .hello }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = FXAppDelegate(silentStart: silent, bootHello: bootHello, previewMode: preview)
    app.delegate = delegate
    app.run()
}
