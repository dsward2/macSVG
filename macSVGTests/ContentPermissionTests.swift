//
//  ContentPermissionTests.swift
//  macSVGTests
//

import XCTest

final class ContentPermissionTests: XCTestCase {
    private func content(_ xml: String) throws -> SwitchedOffContent {
        SwitchedOffContent(try XMLDocument(xmlString: "<svg xmlns=\"http://www.w3.org/2000/svg\" xmlns:xlink=\"http://www.w3.org/1999/xlink\">\(xml)</svg>"))
    }

    func testFindsScriptsAndAddresses() throws {
        let found = try content("""
        <script><![CDATA[a < b]]></script><script xlink:href="https://CDN.example/x.js?a=1&amp;b=2#c"/>
        <rect onclick="go()" style="fill:url( 'https://b.example/b.svg#a')"/><image href=" https://c.example"/>
        <style>@import "https://fonts.googleapis.com/css2?family=A";</style>
        """)
        XCTAssertEqual(found.codeHashes, ["a < b", "go()"].reduce(into: []) { $0.insert(SwitchedOffContent.hash(of: $1)) })
        XCTAssertTrue(found.hasHandlers)
        XCTAssertEqual(found.scriptAddresses, ["https://cdn.example/x.js?a=1&b=2"])
        XCTAssertEqual(found.addresses, ["https://cdn.example/x.js?a=1&b=2", "https://b.example/b.svg", "https://c.example/",
                                         "https://fonts.googleapis.com/css2?family=A", "https://fonts.gstatic.com/s/"])
        XCTAssertFalse(found.hasOtherLinks)
        XCTAssertEqual(SwitchedOffContent.hash(of: "a"), "'sha256-ypeBEsobvcr6wjGzmiPcTaeG7/gUfE5yuYB3ha/uSLs='")
    }

    func testPlainDrawingHasNothingToAllow() throws {
        let plain = try content("<a href=\"https://a.example/\"><rect fill=\"url(#a)\"/></a><image href=\"data:image/png;base64,AA//\"/><text>https://b.example/</text>")
        XCTAssertFalse(plain.canBeAllowed)
        XCTAssertFalse(plain.hasOtherLinks)
    }

    func testNeverAllowsSomeLinks() throws {
        for xml in ["<image href=\"https://me:secret@a.example/\"/>", "<image href=\"//a.example/b.png\"/>", "<video src=\"https://a.example/b.mp4\"/>",
                    "<iframe src=\"https://a.example/\"/>", "<image href=\"https://a;script-src *.example/\"/>", "<script href=\"data:text/javascript,1\"/>",
                    "<image href=\"https://[::1]/a.png\"/>"] {
            let found = try content(xml)
            XCTAssertTrue(found.addresses.isEmpty, xml)
            XCTAssertTrue(found.hasOtherLinks, xml)
        }
    }

    func testAllowsExactlyTheseAddresses() throws {
        let found = try content("<image href=\"https://a.example/b.png?c=1\"/><image href=\"http://d.example:81/e\"/><style>@import url(https://fonts.googleapis.com/css);</style>")
        let permission = ContentPermission(found, sites: ["https://a.example", "https://fonts.gstatic.com"])
        for (address, isAllowed) in ["https://a.example/b.png?c=1": true, "https://a.example/b.png?c=1#x": true, "https://a.example/b.png": false,
                                     "https://a.example/b.png?c=2": false, "http://a.example/b.png?c=1": false, "http://d.example:81/e": false,
                                     "https://fonts.gstatic.com/s/a/b.woff2": true, "https://fonts.gstatic.com/other": false,
                                     "https://fonts.googleapis.com/css": false, "file:///etc/hosts": false] {
            XCTAssertEqual(permission.allowsURL(URL(string: address)!), isAllowed, address)
        }
        XCTAssertFalse(permission.covers(found), "Something of it is off")
        XCTAssertTrue(permission.coversScripts(of: found))
    }

    func testPolicyHasOnlyWhatWasAllowed() throws {
        let found = try content("<script>a()</script><script href=\"https://a.example/b.js\"/><image href=\"https://c.example/d.png\"/>")
        let all = ContentPermission(found, sites: ["https://a.example", "https://c.example"]).contentSecurityPolicy(withOwnScripts: ["own"])
        let scripts = try XCTUnwrap(all.components(separatedBy: "; ").first { $0.hasPrefix("script-src") })
        XCTAssertTrue(scripts.hasSuffix(" https://a.example"), scripts)
        XCTAssertTrue(scripts.contains(SwitchedOffContent.hash(of: "a()")) && scripts.contains(SwitchedOffContent.hash(of: "own")))
        XCTAssertFalse(all.contains("unsafe-hashes") || scripts.contains("unsafe-inline"), all)
        XCTAssertTrue(all.contains("img-src data: blob: https://a.example https://c.example;"))
        let none = ContentPermission(found, sites: []).contentSecurityPolicy(withOwnScripts: [])
        XCTAssertFalse(none.contains("example"))
        XCTAssertTrue(none.contains("connect-src 'none'"))
    }

    func testAsksAgainForOtherScriptsOnly() throws {
        let first = try content("<script>a()</script><rect onclick=\"b()\"/><script href=\"https://a.example/b.js\"/>")
        let permission = ContentPermission(first, sites: [])
        for (xml, isCovered) in ["<script>a()</script>": true, "": true, "<image href=\"https://n.example/\"/>": true, "<script>a() </script>": false,
                                 "<rect onload=\"c()\"/>": false, "<script href=\"https://a.example/c.js\"/>": false] {
            XCTAssertEqual(permission.coversScripts(of: try content(xml)), isCovered, xml)
        }
        let own = try content("<script>mine()</script><script href=\"https://n.example/c.js\"/>")
        let more = permission.addingCode(of: own)
        XCTAssertTrue(more.coversScripts(of: own) && more.coversScripts(of: first))
        XCTAssertFalse(more.allowsURL(URL(string: "https://n.example/c.js")!), "Only a question allows an address")
    }

    func testNoticesCommandsThatCanChangeScripts() throws {
        let place = EditPlace(parent: "a", index: 0)
        func shape(_ name: String, _ attribute: String) -> EditNode {
            EditNode(.element(name: "g", namespaces: [], attributes: [], children: [
                EditNode(.element(name: name, namespaces: [], attributes: [EditAttribute(name: attribute, value: "1")], children: []))]))
        }
        for (command, can): (EditCommand, Bool) in [
            (.setAttribute(element: "a", name: "transform", value: "scale(2)"), false), (.setAttribute(element: "a", name: "onclick", value: "b()"), true),
            (.setAttribute(element: "a", name: "xlink:href", value: "c.js"), true), (.insert(shape("rect", "x"), at: place), false),
            (.insert(shape("svg:script", "id"), at: place), true), (.insert(shape("rect", "onload"), at: place), true),
            (.insert(EditNode(.text("b()")), at: place), true), (.setText(node: .element("a"), text: "b()"), true)] {
            XCTAssertEqual(EditCommandList([command]).canChangeScripts, can, "\(command)")
        }
    }
}
