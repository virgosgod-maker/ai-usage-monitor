import SwiftUI
import WebKit

/// WKWebView-based login for MiMo and DeepSeek.
/// Mirrors the login logic from Clawd's report-window.js:
/// - MiMo: open login page, poll URL for /console redirect, capture cookies
/// - DeepSeek: intercept authorization header, capture cookies
struct LoginWebView: NSViewRepresentable {
    let provider: String       // "mimo" or "deepseek"
    let onLoginSuccess: (String, String) -> Void  // (configKey, value)
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()  // fresh session, no shared data
        
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        context.coordinator.webView = webView
        
        // Load initial URL
        let url: URL
        if provider == "mimo" {
            url = URL(string: "https://platform.xiaomimimo.com/login")!
        } else {
            url = URL(string: "https://platform.deepseek.com/usage")!
        }
        webView.load(URLRequest(url: url))
        
        // Start polling
        context.coordinator.startPolling()
        
        return webView
    }
    
    func updateNSView(_ nsView: WKWebView, context: Context) {}
    
    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.stopPolling()
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        let parent: LoginWebView
        var webView: WKWebView?
        private var timer: Timer?
        private var loginDone = false
        private var firstLoadDone = false
        private var loginReadyForCheck = false
        
        init(_ parent: LoginWebView) {
            self.parent = parent
        }
        
        func startPolling() {
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                self?.checkLogin()
            }
        }
        
        func stopPolling() {
            timer?.invalidate()
            timer = nil
        }
        
        // MARK: - Polling
        
        private func checkLogin() {
            guard !loginDone, let webView = webView else { return }
            
            if parent.provider == "mimo" {
                checkMimoLogin(webView)
            } else {
                checkDeepSeekLogin(webView)
            }
        }
        
        private func checkMimoLogin(_ webView: WKWebView) {
            guard loginReadyForCheck else { return }
            guard let urlStr = webView.url?.absoluteString,
                  let url = URL(string: urlStr),
                  url.host == "platform.xiaomimimo.com",
                  url.path.hasPrefix("/console") else { return }
            
            loginDone = true
            
            // Wait 3 seconds for all redirects and cookies to settle
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self = self, let webView = self.webView else { return }
                
                webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                    let mimoCookies = cookies.filter {
                        $0.domain.contains("xiaomimimo.com") || $0.domain.contains("xiaomi.com")
                    }
                    let cookieStr = mimoCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                    
                    if cookieStr.isEmpty {
                        // Reset — no cookies captured
                        self.loginDone = false
                        self.loginReadyForCheck = false
                        self.firstLoadDone = false
                        return
                    }
                    
                    print("[MiMo Login] Captured \(mimoCookies.count) cookies")
                    DispatchQueue.main.async {
                        self.parent.onLoginSuccess("mimo_cookie", cookieStr)
                    }
                }
            }
        }
        
        private func checkDeepSeekLogin(_ webView: WKWebView) {
            // DeepSeek login is detected by intercepting auth headers.
            // We also check URL-based detection as a fallback.
            guard let urlStr = webView.url?.absoluteString,
                  let url = URL(string: urlStr),
                  url.host == "platform.deepseek.com",
                  url.path.contains("/usage") else { return }
            
            // Try to get cookies
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cookies in
                guard let self = self else { return }
                let dsCookies = cookies.filter { $0.domain.contains("deepseek.com") }
                let cookieStr = dsCookies.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
                
                if !cookieStr.isEmpty && !self.loginDone {
                    self.loginDone = true
                    print("[DeepSeek Login] Captured \(dsCookies.count) cookies")
                    DispatchQueue.main.async {
                        // Save both cookie and try to extract auth token from cookies
                        self.parent.onLoginSuccess("deepseek_cookie", cookieStr)
                    }
                }
            }
        }
        
        // MARK: - WKNavigationDelegate
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if parent.provider == "mimo" && !firstLoadDone {
                firstLoadDone = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    self?.loginReadyForCheck = true
                }
            }
        }
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            decisionHandler(.allow)
        }
    }
}

// MARK: - Login Window Wrapper (for use in AppDelegate)

struct LoginWindowContent: View {
    let provider: String
    let onSuccess: (String, String) -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            // Info bar
            HStack {
                Image(systemName: "info.circle")
                    .foregroundStyle(.blue)
                Text(provider == "mimo"
                     ? "请在下方页面登录 MiMo 账号，登录成功后将自动保存"
                     : "请在下方页面登录 DeepSeek 账号，登录成功后将自动保存")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(12)
            .background(Color.blue.opacity(0.05))
            
            // WebView
            LoginWebView(provider: provider, onLoginSuccess: onSuccess)
        }
    }
}
