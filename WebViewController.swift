import UIKit
import WebKit
import AVFoundation

final class WebViewController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, AVAudioPlayerDelegate {

    private let appURL = URL(string: "https://cheerful-taiyaki-f17374.netlify.app/")!
    private let bgColor = UIColor(red: 11/255, green: 11/255, blue: 11/255, alpha: 1)

    private var webView: WKWebView!
    private var popupWebView: WKWebView?
    private var popupContainer: UIViewController?

    private var audioPlayer: AVAudioPlayer?
    private var activeAudioToken: Int = 0
    private var activeAudioTempURL: URL?

    private let offlineOverlay = UIView()
    private let offlineLabel = UILabel()
    private let retryButton = UIButton(type: .system)

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return .lightContent
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bgColor
        activatePlaybackAudioSession()
        setupWebView()
        setupOfflineOverlay()
        clearGoogleCookies { [weak self] in
            self?.loadApp()
        }
    }

    private func activatePlaybackAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            try? session.setCategory(.playback)
            try? session.setActive(true)
        }
    }

    private func setupWebView() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        config.userContentController.add(self, name: "calnAudio")

        let nativeBridgeJS = """
        (function() {
            window.__CALN_NATIVE_IOS__ = true;
            try {
                if ('audioSession' in navigator) {
                    var fakeSession = {
                        _type: 'playback',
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
        let cacheTypes: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
        WKWebsiteDataStore.default().removeData(ofTypes: cacheTypes, modifiedSince: .distantPast) { [weak self] in
            guard let self = self else { return }
            let request = URLRequest(
                url: self.appURL,
                cachePolicy: .reloadIgnoringLocalCacheData,
                timeoutInterval: 25
            )
            self.webView.load(request)
        }
    }

    @objc private func retryTapped() {
        activatePlaybackAudioSession()
        loadApp()
    }

    // MARK: - Native AVAudioPlayer Bridge (Bypasses iPhone Silent Switch 100%)

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "calnAudio", let body = message.body as? [String: Any] else { return }
        let action = body["action"] as? String ?? ""

        if action == "stop" {
            stopNativeAudio()
            return
        }

        if action == "play" {
            guard let b64 = body["base64"] as? String,
                  let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
                  data.count >= 200 else {
                if let tok = body["token"] as? Int {
                    notifyAudioEnded(token: tok)
                }
                return
            }
            let rate = (body["rate"] as? Double) ?? 1.0
            let token = (body["token"] as? Int) ?? 0
            playNativeAudio(data: data, rate: Float(rate), token: token)
        }
    }

    private func stopNativeAudio() {
        audioPlayer?.stop()
        audioPlayer?.delegate = nil
        audioPlayer = nil
        if let oldURL = activeAudioTempURL {
            try? FileManager.default.removeItem(at: oldURL)
            activeAudioTempURL = nil
        }
    }

    private func playNativeAudio(data: Data, rate: Float, token: Int) {
        stopNativeAudio()
        activeAudioToken = token
        activatePlaybackAudioSession()

        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("caln_tts_\(token).mp3")
        do {
            try data.write(to: tmpURL, options: .atomic)
            activeAudioTempURL = tmpURL
            let player = try AVAudioPlayer(contentsOf: tmpURL)
            player.delegate = self
            player.enableRate = true
            player.rate = max(0.5, min(2.0, rate))
            player.volume = 1.0
            player.prepareToPlay()
            audioPlayer = player
            if !player.play() {
                notifyAudioEnded(token: token)
            }
        } catch {
            notifyAudioEnded(token: token)
        }
    }

    private func notifyAudioEnded(token: Int) {
        DispatchQueue.main.async { [weak self] in
            self?.webView?.evaluateJavaScript("if (window.__calnNativeAudioEnded) { window.__calnNativeAudioEnded(\(token)); }", completionHandler: nil)
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let tok = activeAudioToken
        if let oldURL = activeAudioTempURL {
            try? FileManager.default.removeItem(at: oldURL)
            activeAudioTempURL = nil
        }
        notifyAudioEnded(token: tok)
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let tok = activeAudioToken
        notifyAudioEnded(token: tok)
    }

    // MARK: - Google Login Cookie Reset & Popup Verification

    private func clearGoogleCookies(completion: (() -> Void)? = nil) {
        let store = WKWebsiteDataStore.default().httpCookieStore
        store.getAllCookies { cookies in
            let googleCookies = cookies.filter {
                $0.domain.lowercased().contains("google.com") ||
                $0.domain.lowercased().contains("gstatic.com") ||
                $0.domain.lowercased().contains("youtube.com")
            }
            let group = DispatchGroup()
            for cookie in googleCookies {
                group.enter()
                store.delete(cookie) { group.leave() }
            }
            group.notify(queue: .main) {
                completion?()
            }
        }
    }

    private func isGoogleRobotsVerificationURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        let isGoogleRootHost = (host == "www.google.com" || host == "google.com")
        return isGoogleRootHost && url.path == "/robots.txt"
    }

    private func completeGooglePopupVerification() {
        let js = """
        (function() {
            try {
                var cid = window._blarmaActiveChallengeId || '';
                if (!cid) {
                    var raw = localStorage.getItem('blarma:v4:pending_challenge') || '';
                    try { cid = (JSON.parse(raw) || {}).challengeId || raw; } catch (e) { cid = raw; }
                }
                if (cid) {
                    localStorage.setItem('blarma:v4:verified_challenge_done', cid);
                }
                if (typeof completeVerifiedGoogleLogin === 'function') {
                    completeVerifiedGoogleLogin();
                } else if (cid) {
                    window.dispatchEvent(new StorageEvent('storage', {
                        key: 'blarma:v4:verified_challenge_done',
                        newValue: cid
                    }));
                }
            } catch (e) {}
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] _, _ in
            self?.dismissPopup()
        }
    }

    @objc private func dismissPopup() {
        popupWebView?.navigationDelegate = nil
        popupWebView?.uiDelegate = nil
        popupWebView = nil
        popupContainer?.dismiss(animated: true, completion: nil)
        popupContainer = nil
        clearGoogleCookies()
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if webView == popupWebView, let url = navigationAction.request.url {
            if isGoogleRobotsVerificationURL(url) {
                decisionHandler(.cancel)
                completeGooglePopupVerification()
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if webView == popupWebView, let url = webView.url, isGoogleRobotsVerificationURL(url) {
            completeGooglePopupVerification()
            return
        }
        if webView == self.webView {
            offlineOverlay.isHidden = true
            activatePlaybackAudioSession()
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
        let popup = WKWebView(frame: .zero, configuration: configuration)
        popup.translatesAutoresizingMaskIntoConstraints = false
        popup.navigationDelegate = self
        popup.uiDelegate = self

        let vc = UIViewController()
        vc.view.backgroundColor = bgColor

        let topBar = UIView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.backgroundColor = UIColor(red: 20/255, green: 20/255, blue: 24/255, alpha: 1)

        let titleLbl = UILabel()
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        titleLbl.text = "Google ile Doğrula"
        titleLbl.textColor = .white
        titleLbl.font = .systemFont(ofSize: 16, weight: .semibold)

        let closeBtn = UIButton(type: .system)
        closeBtn.translatesAutoresizingMaskIntoConstraints = false
        closeBtn.setTitle("Kapat", for: .normal)
        closeBtn.setTitleColor(UIColor(red: 96/255, green: 165/255, blue: 250/255, alpha: 1), for: .normal)
        closeBtn.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        closeBtn.addTarget(self, action: #selector(dismissPopup), for: .touchUpInside)

        topBar.addSubview(titleLbl)
        topBar.addSubview(closeBtn)
        vc.view.addSubview(topBar)
        vc.view.addSubview(popup)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: vc.view.safeAreaLayoutGuide.topAnchor),
            topBar.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 48),

            titleLbl.centerXAnchor.constraint(equalTo: topBar.centerXAnchor),
            titleLbl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            closeBtn.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -16),
            closeBtn.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            popup.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            popup.leadingAnchor.constraint(equalTo: vc.view.leadingAnchor),
            popup.trailingAnchor.constraint(equalTo: vc.view.trailingAnchor),
            popup.bottomAnchor.constraint(equalTo: vc.view.bottomAnchor),
        ])

        self.popupWebView = popup
        self.popupContainer = vc
        vc.modalPresentationStyle = .pageSheet
        present(vc, animated: true, completion: nil)

        if let url = navigationAction.request.url {
            popup.load(URLRequest(url: url))
        }
        return popup
    }

    func webViewDidClose(_ webView: WKWebView) {
        if webView == popupWebView {
            dismissPopup()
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
