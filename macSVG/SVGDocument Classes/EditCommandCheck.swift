//
//  EditCommandCheck.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Finds changes to a document that were not made with edit commands. Those cannot be sent to other people,
/// and Undo does not know them.
///
/// It keeps a copy of the document and changes it only with the commands that the document applies. If the two
/// differ, something else changed the document. That is written to the log, with values from the drawing.
///
/// For developers, and slow with large drawings. Off, unless macSVG is started with `-CheckEditCommands YES`.
@MainActor
@objc(MacSVGEditCommandCheck)
final class EditCommandCheck: NSObject {
    /// What was found so far
    @objc private(set) var problems: [String] = []

    private let currentDocument: () -> XMLDocument?
    private weak var document: XMLDocument?
    private var copy: XMLDocument?
    nonisolated(unsafe) private var observer: CFRunLoopObserver?

    /// `document` gives the present XML document, which is another one after reverting to a saved file.
    init(_ document: @escaping () -> XMLDocument?) {
        currentDocument = document
        super.init()
    }

    /// Returns nil if the check is off. Otherwise it looks at the document each time the app has nothing to do.
    @objc(checkOfDocument:)
    static func check(of document: @escaping () -> XMLDocument?) -> EditCommandCheck? {
        guard UserDefaults.standard.bool(forKey: "CheckEditCommands") else { return nil }
        let check = EditCommandCheck(document)
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) { [weak check] _, _ in
            MainActor.assumeIsolated { check?.look() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        check.observer = observer
        return check
    }

    deinit {
        if let observer { CFRunLoopObserverInvalidate(observer) }
    }

    /// Call this right before commands change the document, so that earlier changes are not taken for theirs.
    @objc func look() {
        guard let current = currentDocument() else { return }
        guard current === document, let copy else {
            start(with: current)
            return
        }
        report("changed without an edit command", Self.differences(from: copy, to: current))
    }

    /// Call this after the commands changed the document.
    @objc(didApply:)
    func didApply(_ commands: EditCommandList) {
        guard let current = currentDocument(), current === document, let copy else { return }
        do {
            _ = try commands.apply(to: copy)
            report("the commands gave another result in the copy", Self.differences(from: copy, to: current))
        } catch {
            report("the commands cannot be used on the copy", ["\(error)"])
        }
    }

    private func start(with current: XMLDocument) {
        document = current
        copy = current.copy() as? XMLDocument
    }

    private func report(_ title: String, _ differences: [String]) {
        guard !differences.isEmpty, let document else { return }
        for difference in differences {
            problems.append("\(title): \(difference)")
            NSLog("CheckEditCommands: %@: %@", title, difference)
        }
        start(with: document)
    }
}

// MARK: - Comparing

extension EditCommandCheck {
    /// Descriptions of what is different, or nothing if edit commands would work the same way on both.
    static func differences(from old: XMLNode, to new: XMLNode) -> [String] {
        var result: [String] = []
        addDifferences(from: old, to: new, place: "document", &result)
        // Without the XML declaration: a copy of a document loses `standalone`
        func text(_ node: XMLNode) -> [String] { (node.children ?? []).map { $0.xmlString(options: .nodePreserveCDATA) } }
        if result.isEmpty && text(old) != text(new) {
            result.append("white space between nodes")
        }
        return result
    }

    private static func addDifferences(from old: XMLNode, to new: XMLNode, place: String, _ result: inout [String]) {
        if let old = old as? XMLElement, let new = new as? XMLElement {
            addDifferences(from: old.namespaces ?? [], to: new.namespaces ?? [], what: "namespace", place: place, &result)
            addDifferences(from: old.attributes ?? [], to: new.attributes ?? [], what: "attribute", place: place, &result)
        } else if new.kind != .document && old.stringValue != new.stringValue {
            result.append("text of \(place): \(shown(old.stringValue)) → \(shown(new.stringValue))")
        }

        let oldChildren = old.children ?? [], newChildren = new.children ?? []
        guard oldChildren.map(key) == newChildren.map(key) else {
            result.append("contents of \(place): \(names(oldChildren)) → \(names(newChildren))")
            return
        }
        for (oldChild, newChild) in zip(oldChildren, newChildren) {
            addDifferences(from: oldChild, to: newChild, place: name(newChild), &result)
        }
    }

    private static func addDifferences(from old: [XMLNode], to new: [XMLNode], what: String, place: String, _ result: inout [String]) {
        func value(_ name: String?, in nodes: [XMLNode]) -> String? {
            nodes.first { $0.name == name }.map { $0.stringValue ?? "" }
        }
        let count = result.count
        for node in old where value(node.name, in: new) != node.stringValue ?? "" {
            result.append("\(what) \(node.name ?? "") of \(place): \(shown(node.stringValue)) → \(shown(value(node.name, in: new)))")
        }
        for node in new where value(node.name, in: old) == nil {
            result.append("\(what) \(node.name ?? "") of \(place): none → \(shown(node.stringValue))")
        }
        if result.count == count && old.map(\.name) != new.map(\.name) {
            result.append("order of the \(what)s of \(place)")
        }
    }

    /// The same for two nodes that are the same one in both documents
    private static func key(_ node: XMLNode) -> String {
        "\(node.kind.rawValue) \(node.name ?? "") \((node as? XMLElement)?.identifier ?? "")"
    }

    private static func name(_ node: XMLNode) -> String {
        guard let element = node as? XMLElement else { return node.name ?? (node.kind == .comment ? "comment" : "text") }
        let id = element.attribute(forName: "id")?.stringValue.map { " id=\"\($0)\"" } ?? ""
        return "<\(element.name ?? "")\(id)>"
    }

    private static func names(_ nodes: [XMLNode]) -> String {
        let shownNames = nodes.prefix(8).map(name).joined(separator: " ")
        return nodes.isEmpty ? "nothing" : nodes.count > 8 ? "\(shownNames) … (\(nodes.count))" : shownNames
    }

    private static func shown(_ text: String?) -> String {
        guard let text else { return "none" }
        return text.count > 80 ? "'\(text.prefix(80))…'" : "'\(text)'"
    }
}
