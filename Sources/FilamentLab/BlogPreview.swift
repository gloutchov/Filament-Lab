import SwiftUI
import WebKit
import FilamentLabPublishing

struct BlogPreview: NSViewRepresentable {
    let edition: BlogEdition

    func makeCoordinator() -> PreviewServer { PreviewServer() }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.setURLSchemeHandler(context.coordinator, forURLScheme: "filament-preview")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        let server = context.coordinator
        guard server.edition?.id != edition.id else { return }
        server.edition = edition
        view.load(URLRequest(url: PreviewServer.home, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    final class PreviewServer: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
        static let home = URL(string: "filament-preview://edition/index.html")!
        var edition: BlogEdition?
        private let reader = PreviewReader()
        private var pending: [ObjectIdentifier: Task<Void, Never>] = [:]

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url, let edition else {
                task.didFailWithError(URLError(.resourceUnavailable))
                return
            }
            let id = ObjectIdentifier(task)
            pending[id] = Task {
                defer { pending[id] = nil }
                let resource = await reader.resource(at: url, in: edition)
                guard !Task.isCancelled else { return }
                guard self.edition?.id == edition.id, let (bytes, type) = resource else {
                    task.didFailWithError(URLError(.resourceUnavailable))
                    return
                }
                task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: bytes.count,
                                            textEncodingName: type.hasPrefix("text/") ? "utf-8" : nil))
                task.didReceive(bytes)
                task.didFinish()
            }
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
            pending.removeValue(forKey: ObjectIdentifier(task))?.cancel()
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let allowed = action.targetFrame?.isMainFrame == true
                && action.request.url.map { edition?.allowsNavigation(to: $0) == true } == true
            decisionHandler(allowed ? .allow : .cancel)
        }
    }
}

private actor PreviewReader {
    func resource(at url: URL, in edition: BlogEdition) -> (Data, String)? {
        guard !Task.isCancelled else { return nil }
        return edition.resource(at: url)
    }
}
