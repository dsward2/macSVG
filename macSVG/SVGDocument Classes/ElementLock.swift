//
//  ElementLock.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// The padlock in the outline. A locked element cannot be selected on the canvas, and neither it nor anything in it
/// can be changed, until it is unlocked. The lock is an attribute, so it is saved in the file and shared with others.
///
/// Undo and Redo are not refused: they only go back to what was there before.
@objc(MacSVGElementLock)
final class ElementLock: NSObject {
    /// Other apps ignore a `data-` attribute.
    static let attributeName = "data-locked"

    /// How Inkscape saves a lock
    private static let inkscapeName = "sodipodi:insensitive"

    private static let names = [attributeName, inkscapeName]

    /// The attribute of the element itself, without what is around it
    @objc static func hasOwnLock(_ element: XMLElement) -> Bool {
        names.contains { element.attribute(forName: $0)?.stringValue == "true" }
    }

    /// The outermost locked element around a node, which can be the node itself
    @objc(lockedElementAroundNode:)
    static func lockedElement(around node: XMLNode?) -> XMLElement? {
        var result: XMLElement?
        for case let element as XMLElement in sequence(first: node, next: { $0?.parent }) where hasOwnLock(element) { result = element }
        return result
    }

    @objc static func isLocked(_ node: XMLNode?) -> Bool { lockedElement(around: node) != nil }

    /// Why the element cannot be changed, or nil if it is not locked
    @objc(explanationForElement:)
    static func explanation(for element: XMLElement?) -> String? {
        guard let element, let locked = lockedElement(around: element) else { return nil }
        return ElementIsLockedError(element: element, locked: locked).localizedDescription
    }

    @objc(commandsToLock:element:)
    static func commands(toLock isLocked: Bool, element: XMLElement) -> EditCommandList {
        let id = element.identifier ?? ""
        if isLocked { return EditCommandList([.setAttribute(element: id, name: attributeName, value: "true")]) }
        return EditCommandList(names.filter { element.attribute(forName: $0) != nil }.map {
            .setAttribute(element: id, name: $0, value: nil)
        })
    }

    /// Whether the commands can lock or unlock something, by changing an attribute
    @objc(canChangeByCommands:)
    static func canChange(by commands: EditCommandList) -> Bool {
        commands.commands.contains {
            if case let .setAttribute(_, name, _, _) = $0 { names.contains(name) } else { false }
        }
    }

    /// Throws if the commands change something that is locked. Only the padlock itself can always be changed, but
    /// not that of an element inside a locked one.
    @objc(checkCommands:inXMLDocument:error:)
    static func check(_ commands: EditCommandList, in document: XMLDocument) throws {
        var changed: Set<String> = [], padlocks: Set<String> = [], removed: Set<String> = []
        for command in commands.commands {
            switch command {
            case let .setAttribute(id, name, _, _):
                if names.contains(name) { padlocks.insert(id) } else { changed.insert(id) }
            case let .setName(id, _):
                changed.insert(id)
            case let .setText(node, _):
                node.changedElement.map { _ = changed.insert($0) }
            case let .insert(_, place):
                place.parent.map { _ = changed.insert($0) }
            case let .remove(node):
                node.changedElement.map { _ = changed.insert($0) }
                if case let .element(id) = node { removed.insert(id) }
            case let .move(node, place):
                node.changedElement.map { _ = changed.insert($0) }
                place.parent.map { _ = changed.insert($0) }
            }
        }

        // Elements that the commands themselves add are not in the document yet
        let elements = document.elements(withIDs: changed.union(padlocks))
        for id in changed.sorted() {
            if let element = elements[id], let locked = lockedElement(around: element) {
                throw ElementIsLockedError(element: element, locked: locked)
            }
        }
        for id in padlocks.sorted() {
            if let element = elements[id], let locked = lockedElement(around: element.parent) {
                throw ElementIsLockedError(element: element, locked: locked)
            }
        }
        for id in removed.sorted() {
            if let element = elements[id], let locked = element.firstLockedElementInside {
                throw ElementIsLockedError(element: element, locked: locked)
            }
        }
    }

    /// What to tell if an edit was refused because of a lock, or because someone else holds the element. Otherwise nil.
    @objc(explanationOfRefusal:)
    static func explanation(ofRefusal error: Error?) -> String? {
        guard let error, error is ElementIsLockedError || error is ElementIsHeldError else { return nil }
        return error.localizedDescription
    }
}

/// An edit that is not possible because of a padlock in the outline
struct ElementIsLockedError: LocalizedError, Equatable {
    /// How the element is called that the edit would change
    var element: String
    /// The element with the padlock: the same one, one around it, or one in it
    var locked: String

    init(element: XMLElement, locked: XMLElement) {
        self.element = EditConflict.name(of: element)
        self.locked = EditConflict.name(of: locked)
        isSame = element === locked
        isInside = !isSame && sequence(first: element as XMLNode, next: \.parent).contains { $0 === locked }
    }

    private let isSame: Bool
    private let isInside: Bool

    var errorDescription: String? {
        let start = isSame ? "\(element) is locked." :
            isInside ? "\(element) is in \(locked), which is locked." : "\(element) contains \(locked), which is locked."
        return start + " To change it, click the padlock checkbox in the outline."
    }
}

private extension EditNodeReference {
    /// The element that a change of the node changes: for a text, the one around it
    var changedElement: String? {
        switch self {
        case let .element(id): id
        case let .child(place): place.parent
        }
    }
}

private extension XMLElement {
    var firstLockedElementInside: XMLElement? {
        for case let child as XMLElement in children ?? [] {
            if ElementLock.hasOwnLock(child) { return child }
            if let locked = child.firstLockedElementInside { return locked }
        }
        return nil
    }
}
