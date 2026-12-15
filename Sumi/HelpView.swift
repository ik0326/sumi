import SwiftUI
import WebKit

/// Help › Sumi Help: the guide new libraries start with, whatever became of the note itself.
struct HelpView: View {
    static let windowID = "help"

    @AppStorage("fontSize") private var fontSize = 14.0
    @AppStorage("editorTheme") private var theme = "default"

    var body: some View {
        HelpPage(fontSize: fontSize, theme: theme)
            .modifier(ThemedPane(part: .editor))
    }
}

/// Shows the guide with the editor's preview.
private struct HelpPage: NSViewRepresentable {
    let fontSize: Double
    let theme: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(SumiSchemeHandler(attachments: { LibraryStore.localRoot.appendingPathComponent("attachments") }),
                                   forURLScheme: "sumi")
        config.userContentController.add(context.coordinator, name: "sumi")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.setValue(false, forKey: "drawsBackground")
        context.coordinator.editor.webView = web
        web.load(URLRequest(url: Coordinator.page))
        return web
    }

    func updateNSView(_ web: WKWebView, context: Context) {
        context.coordinator.options = ["vim": false, "fontSize": fontSize, "theme": theme, "readable": true,
                                       "lang": AppLanguage.isJapanese ? "ja" : "en", "customCSS": "#status { display: none; }"]
    }

    static func dismantleNSView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "sumi")
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        static let page = URL(string: "sumi://app/index.html")!

        let editor = EditorController()
        private var ready = false
        var options: [String: Any] = [:] {
            didSet { if ready { editor.call("setOptions", options) } }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let msg = message.body as? [String: Any], let type = msg["type"] as? String else { return }
            switch type {
            case "ready":
                ready = true
                editor.call("setOptions", options)
                editor.call("setMode", ["mode": ViewMode.preview.rawValue])
                editor.call("setNote", ["id": "help", "body": LibraryStore.guide, "readOnly": true])
            case "open":
                if let s = msg["url"] as? String, let url = URL(string: s),
                   ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") { NSWorkspace.shared.open(url) }
            case "clipboard":
                if let text = msg["text"] as? String {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
            default: break
            }
        }

        func webView(_ web: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(action.request.url == Self.page ? .allow : .cancel)
        }

        func webViewWebContentProcessDidTerminate(_ web: WKWebView) {
            ready = false
            web.load(URLRequest(url: Self.page))
        }
    }
}
