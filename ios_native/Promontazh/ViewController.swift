import UIKit
import WebKit
import UniformTypeIdentifiers

/// Offline custom URL scheme handler (`promontazh://app/...`) serving bundled encrypted WebApp assets
/// with persistent IndexedDB/localStorage and full CORS access to Amvera Cloud API.
final class PromontazhSchemeHandler: NSObject, WKURLSchemeHandler {
    private let mimeMap: [String: String] = [
        "html": "text/html; charset=utf-8",
        "css": "text/css; charset=utf-8",
        "js": "application/javascript; charset=utf-8",
        "webmanifest": "application/manifest+json; charset=utf-8",
        "json": "application/json; charset=utf-8",
        "png": "image/png",
        "ico": "image/x-icon"
    ]

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        var relPath = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if relPath.isEmpty { relPath = "index.html" }
        let safeName = (relPath as NSString).lastPathComponent

        guard let webDir = Bundle.main.resourceURL?.appendingPathComponent("WebApp"),
              let data = try? Data(contentsOf: webDir.appendingPathComponent(safeName)) else {
            urlSchemeTask.didFailWithError(URLError(.fileDoesNotExist))
            return
        }

        let ext = (safeName as NSString).pathExtension.lowercased()
        let mime = mimeMap[ext] ?? "application/octet-stream"
        let headers: [String: String] = [
            "Content-Type": mime,
            "Content-Length": "\(data.count)",
            "Access-Control-Allow-Origin": "*"
        ]
        if let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) {
            urlSchemeTask.didReceive(resp)
            urlSchemeTask.didReceive(data)
            urlSchemeTask.didFinish()
        } else {
            urlSchemeTask.didFailWithError(URLError(.cannotParseResponse))
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}
}

final class ViewController: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {
    private var webView: WKWebView!

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        let bg = UIColor(red: 11.0/255.0, green: 17.0/255.0, blue: 32.0/255.0, alpha: 1.0)
        view.backgroundColor = bg

        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.allowsInlineMediaPlayback = true
        cfg.preferences.javaScriptCanOpenWindowsAutomatically = true
        cfg.setURLSchemeHandler(PromontazhSchemeHandler(), forURLScheme: "promontazh")
        cfg.userContentController.add(self, name: "iosFileBridge")

        webView = WKWebView(frame: .zero, configuration: cfg)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.isOpaque = false
        webView.backgroundColor = bg
        webView.scrollView.backgroundColor = bg
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.navigationDelegate = self
        webView.uiDelegate = self

        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        if let startUrl = URL(string: "promontazh://app/index.html") {
            webView.load(URLRequest(url: startUrl))
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "iosFileBridge",
              let body = message.body as? [String: Any] else { return }

        let action = (body["action"] as? String) ?? "saveFile"
        if action == "openUrl",
           let urlStr = body["url"] as? String,
           let extUrl = URL(string: urlStr) {
            UIApplication.shared.open(extUrl, options: [:], completionHandler: nil)
            return
        }

        guard let rawName = body["filename"] as? String,
              let b64 = body["base64"] as? String,
              let fileData = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) else { return }

        let cleanName = (rawName as NSString).lastPathComponent.isEmpty ? "Promontazh_Export.pdf" : (rawName as NSString).lastPathComponent
        let dstUrl = FileManager.default.temporaryDirectory.appendingPathComponent(cleanName)
        do {
            try fileData.write(to: dstUrl, options: .atomic)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let vc = UIActivityViewController(activityItems: [dstUrl], applicationActivities: nil)
                if let pop = vc.popoverPresentationController {
                    pop.sourceView = self.view
                    pop.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 1, height: 1)
                }
                self.present(vc, animated: true)
            }
        } catch {}
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = (url.scheme ?? "").lowercased()
        let host = (url.host ?? "").lowercased()
        let full = url.absoluteString.lowercased()

        // Open SBP banking deep links & YooKassa checkout externally in Safari / Bank App without closing 2D/3D CAD!
        if scheme != "promontazh" && scheme != "about" && scheme != "blob" && scheme != "data" {
            if scheme != "http" && scheme != "https" {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
                return
            }
            if host.contains("yoomoney.ru") || host.contains("yookassa.ru") || full.contains("/pay?hwid=") || navigationAction.targetFrame == nil {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let ac = UIAlertController(title: "ПРОмонтаж", message: message, preferredStyle: .alert)
        ac.addAction(UIAlertAction(title: "ОК", style: .default) { _ in completionHandler() })
        present(ac, animated: true)
    }
}
