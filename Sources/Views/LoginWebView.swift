import SwiftUI
import WebKit

/// WKWebView-based login for MiMo and DeepSeek.
/// Uses persistent .default() data store to extend cookie lifetime.
/// After login, injects JS to extract Bearer Token from localStorage/sessionStorage/Cookies.
struct LoginWebView: NSViewRepresentable {
    let provider: String       // "mimo" or "deepseek"
    let onLoginSuccess: (String, String) -> Void  // (configKey, value) — cookie
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Solution 2: use persistent default store so cookies survive app restarts
        config.websiteDataStore = .default()
        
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
                    
                    DispatchQueue.main.async {
                        self.parent.onLoginSuccess("mimo_cookie", cookieStr)
                    }
                    
                    // Solution 1: try extracting Bearer token from JS context
                    self.extractAuthToken(from: webView, provider: "mimo")
                }
            }
        }
        
        private func checkDeepSeekLogin(_ webView: WKWebView) {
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
                    DispatchQueue.main.async {
                        self.parent.onLoginSuccess("deepseek_cookie", cookieStr)
                    }
                    
                    // Solution 1: try extracting Bearer token from JS context
                    self.extractAuthToken(from: webView, provider: "deepseek")
                }
            }
        }
        
        // MARK: - Solution 1: Extract Bearer Token via JS injection
        
        /// Injects JavaScript to extract auth tokens from localStorage, sessionStorage,
        /// and cookies. Saves the extracted token to ConfigManager for use as Bearer auth.
        private func extractAuthToken(from webView: WKWebView, provider: String) {
            let js = """
            (function() {
                // Check localStorage and sessionStorage for token-like values
                var keys = ['token', 'auth_token', 'access_token', 'jwt', 'accessToken',
                            'authorization', 'ds_token', 'ds_auth', 'authToken',
                            'user_token', 'api_token', 'bearer', 'session_token',
                            'deepseek_token', 'ds_token_id', 'currentToken'];
                var stores = [localStorage, sessionStorage];
                for (var s = 0; s < stores.length; s++) {
                    for (var i = 0; i < keys.length; i++) {
                        var v = stores[s].getItem(keys[i]);
                        if (v && v.length > 20) return v;
                    }
                    // Also scan all items in this store
                    for (var j = 0; j < stores[s].length; j++) {
                        var k = stores[s].key(j);
                        var val = stores[s].getItem(k);
                        if (val && val.length > 50 && (k.toLowerCase().includes('token') || k.toLowerCase().includes('auth') || k.toLowerCase().includes('jwt'))) {
                            return val;
                        }
                    }
                }
                return '';
            })();
            """
            
            webView.evaluateJavaScript(js) { result, error in
                guard error == nil, let token = result as? String, !token.isEmpty else {
                    // JS extraction failed — try cookie-based extraction
                    self.extractTokenFromCookies(webView: webView, provider: provider)
                    return
                }
                
                let configKey = provider == "deepseek" ? "deepseek_auth_token" : "mimo_auth_token"
                ConfigManager.shared.updateKey(configKey, value: token)
                NSLog("[LoginWebView] Extracted \(provider) Bearer token from JS (length=\(token.count))")
            }
        }
        
        /// Fallback: scan cookies for JWT patterns (starts with "eyJ", contains dots).
        private func extractTokenFromCookies(webView: WKWebView, provider: String) {
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let domainFilter = provider == "deepseek" ? "deepseek.com" : "xiaomimimo.com"
                let jwtCookies = cookies.filter {
                    $0.domain.contains(domainFilter) && $0.value.count > 50 &&
                    ($0.value.hasPrefix("eyJ") || $0.value.contains("."))
                }
                
                // Sort by value length (longest is most likely the real token)
                if let best = jwtCookies.sorted(by: { $0.value.count > $1.value.count }).first {
                    let configKey = provider == "deepseek" ? "deepseek_auth_token" : "mimo_auth_token"
                    ConfigManager.shared.updateKey(configKey, value: best.value)
                    NSLog("[LoginWebView] Extracted \(provider) Bearer token from cookie '\(best.name)' (length=\(best.value.count))")
                } else {
                    NSLog("[LoginWebView] No Bearer token found for \(provider) via cookies")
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
