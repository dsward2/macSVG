//
//  ContentPermission.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import CryptoKit
import Foundation

/// What does not run or load in a document that others can change, until the person allows it.
@objc(MacSVGSwitchedOffContent)
final class SwitchedOffContent: NSObject {
    /// Of the code inside the document, as a content security policy has them
    let codeHashes: Set<String>
    /// Part of the code is in attributes, such as `onclick`
    let hasHandlers: Bool
    /// Scripts that are loaded from somewhere, as they are written in the document
    let scriptLinks: Set<String>
    /// What can be allowed to load, scripts included. Exact addresses, as WebKit asks for them.
    let addresses: Set<String>
    let scriptAddresses: Set<String>
    /// Links that can never be allowed, such as video, frames, or an address with a password
    let hasOtherLinks: Bool

    @objc var hasScripts: Bool { !codeHashes.isEmpty || !scriptLinks.isEmpty }
    @objc var canBeAllowed: Bool { hasScripts || !addresses.isEmpty }

    @objc(initWithXMLDocument:)
    init(_ document: XMLDocument) {
        var hashes: Set<String> = [], scriptLinks: Set<String> = [], addresses: Set<String> = [], scriptAddresses: Set<String> = []
        var hasOtherLinks = false, hasHandlers = false

        func addLink(_ text: String, of element: String) {
            let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if element == "script" { scriptLinks.insert(text) }
            if let address = Self.address(text), Self.loadingElements.contains(element) {
                addresses.insert(address)
                if element == "script" { scriptAddresses.insert(address) }
            } else if Self.isInternetLink(text) || (element == "script" && !text.hasPrefix("#")) {
                hasOtherLinks = true
            }
        }
        func addLinks(inStyle css: String) {
            guard css.contains("//") else { return }    // quick, for thousands of url(#gradient)
            for match in css.matches(of: #/(?:url\(\s*['"]?|@import\s+['"])\s*([^'"()\s]+)/#.ignoresCase()) {
                let text = String(match.output.1)
                if let address = Self.address(text) { addresses.insert(address) } else if Self.isInternetLink(text) { hasOtherLinks = true }
            }
        }

        // Not with XPath, which takes a second for a large document
        var elements = [document.rootElement()].compactMap { $0 }
        while let element = elements.popLast() {
            let name = element.localName ?? ""
            if name == "script", let code = element.stringValue, !code.isEmpty { hashes.insert(Self.hash(of: code)) }
            if name == "style" { addLinks(inStyle: element.stringValue ?? "") }
            for attribute in element.attributes ?? [] {
                let attributeName = attribute.localName ?? "", value = attribute.stringValue ?? ""
                if attributeName.hasPrefix("on") {
                    hasHandlers = true
                    hashes.insert(Self.hash(of: value))
                } else if attributeName == "href" || attributeName == "src" {
                    // Links to other pages are not counted: the canvas does not follow them in any document
                    if name != "a" { addLink(value, of: name) }
                } else {
                    addLinks(inStyle: value)
                }
            }
            for child in element.children ?? [] {
                if let child = child as? XMLElement { elements.append(child) }
            }
        }
        // Google's font style sheets lead to font files on a second host
        if addresses.contains(where: { $0.hasPrefix("https://fonts.googleapis.com/") }) { addresses.insert(Self.googleFontFiles) }

        codeHashes = hashes
        self.hasHandlers = hasHandlers
        self.scriptLinks = scriptLinks
        self.addresses = addresses
        self.scriptAddresses = scriptAddresses
        self.hasOtherLinks = hasOtherLinks
    }

    /// Everything that starts with this
    static let googleFontFiles = "https://fonts.gstatic.com/s/"

    /// Video and sound are missing here: macOS loads them without asking macSVG about each address.
    private static let loadingElements: Set = ["script", "image", "feImage", "img", "input", "link"]

    static func hash(of code: String) -> String {
        "'sha256-" + Data(SHA256.hash(data: Data(code.utf8))).base64EncodedString() + "'"
    }

