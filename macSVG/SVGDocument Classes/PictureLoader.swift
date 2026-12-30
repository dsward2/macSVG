//
//  PictureLoader.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import WebKit

/// Loads the pictures from the internet that the canvas shows. A server can refuse a picture for a moment, such as
/// Wikipedia after a few requests ("429 Too Many Requests"). WebKit then shows an icon for a missing picture until the
/// page is loaded again. This asks the server again instead.
@available(macOS, deprecated: 10.14, message: "Uses the page of a WebView")
@MainActor
@objc(MacSVGPictureLoader)
final class PictureLoader: NSObject {
    private static let maximumAttempts = 5
    private static let longestDelay: TimeInterval = 60

    private weak var webView: WebView?
    /// How often a picture was refused since it was last shown
    private var refusals: [URL: Int] = [:]
    private var waiting: Set<URL> = []
    /// The address in the page, for each address that a server has sent the request on to
    private var addressesInPage: [URL: URL] = [:]

    @objc(initWithWebView:)
    init(webView: WebView) {
        self.webView = webView
    }

    /// The canvas loads its page often. So a picture that is still fresh comes from the cache, and a server is not asked
    /// for it each time. Other files, such as those on this Mac, are always read again.
    @objc(requestForRequest:)
    static func request(for request: URLRequest) -> URLRequest {
        var result = request
        if isFromInternet(request.url) && request.httpMethod == "GET" {
            result.cachePolicy = .useProtocolCachePolicy
        } else {
            result.cachePolicy = .reloadIgnoringLocalCacheData
        }
        return result
    }

    @objc(willLoadURL:redirectResponse:)
    func willLoad(_ url: URL?, redirectResponse: URLResponse?) {
        guard let url, let from = redirectResponse?.url, from != url else { return }
        addressesInPage[url] = addressesInPage[from] ?? from
    }

    @objc(didReceiveResponse:)
    func didReceive(_ response: URLResponse) {
        guard let response = response as? HTTPURLResponse, let address = response.url,
              Self.isFromInternet(address) else { return }
        let url = addressesInPage[address] ?? address
        guard Self.isRefusalForNow(response.statusCode) else {
            refusals[url] = nil
            return
        }
        guard !waiting.contains(url) else { return }

        let attempt = refusals[url, default: 0] + 1
        guard attempt <= Self.maximumAttempts, let delay = Self.delay(after: response, attempt: attempt) else { return }
        refusals[url] = attempt
        waiting.insert(url)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.loadAgain(url)
        }
    }

    private func loadAgain(_ url: URL) {
        waiting.remove(url)
        // Without a refusal now, the picture has come with another page in the meantime
        guard refusals[url] != nil, let page = webView?.mainFrame?.domDocument else { return }
        CanvasStructure.loadImagesAgain(from: url, in: page)
    }

    static func isRefusalForNow(_ statusCode: Int) -> Bool {
        [408, 429, 500, 502, 503, 504].contains(statusCode)
    }

    /// The time that the server asks for, or else a longer one after each attempt. Nil if that is too long to wait.
    static func delay(after response: HTTPURLResponse, attempt: Int) -> TimeInterval? {
        let usual = pow(2, Double(attempt - 1))
        guard let text = response.value(forHTTPHeaderField: "Retry-After"),
              let seconds = TimeInterval(text.trimmingCharacters(in: .whitespaces)), seconds.isFinite else { return usual }
        return seconds > longestDelay ? nil : max(seconds, usual)
    }

    private static func isFromInternet(_ url: URL?) -> Bool {
        ["http", "https"].contains(url?.scheme?.lowercased() ?? "")
    }
}
