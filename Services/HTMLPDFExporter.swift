import Foundation
import WebKit

/// Renders one self-contained HTML document to PDF through WebKit, so every
/// HTML report uses the same page setup and the same navigation wait.
@MainActor
enum HTMLPDFExporter {
    static func pdf(html: String) async throws -> Data {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 794, height: 1123))
        let waiter = NavigationWaiter()
        webView.navigationDelegate = waiter
        async let loaded: Void = waiter.wait()
        webView.loadHTMLString(html, baseURL: nil)
        try await loaded
        return try await webView.pdf()
    }
}

@MainActor
private final class NavigationWaiter: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Error>?

    func wait() async throws {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        continuation?.resume()
        continuation = nil
    }

    func webView(
        _ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error
    ) {
        continuation?.resume(throwing: error)
        continuation = nil
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        continuation?.resume(throwing: error)
        continuation = nil
    }
}
