import SwiftUI
import UIKit
import WebKit

struct ZlibWebView: UIViewRepresentable {
    let url: URL
    let setupToken: String
    let downloadsDirectory: URL
    let onDownloadFinished: (URL) -> Void
    let onDownloadFailed: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.userContentController.addUserScript(
            WKUserScript(
                source: Self.bootstrapScript(token: setupToken),
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = false
        webView.scrollView.keyboardDismissMode = .interactive
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        context.coordinator.webView = webView
        context.coordinator.load(url)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    /// Injected before the React bundle runs. The app's first-run screen reads
    /// these values instead of asking the user to find a token in console logs.
    static func bootstrapScript(token: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [token], options: [])
        let encoded = String(data: data, encoding: .utf8)!
        let literal = String(encoded.dropFirst().dropLast())
        return "window.__ZLIB_IOS__ = true; window.__ZLIB_SETUP_TOKEN__ = \(literal);"
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
        var parent: ZlibWebView
        weak var webView: WKWebView?
        private var destinations: [ObjectIdentifier: URL] = [:]

        init(_ parent: ZlibWebView) {
            self.parent = parent
        }

        func load(_ url: URL) {
            guard let webView else { return }
            if webView.url == nil {
                webView.load(URLRequest(url: url))
            }
        }

        // MARK: WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            if navigationAction.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            guard let target = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = target.scheme?.lowercased() ?? ""
            // Only the embedded loopback app may own the main frame. Besides
            // keeping navigation local, this prevents the setup-token user
            // script from being injected into an external page in this view.
            if navigationAction.targetFrame?.isMainFrame == true, !isLocal(target) {
                if scheme == "http" || scheme == "https" || scheme == "mailto" || scheme == "tel" {
                    UIApplication.shared.open(target, options: [:], completionHandler: nil)
                }
                decisionHandler(.cancel)
                return
            }
            guard navigationAction.targetFrame == nil else {
                decisionHandler(.allow)
                return
            }
            if scheme == "blob" {
                decisionHandler(.download)
                return
            }
            openOrLoad(target, in: webView)
            decisionHandler(.cancel)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void
        ) {
            guard navigationResponse.isForMainFrame else {
                decisionHandler(.allow)
                return
            }
            if !navigationResponse.canShowMIMEType {
                decisionHandler(.download)
                return
            }
            if let http = navigationResponse.response as? HTTPURLResponse,
               let disposition = http.value(forHTTPHeaderField: "Content-Disposition"),
               disposition.lowercased().contains("attachment") {
                decisionHandler(.download)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = self
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }

        // MARK: WKUIDelegate

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let target = navigationAction.request.url {
                openOrLoad(target, in: webView)
            }
            return nil
        }

        private func isLocal(_ target: URL) -> Bool {
            let scheme = target.scheme?.lowercased() ?? ""
            return (scheme == "http" || scheme == "https")
                && target.host == parent.url.host
                && target.port == parent.url.port
        }

        private func openOrLoad(_ target: URL, in webView: WKWebView) {
            let scheme = target.scheme?.lowercased() ?? ""
            if isLocal(target) {
                // The embedded server only listens inside this app, so a
                // "new tab" for a local URL has to reuse this web view.
                webView.load(URLRequest(url: target))
            } else if scheme == "http" || scheme == "https" || scheme == "mailto" || scheme == "tel" {
                UIApplication.shared.open(target, options: [:], completionHandler: nil)
            }
        }

        // MARK: WKDownloadDelegate

        func download(
            _ download: WKDownload,
            decideDestinationUsing response: URLResponse,
            suggestedFilename: String,
            completionHandler: @escaping (URL?) -> Void
        ) {
            let fm = FileManager.default
            do {
                try fm.createDirectory(
                    at: parent.downloadsDirectory,
                    withIntermediateDirectories: true,
                    attributes: nil
                )
            } catch {
                completionHandler(nil)
                return
            }
            let destination = uniqueDestination(for: suggestedFilename)
            destinations[ObjectIdentifier(download)] = destination
            completionHandler(destination)
        }

        func downloadDidFinish(_ download: WKDownload) {
            let key = ObjectIdentifier(download)
            guard let destination = destinations.removeValue(forKey: key) else { return }
            let callback = parent.onDownloadFinished
            DispatchQueue.main.async {
                callback(destination)
            }
        }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
            destinations.removeValue(forKey: ObjectIdentifier(download))
            let callback = parent.onDownloadFailed
            let message = error.localizedDescription
            DispatchQueue.main.async {
                callback(message)
            }
        }

        private func uniqueDestination(for suggestedFilename: String) -> URL {
            let fm = FileManager.default
            let raw = suggestedFilename.isEmpty ? "download" : suggestedFilename
            var name = (raw as NSString).lastPathComponent
            if name.isEmpty || name == "." || name == ".." {
                name = "download"
            }
            let directory = parent.downloadsDirectory
            var candidate = directory.appendingPathComponent(name)
            if !fm.fileExists(atPath: candidate.path) {
                return candidate
            }
            let ext = (name as NSString).pathExtension
            let base = (name as NSString).deletingPathExtension
            var index = 2
            while fm.fileExists(atPath: candidate.path) {
                let next = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
                candidate = directory.appendingPathComponent(next)
                index += 1
            }
            return candidate
        }
    }
}
