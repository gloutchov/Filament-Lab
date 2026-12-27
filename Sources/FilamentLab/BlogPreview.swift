import SwiftUI
import WebKit
import UniformTypeIdentifiers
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
        guard server.edition?.fingerprint != edition.fingerprint else { return }
        server.edition = edition
        view.load(URLRequest(url: PreviewServer.home, cachePolicy: .reloadIgnoringLocalCacheData))
    }

    final class PreviewServer: NSObject, WKURLSchemeHandler, WKNavigationDelegate {
        static let home = URL(string: "filament-preview://edition/index.html")!
        var edition: BlogEdition?

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            guard let url = task.request.url, let (bytes, type) = edition?.resource(at: url) else {
                task.didFailWithError(URLError(.resourceUnavailable))
                return
            }
            task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: bytes.count,
                                        textEncodingName: type.hasPrefix("text/") ? "utf-8" : nil))
            task.didReceive(bytes)
            task.didFinish()
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let allowed = action.targetFrame?.isMainFrame == true
                && action.request.url.map { edition?.allowsNavigation(to: $0) == true } == true
            decisionHandler(allowed ? .allow : .cancel)
        }
    }
}

struct BlogSiteFile: FileDocument {
    static var readableContentTypes: [UTType] { [.folder] }
    let edition: BlogEdition

    init(edition: BlogEdition) { self.edition = edition }

    init(configuration: ReadConfiguration) throws { throw BlogError.stale }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(directoryWithFileWrappers: edition.files.mapValues { FileWrapper(regularFileWithContents: $0) })
    }
}
