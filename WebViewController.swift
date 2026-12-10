import UIKit
import WebKit
import AVFoundation

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, AVAudioPlayerDelegate {

    private let appURL = URL(string: "https://dancing-gelato-dc5ef6.netlify.app/")!
    private let bgColor = UIColor(red: 11/255, green: 11/255, blue: 11/255, alpha: 1)

    private var webView: WKWebView!
    private var popupContainer: UIView?
    private var popupWebView: WKWebView?

    private var nativePlayer: AVAudioPlayer?
    private var activeAudioToken: Int = 0
    private var activeTempURL: URL?

    private let offlineOverlay = UIView()
    private let offlineLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bgColor
        clearGoogleCookies()
        setupWebView()
        setupOfflineOverlay()
        loadApp()
    }

    private func clearGoogleCookies() {
        let store = WKWebsiteDataStore.default().httpCookieStore
        store.getAllCookies { cookies in
            for cookie in cookies {
                let domain = cookie.domain.lowercased()
                if domain.contains("google.com") || domain.contains("gstatic.com") {
                    store.delete(cookie, completionHandler: nil)
                }
            }
        }
    }

    private func setupWebView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        config.userContentController.add(self, name: "calnAudio")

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

    // MARK: - WKScriptMessageHandler (Native iOS AVAudioPlayer)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "calnAudio",
              let dict = message.body as? [String: Any],
              let action = dict["action"] as? String else { return }

        if action == "stop" {
            stopNativePlayer()
            return
        }

        if action == "play",
           let b64 = dict["base64"] as? String,
           let data = Data(base64Encoded: b64) {
            let rate = (dict["rate"] as? Double).map { Float($0) } ?? 1.0
            let token = (dict["token"] as? Int) ?? 0

            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)

            stopNativePlayer()
            do {
                let tmpURL = FileManager.default.temporaryDirectory
                    .appendingPathComponent("caln_tts_\(token).mp3")
                try data.write(to: tmpURL, options: .atomic)
                self.activeTempURL = tmpURL

                let player = try AVAudioPlayer(contentsOf: tmpURL)
                player.delegate = self
                player.enableRate = true
                player.rate = max(0.5, min(2.0, rate))
                player.volume = 1.0
                player.prepareToPlay()
                self.nativePlayer = player
                self.activeAudioToken = token
                player.play()
            } catch {
                notifyNativeAudioEnded(token: token)
            }
        }
    }

    private func stopNativePlayer() {
        nativePlayer?.stop()
        nativePlayer = nil
        if let oldURL = activeTempURL {
            try? FileManager.default.removeItem(at: oldURL)
            activeTempURL = nil
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let doneToken = activeAudioToken
        if let oldURL = activeTempURL {
            try? FileManager.default.removeItem(at: oldURL)
            activeTempURL = nil
        }
        notifyNativeAudioEnded(token: doneToken)
    }

    private func notifyNativeAudioEnded(token: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript(
                "window.__calnNativeAudioEnded && window.__calnNativeAudioEnded(\(token));",
                completionHandler: nil
            )
        }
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
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 25
        )
        webView.load(request)
    }

    @objc private func retryTapped() {
        (UIApplication.shared.delegate as? AppDelegate)?.configureAudioSession()
        loadApp()
    }

    @objc private func closePopupTapped() {
        dismissPopupWebView()
    }

    private func dismissPopupWebView() {
        popupWebView?.navigationDelegate = nil
        popupWebView?.uiDelegate = nil
        popupWebView?.removeFromSuperview()
        popupContainer?.removeFromSuperview()
        popupWebView = nil
        popupContainer = nil
        clearGoogleCookies()
    }

    private func notifyMainWebViewGoogleLoginVerified() {
        let js = """
        (function() {
            var cid = window._blarmaActiveChallengeId;
            if (!cid) {
                try {
                    var raw = localStorage.getItem('blarma:v4:pending_challenge');
                    if (raw) cid = JSON.parse(raw).challengeId;
                } catch (e) {}
            }
            if (cid) {
                window._blarmaActiveChallengeId = cid;
                try { localStorage.setItem('blarma:v4:verified_challenge_done', cid); } catch (e) {}
                try {
                    window.dispatchEvent(new StorageEvent('storage', {
                        key: 'blarma:v4:verified_challenge_done',
                        newValue: cid
                    }));
                } catch (e) {
                    var ev = document.createEvent('Event');
                    ev.initEvent('storage', false, false);
                    ev.key = 'blarma:v4:verified_challenge_done';
                    ev.newValue = cid;
                    window.dispatchEvent(ev);
                }
            }
        })();
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    // MARK: - WKNavigationDelegate

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        if let url = navigationAction.request.url,
           let host = url.host?.lowercased(),
           (host == "www.google.com" || host == "google.com"),
           url.path.lowercased() == "/robots.txt" {
            decisionHandler(.cancel)
            if webView == popupWebView {
                dismissPopupWebView()
                notifyMainWebViewGoogleLoginVerified()
            } else {
                loadApp()
            }
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView == self.webView {
            offlineOverlay.isHidden = true
            (UIApplication.shared.delegate as? AppDelegate)?.configureAudioSession()
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard webView == self.webView else { return }
        let nsError = error as NSError
        if nsError.code == NSURLErrorCancelled { return }
        offlineOverlay.isHidden = false
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        guard webView == self.webView else { return }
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
        dismissPopupWebView()

        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.backgroundColor = bgColor

        let header = UIView()
        header.translatesAutoresizingMaskIntoConstraints = false
        header.backgroundColor = UIColor(red: 17/255, green: 22/255, blue: 33/255, alpha: 1)

        let titleLabel = UILabel()
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = "Google ile Giriş"
        titleLabel.textColor = .white
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)

        let closeBtn = UIButton(type: .system)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        closeBtn.setTitle("Kapat", for: .normal)
        closeBtn.setTitleColor(UIColor(red: 147/255, green: 197/255, blue: 253/255, alpha: 1), for: .normal)
        closeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeBtn.addTarget(self, action: #selector(closePopupTapped), for: .touchUpInside)

        header.addSubview(titleLabel)
        header.addSubview(closeBtn)

        let child = WKWebView(frame: .zero, configuration: configuration)
        child.translatesAutoresizingMaskIntoConstraints = false
        child.navigationDelegate = self
        child.uiDelegate = self
        child.backgroundColor = .white

        container.addSubview(header)
        container.addSubview(child)
        view.addSubview(container)

        NSLayoutConstraint.activate([
            container.topAnchor.constraint(equalTo: view.topAnchor),
            container.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            header.topAnchor.constraint(equalTo: container.topAnchor),
            header.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            header.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            header.bottomAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor, constant: 46),

            titleLabel.centerXAnchor.constraint(equalTo: header.centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -12),

            closeBtn.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            closeBtn.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),

            child.topAnchor.constraint(equalTo: header.bottomAnchor),
            child.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])

        self.popupContainer = container
        self.popupWebView = child
        return child
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView == popupWebView {
            dismissPopupWebView()
        }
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