    private static func isInternetLink(_ text: String) -> Bool {
        text.starts(with: #/(https?:)?\/\//#.ignoresCase())
    }

    /// The address without its fragment, which is not sent. nil if it is not a plain internet address.
    static func address(_ text: String) -> String? {
        guard let url = URL(string: text), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // As WebKit writes it: a lowercase host, and a path
        parts.scheme = parts.scheme?.lowercased()
        parts.host = parts.host?.lowercased()
        parts.fragment = nil
        if parts.percentEncodedPath.isEmpty { parts.percentEncodedPath = "/" }
        guard parts.scheme == "https" || parts.scheme == "http", parts.user == nil, parts.password == nil,
              // The host becomes a part of the content security policy
              let host = parts.host, host.wholeMatch(of: #/[a-z0-9]([a-z0-9.\-]*[a-z0-9])?/#) != nil else { return nil }
        return parts.string
    }

    /// Scheme, host and port
    static func site(of address: String) -> String {
        guard let parts = URLComponents(string: address), let scheme = parts.scheme, let host = parts.host else { return address }
        return "\(scheme)://\(host)" + (parts.port.map { ":\($0)" } ?? "")
    }
}

extension EditCommandList {
    /// False for changes that cannot add or change a script, such as moving a shape. This is only to save time in large
    /// documents: WebKit does not run other scripts in any case.
    @objc var canChangeScripts: Bool {
        func isOfScript(_ name: String) -> Bool {
            let name = name.split(separator: ":").last?.lowercased() ?? ""
            return name.hasPrefix("on") || name == "href" || name == "src"
        }
        func hasScript(_ node: EditNode) -> Bool {
            guard case let .element(name, _, attributes, children, _) = node.content else { return false }
            return name.lowercased().hasSuffix("script") || attributes.contains { isOfScript($0.name) } || children.contains(where: hasScript)
        }
        return commands.contains {
            switch $0 {
            case let .setAttribute(_, name, _, _): isOfScript(name)
            // Text can be put into a script
            case let .insert(node, _): if case .element = node.content { hasScript(node) } else { true }
            case .setName, .setText, .remove, .move: true
            }
        }
    }

    /// False for changes without a new link to the internet, such as moving a shape. Only for the question about it and
    /// for the owner's own links: WebKit does not load other links in any case.
    @objc var canAddLinks: Bool {
        func hasLink(_ node: EditNode) -> Bool {
            guard case let .element(name, _, attributes, children, _) = node.content else { return false }
            return name.lowercased().hasSuffix("style") || attributes.contains { $0.value.contains("//") } || children.contains(where: hasLink)
        }
        return commands.contains {
            switch $0 {
            case let .setAttribute(_, _, value, _): value?.contains("//") ?? false
            case let .insert(node, _): if case .element = node.content { hasLink(node) } else { true }
            case .setName, .setText: true
            case .remove, .move: false
            }
        }
    }
}

/// What the person has allowed in a document that others can change: exactly the scripts and addresses that were in it
/// then. It is not saved, so it ends when the document is closed.
@objc(MacSVGContentPermission)
final class ContentPermission: NSObject, MacSVGPagePermission {
    private let codeHashes: Set<String>
    private let hasHandlers: Bool
    private let scriptLinks: Set<String>
    private let scriptAddresses: Set<String>
    private let addresses: Set<String>

    private init(_ codeHashes: Set<String>, _ hasHandlers: Bool, _ scriptLinks: Set<String>, _ scriptAddresses: Set<String>, _ addresses: Set<String>) {
        self.codeHashes = codeHashes
        self.hasHandlers = hasHandlers
        self.scriptLinks = scriptLinks
        self.scriptAddresses = scriptAddresses
        self.addresses = addresses
    }

    /// The scripts inside the document, and what it loads from these sites
    convenience init(_ content: SwitchedOffContent, sites: Set<String>) {
        let addresses = content.addresses.filter { sites.contains(SwitchedOffContent.site(of: $0)) }
        self.init(content.codeHashes, content.hasHandlers, content.scriptLinks, content.scriptAddresses.intersection(addresses), addresses)
    }

    /// For the owner, whose document works on when others may change it
    @objc(initWithAllOfContent:)
    convenience init(allOf content: SwitchedOffContent) {
        self.init(content, sites: Set(content.addresses.map(SwitchedOffContent.site)))
    }

    @objc var hasScripts: Bool { !codeHashes.isEmpty || !scriptLinks.isEmpty }

    /// What could be allowed too
    @objc(addressesOffInContent:)
    func addressesOff(in content: SwitchedOffContent) -> Set<String> { content.addresses.subtracting(addresses) }

    /// False if there is a script that the person was not asked about. More links are no reason to ask: they do not load.
    @objc(coversScriptsOfContent:)
    func coversScripts(of content: SwitchedOffContent) -> Bool {
        content.codeHashes.isSubset(of: codeHashes) && content.scriptLinks.isSubset(of: scriptLinks)
    }

    /// Whether everything of the content works
    @objc(coversContent:)
    func covers(_ content: SwitchedOffContent) -> Bool {
        coversScripts(of: content) && content.addresses.isSubset(of: addresses) && !content.hasOtherLinks
    }

    /// Also for the code that the person has written since. What it loads is not allowed by that.
    @objc(permissionAddingCodeOfContent:)
    func addingCode(of content: SwitchedOffContent) -> ContentPermission {
        ContentPermission(codeHashes.union(content.codeHashes), hasHandlers || content.hasHandlers,
                          scriptLinks.union(content.scriptLinks), scriptAddresses, addresses)
    }

    /// Also for links that the person has added since, or has allowed
    @objc(permissionAddingAddressesOfContent:except:)
    func addingAddresses(of content: SwitchedOffContent, except refused: Set<String>) -> ContentPermission {
        let new = content.addresses.subtracting(refused)
        return ContentPermission(codeHashes, hasHandlers, scriptLinks, scriptAddresses.union(content.scriptAddresses.intersection(new)),
                                 addresses.union(new))
    }

    // MARK: - of the page

    /// WebKit itself runs only this code, whatever is changed in the page later. The policy has only the sites:
    /// `allowsURL` checks each address.
    func contentSecurityPolicy(withOwnScripts ownScripts: [String]) -> String {
        func sites(_ addresses: Set<String>) -> [String] { Set(addresses.map(SwitchedOffContent.site)).sorted() }
        func rule(_ name: String, _ always: String, _ sources: [String]) -> String { ([name, always] + sources).joined(separator: " ") }
        let all = sites(addresses)
        return ["default-src 'none'", "form-action 'none'", "base-uri 'none'", "media-src data: blob:",
                rule("img-src", "data: blob:", all), rule("font-src", "data:", all), rule("style-src", "'unsafe-inline' data:", all),
                all.isEmpty ? "connect-src 'none'" : "connect-src " + all.joined(separator: " "),
                rule("script-src", "'unsafe-eval'", (hasHandlers ? ["'unsafe-hashes'"] : [])
                     + codeHashes.union(ownScripts.map(SwitchedOffContent.hash)).sorted() + sites(scriptAddresses))].joined(separator: "; ")
    }

    func allowsURL(_ url: URL) -> Bool {
        guard let address = SwitchedOffContent.address(url.absoluteString) else { return false }
        return addresses.contains(address)
            || (addresses.contains(SwitchedOffContent.googleFontFiles) && address.hasPrefix(SwitchedOffContent.googleFontFiles))
    }
}
