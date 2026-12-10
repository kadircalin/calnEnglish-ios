import UIKit
import WebKit

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate {

    private let appURL = URL(string: "https://dancing-gelato-dc5ef6.netlify.app/")!
    private let bgColor = UIColor(red: 11/255, green: 11/255, blue: 11/255, alpha: 1)

    private var webView: WKWebView!
    private let offlineOverlay = UIView()
    private let offlineLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bgColor
        setupWebView()
        setupOfflineOverlay()
        loadApp()
    }

    private func setupWebView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        // Prevent WebKit's navigator.audioSession from overriding our native
        // AVAudioSession(.playback, options: [.mixWithOthers]) and triggering
        // the Dynamic Island media pill.
        let nativeBridgeJS = """
        (function() {
            window.__CALN_NATIVE_IOS__ = true;
            try {
                if ('audioSession' in navigator) {
                    var fakeSession = {
                        _type: 'ambient',
                        get type() { return this._type; },
                        set type(v) { this._type = v; }
                    };
                    Object.defineProperty(navigator, 'audioSession', {
                        get: function() { return fakeSession; },
                        configurable: true
                    });
                }
            } catch (e) {}
        })();
        """
        let userScript = WKUserScript(
            source: nativeBridgeJS,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(userScript)

        webView = WKWebView(frame: .zero, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.isOpaque = false
        webView.backgroundColor = bgColor
        webView.scrollView.backgroundColor = bgColor
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.allowsBackForwardNavigationGestures = false

        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    private func setupOfflineOverlay() {
        offlineOverlay.translatesAutoresizingMaskIntoConstraints = false
        offlineOverlay.backgroundColor = bgColor
        offlineOverlay.isHidden = true

        offlineLabel.translatesAutoresizingMaskIntoConstraints = false
        offlineLabel.text = "İnternet bağlantısı kurulamadı.\nBağlantını kontrol edip tekrar dene."
        offlineLabel.textColor = .white
        offlineLabel.font = .systemFont(ofSize: 16, weight: .medium)
        offlineLabel.textAlignment = .center
        offlineLabel.numberOfLines = 0

        retryButton.translatesAutoresizingMaskIntoConstraints = false
        retryButton.setTitle("Tekrar Dene", for: .normal)
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        retryButton.backgroundColor = UIColor(red: 14/255, green: 112/255, blue: 229/255, alpha: 1)
        retryButton.layer.cornerRadius = 12
        retryButton.contentEdgeInsets = UIEdgeInsets(top: 12, left: 28, bottom: 12, right: 28)
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        offlineOverlay.addSubview(offlineLabel)
        offlineOverlay.addSubview(retryButton)
        view.addSubview(offlineOverlay)

        NSLayoutConstraint.activate([
            offlineOverlay.topAnchor.constraint(equalTo: view.topAnchor),
            offlineOverlay.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            offlineOverlay.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            offlineOverlay.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            offlineLabel.centerXAnchor.constraint(equalTo: offlineOverlay.centerXAnchor),
            offlineLabel.centerYAnchor.constraint(equalTo: offlineOverlay.centerYAnchor, constant: -28),
            offlineLabel.leadingAnchor.constraint(greaterThanOrEqualTo: offlineOverlay.leadingAnchor, constant: 24),
            offlineLabel.trailingAnchor.constraint(lessThanOrEqualTo: offlineOverlay.trailingAnchor, constant: -24),

            retryButton.topAnchor.constraint(equalTo: offlineLabel.bottomAnchor, constant: 20),
            retryButton.centerXAnchor.constraint(equalTo: offlineOverlay.centerXAnchor),
        ])
    }

    private func loadApp() {
        offlineOverlay.isHidden = true
        let request = URLRequest(
            url: appURL,
            cachePolicy: .useProtocolCachePolicy,
            timeoutInterval: 25
        )
        webView.load(request)
    }

    @objc private func retryTapped() {
        (UIApplication.shared.delegate as? AppDelegate)?.configureAudioSession()
        loadApp()
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        offlineOverlay.isHidden = true
        (UIApplication.shared.delegate as? AppDelegate)?.configureAudioSession()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        offlineOverlay.isHidden = false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        offlineOverlay.isHidden = false
    }

    // MARK: - WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        let alert = UIAlertController(title: "calnEnglish", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        let alert = UIAlertController(title: "calnEnglish", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "İptal", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Onayla", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }
}
