//
//  EditUndo.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import CryptoKit

/// What to do with a step if someone else has changed the same thing since
@objc(MacSVGEditUndoAnswer)
enum EditUndoAnswer: Int {
    /// Nobody was asked. Takes back what nobody else has changed.
    case none
    /// Also takes back what is different now, with the change of someone else
    case goBack
    /// Takes back what nobody else has changed, after the question
    case rest
}

/// What one Undo takes back. A drag or a slider adds all its changes to one step.
///
/// Something else can have changed the document after the step, such as another person. So the step knows what
/// its changes left, and only takes back what is still like that.
@objc(MacSVGEditUndoStep)
final class EditUndoStep: NSObject {
    /// The commands that take back all changes if nothing else has changed, the last change first.
    @objc var inverse: EditCommandList { EditCommandList(inverses: changes.reversed()) }

    /// The person did not make this change, so they can be typing somewhere while they take it back.
    @objc var isByAIApp = false

    /// Set if this is the opposite of an Undo that did not happen, because of a change of someone else that came first.
    /// Then that step takes the place of this one.
    @objc var stepNotTakenBack: EditUndoStep?

    /// For the next `takeBack`
    @objc var answer = EditUndoAnswer.none

    /// Each command takes back one change. The last change is the last one here.
    private var changes: [PlacedCommand] = []

    /// For the changes in a document that someone else shares, by their index in `changes`
    private var origins: [Int: (origin: SharedEditOrigin, target: EditTarget)] = [:]

    /// The attributes that the commands at the end of `changes` restore, after one that is not `setAttribute`,
    /// with the index of the last command.
    private var restored: [Attribute: Int] = [:]

    /// Elements that this step added. Undo removes them, so it does not need their attributes.
    private var added: Set<String> = []

    private struct Attribute: Hashable {
        var element: String
        var name: String
    }

    @objc init(inverse: EditCommandList) {
        super.init()
        add(inverse)
    }

    /// Adds what takes back a later change. Values from the middle of a drag are left out.
    @objc(addInverse:)
    func add(_ inverse: EditCommandList) {
        var targets = inverse.origin?.targets ?? []
        func append(_ change: PlacedCommand) {
            // Only the first change of something in an edit restores what was there before the edit
            if let origin = inverse.origin?.edit, let target = EditTarget(change.command), targets.remove(target) != nil {
                origins[changes.count] = (origin, target)
            }
            changes.append(change)
        }
        for change in inverse.inverses.reversed() {
            guard case let .setAttribute(element, name, value, position) = change.command else {
                restored = [:]
                if case let .remove(node: .element(id)) = change.command { added.insert(id) }
                append(change)
                continue
            }
            if added.contains(element) { continue }
            let attribute = Attribute(element: element, name: name)
            // A value without a position: the attribute was there before the change, and still is.
            // So an earlier command is enough to restore it, but it finds the new value.
            if let index = restored[attribute], value != nil && position == nil {
                changes[index].keepChangeOfOthers(before: change)
                changes[index].found = change.found
                continue
            }
            restored[attribute] = changes.count
            append(change)
        }
    }

    /// What Undo would do if nothing else has changed
    var placedCommands: [PlacedCommand] { presentInverses.compactMap { $0 } }

    /// The last change first. Nil in place of a change that someone else had made already.
    private var presentInverses: [PlacedCommand?] {
        changes.indices.reversed().map { index in
            guard let (origin, target) = origins[index] else { return changes[index] }
            return origin.present(changes[index], target)
        }
    }

    /// What to ask before Undo, or nil if there is nothing to ask. Does not change the document.
    @objc(questionInXMLDocument:)
    func question(in document: XMLDocument) -> EditUndoQuestion? {
        guard answer == .none else { return nil }
        let inverses = presentInverses
        var attributes: Set<Attribute> = []
        let areSeparateAttributes = inverses.allSatisfy {
            guard let command = $0?.command else { return true }
            guard case let .setAttribute(element, name, _, _) = command else { return false }
            return attributes.insert(Attribute(element: element, name: name)).inserted
        }
        if areSeparateAttributes {
            // The usual case, such as a drag. Each one can be looked at without the others.
            let index = ElementIndex(document, for: inverses.compactMap { $0?.command })
            var changedTexts: Set<String?> = [], texts: [String] = [], isWhole = true, canGoBack = false
            for inverse in inverses {
                do {
                    guard let inverse else { continue }
                    if try inverse.command(for: document, index: index, rule: .undo, changedTexts: &changedTexts) != nil { isWhole = false }
                } catch {
                    guard let conflict = error as? EditConflict else { continue }
                    canGoBack = canGoBack || conflict.canGoBack
                    if !texts.contains(conflict.text) { texts.append(conflict.text) }
                }
            }
            return canGoBack ? EditUndoQuestion(isWhole: isWhole, conflicts: texts) : nil
        }
        // One change can depend on another, so this has to try it
        guard let copy = document.copy() as? XMLDocument else { return nil }
        let result = takeBack(in: copy)
        return result.canGoBack ? EditUndoQuestion(isWhole: result.commands.isEmpty, conflicts: result.conflicts) : nil
    }

    /// Takes back the changes in the XML, except those that something else has changed since.
    @objc(takeBackInXMLDocument:)
    func takeBack(in document: XMLDocument) -> EditUndoResult {
        takeBack(in: document, sharing: false)
    }

    /// With `sharing`, the result also has the commands to send to others.
    @objc(takeBackInXMLDocument:sharing:)
    func takeBack(in document: XMLDocument, sharing: Bool) -> EditUndoResult {
        takeBack(in: document, sharing: sharing, isOffline: false)
    }

    func takeBack(in document: XMLDocument, sharing: Bool, isOffline: Bool) -> EditUndoResult {
        let inverses = presentInverses
        let index = ElementIndex(document, for: inverses.compactMap { $0?.command })
        var applied: [EditCommand] = [], opposite: [PlacedCommand] = [], conflicts: [String] = []
        var changedTexts: Set<String?> = [], shared: [PlacedCommand] = [], canGoBack = false
        let rule = answer == .goBack ? PlacedCommand.Rule.goBack : .undo

        for inverse in inverses {
            do {
                guard let inverse else { throw EditConflict.deletedBefore }
                guard let command = try inverse.command(for: document, index: index, rule: rule, changedTexts: &changedTexts) else { continue }
                let placed = sharing ? PlacedCommand(sharing: command, in: document, index: index, isComplete: rule == .undo, isOffline: isOffline) : nil
                let next = try command.apply(to: document, index: index)
                opposite.append(PlacedCommand(next, in: document, index: index))
                applied.append(command)
                if let placed { shared.append(placed) }
            } catch {
                let conflict = error as? EditConflict ?? .notPossible, text = conflict.text
                canGoBack = canGoBack || conflict.canGoBack
                if !conflicts.contains(text) { conflicts.append(text) }
            }
        }
        return EditUndoResult(commands: EditCommandList(applied), inverse: EditCommandList(inverses: opposite.reversed()),
                              conflicts: conflicts, shared: shared, mustFit: rule == .undo, canGoBack: canGoBack)
    }
}

/// An Undo or Redo that is on its way to the owner of a shared document. It can turn out that it did not happen.
@objc(MacSVGSharedUndo)
final class SharedUndo: NSObject {
    @objc let step: EditUndoStep
    /// What is on the other list since then
    @objc fileprivate(set) var oppositeStep: EditUndoStep?
    @objc let isRedo: Bool

    init(_ step: EditUndoStep, isRedo: Bool) {
        self.step = step
        self.isRedo = isRedo
    }

    /// Call this when the result is complete.
    func didTakeBack(_ result: EditUndoResult) { oppositeStep = result.oppositeStep }
}

@objc(MacSVGEditUndoResult)
final class EditUndoResult: NSObject {
    /// The commands that were applied
    @objc let commands: EditCommandList
    /// The commands that change it back, for Redo
    @objc let inverse: EditCommandList
    /// What stays as it is because something else has changed it, for a message
    @objc let conflicts: [String]

    /// The step for Redo
    @objc private(set) lazy var oppositeStep = EditUndoStep(inverse: inverse)

    /// The commands for others, if asked for
    let shared: [PlacedCommand]
    /// Whether the owner must check that nobody has changed the same thing, see `SharedEdit`
    let mustFit: Bool

    /// Whether `EditUndoAnswer.goBack` would take back more
    let canGoBack: Bool

    fileprivate init(commands: EditCommandList, inverse: EditCommandList, conflicts: [String], shared: [PlacedCommand], mustFit: Bool, canGoBack: Bool) {
        self.mustFit = mustFit
        self.canGoBack = canGoBack
        self.shared = shared
        self.commands = commands
        self.inverse = inverse
        self.conflicts = conflicts
    }

    /// The conflicts for an alert, not too many.
    @objc var message: String { Self.message(conflicts) }

    static func message(_ conflicts: [String]) -> String {
        let shown = conflicts.prefix(5).map { "• " + $0 }
        let more = conflicts.count - shown.count
        return (shown + (more > 0 ? ["• \(more) more"] : [])).joined(separator: "\n")
    }
}

/// Someone else has changed what a step would take back.
@objc(MacSVGEditUndoQuestion)
final class EditUndoQuestion: NSObject {
    /// False if other parts of the step can be taken back
    let isWhole: Bool
    let conflicts: [String]

    fileprivate init(isWhole: Bool, conflicts: [String]) {
        self.isWhole = isWhole
        self.conflicts = conflicts
    }

    /// The buttons are "Leave It", which does nothing, then `EditUndoAnswer.goBack` and `EditUndoAnswer.rest`.
    @objc(alertForRedo:name:)
    func alert(isRedoing: Bool, name: String?) -> NSAlert {
        let alert = NSAlert(), other = name.map { "“\($0)”" }
        alert.messageText = "\(other ?? "Someone else") changed this after you."
        let question = isRedoing
            ? "Do you want to do it again anyway? This replaces the change of \(other ?? "the other person")."
            : "Do you want to go back to how it was before your change? This also takes back the change of \(other ?? "the other person")."
        let command = isRedoing ? "Redo" : "Undo"
        let rest = isWhole ? "“Skip” takes your step off the \(command) list and changes nothing."
            : "“\(command) the Rest” leaves what the other person changed as it is."
        alert.informativeText = question + "\n\n" + EditUndoResult.message(conflicts) + "\n\n" + rest
        alert.addButton(withTitle: "Leave It").keyEquivalent = "\r"
        alert.addButton(withTitle: isRedoing ? "Redo Anyway" : "Go Back")
        alert.addButton(withTitle: isWhole ? "Skip" : "\(command) the Rest")
        return alert
    }
}

/// Why a change is not taken back
struct EditConflict: Error {
    let text: String
    /// The other change can be taken back too. Not if that would delete something of someone else.
    var canGoBack = false

    static let deleted = EditConflict(text: "An element was deleted.")
    static let deletedBefore = EditConflict(text: "Someone else had already deleted an element.")
    static let notPossible = EditConflict(text: "A change could not be taken back.")

    static func attribute(_ element: XMLElement, _ name: String) -> EditConflict {
        EditConflict(text: "The attribute \(name) of \(Self.name(of: element)) has another value now.", canGoBack: true)
    }

    static func name(_ element: XMLElement) -> EditConflict {
        EditConflict(text: "\(name(of: element)) has another tag name now.", canGoBack: true)
    }

    static func text(in parent: XMLNode, canGoBack: Bool) -> EditConflict {
        EditConflict(text: "The text in \((parent as? XMLElement).map(name(of:)) ?? "the document") is different now.", canGoBack: canGoBack)
    }

    static func moved(_ element: XMLElement) -> EditConflict {
        EditConflict(text: "\(name(of: element)) is in another place now.", canGoBack: true)
    }

    static func changed(_ element: XMLElement) -> EditConflict {
        EditConflict(text: "\(name(of: element)) was changed, so it was not deleted.")
    }

    /// Something else added elements to an element that Undo would remove, or moved them into it.
    static func content(_ element: XMLElement) -> EditConflict {
        EditConflict(text: "\(name(of: element)) contains new elements now.")
    }

    static func name(of element: XMLElement) -> String {
        let id = element.attribute(forName: "id")?.stringValue ?? ""
        return id.isEmpty ? "<\(element.name ?? "")>" : "<\(element.name ?? "") id=\"\(id)\">"
    }
}

// MARK: - Commands for a document that others change too

/// A command, and what it finds in the document if nothing else has changed that. With this, a command can be used
/// later, or in the copy of another person: for Undo, or to share an edit.
struct PlacedCommand: Codable, Hashable, Sendable {
    var command: EditCommand
    fileprivate(set) var found: Found

    struct Found: Codable, Hashable, Sendable {
        /// The attribute, the tag name or the text
        fileprivate var value: String?
        /// For an attribute with many parts, such as the points of a path, in a shared edit
        fileprivate var changedParts: Set<String>?
        /// The `macsvgid` of the elements in the element to remove, and of itself
        fileprivate var elements: Set<String>?
        /// For an element that was removed offline: a fingerprint of everything in it
        fileprivate var content: Data?
        /// Where the node to move, to change or to remove is
        fileprivate var parent: String?
        fileprivate var siblings: Siblings?
        /// The place for the node to add or to move
        fileprivate var newSiblings: Siblings?
    }

    private init(command: EditCommand, found: Found) {
        self.command = command
        self.found = found
    }

    /// The same change, with what `other` finds
    func finding(_ other: PlacedCommand) -> PlacedCommand {
        PlacedCommand(command: command, found: other.found)
    }

    /// What the command changes in an attribute with many parts. Nil if it changes the whole attribute.
    var changedParts: Set<String>? {
        if let parts = found.changedParts { return parts }
        guard case let .setAttribute(_, name, value, _) = command, AttributeParts.canCompare(name) else { return nil }
        return AttributeParts.changed(name, from: found.value, to: value)
    }

    /// Adds a later edit of the same attribute, see `SharedEdit.merge`.
    mutating func addChangedParts(of later: PlacedCommand) {
        guard let parts = later.found.changedParts else { found.changedParts = nil; return }
        found.changedParts?.formUnion(parts)
    }

    /// For Undo of a drag: someone else can have changed other parts between two changes of the drag. `later` takes
    /// back the later one, so it has the value with the change of the other person.
    mutating func keepChangeOfOthers(before later: PlacedCommand) {
        guard case let .setAttribute(element, name, value, position) = command, AttributeParts.canCompare(name),
              case let .setAttribute(_, _, now, _) = later.command, now != found.value,
              let parts = AttributeParts.changed(name, from: found.value, to: now),
              let newValue = AttributeParts.replacing(parts, of: name, in: value, from: now) else { return }
        command = .setAttribute(element: element, name: name, value: newValue, position: position)
    }

    /// For Undo of an edit that was applied again, after an edit of someone else. `self` takes it back as it is now,
    /// and `first` as it was when it was made, which tells what the edit changed.
    func restoringOnly(_ first: PlacedCommand) -> PlacedCommand {
        var result = finding(first)
        guard case let .setAttribute(element, name, value, position) = command, let parts = first.changedParts,
              let newValue = AttributeParts.replacing(parts, of: name, in: first.found.value, from: value) else { return result }
        result.command = .setAttribute(element: element, name: name, value: newValue, position: position)
        return result
    }

    /// What happens if something else has changed the same thing
    enum Rule {
        /// The other change stays, because Undo only takes back what is still like the step left it.
        case undo
        /// The other change is taken back too, where that is clear.
        case goBack
        /// Like Undo, for an edit that was made without a connection, see `SharedEdit`
        case offline
        /// The later edit wins, but texts and deleted elements stay as they are.
        case share
    }

    /// For a command to share, which can be applied to the document now. Does not hold what `Rule.share` does not need,
    /// unless it has to be complete. It is always complete for an edit that is made offline, see `SharedEdit`.
    init(sharing command: EditCommand, in document: XMLDocument, index: ElementIndex?, isComplete: Bool = false, isOffline: Bool = false) {
        let isComplete = isComplete || isOffline
        /// By its `macsvgid` if it is an element, because its place can change
        func name(_ reference: EditNodeReference) -> EditNodeReference {
            let element = (try? document.node(for: reference, index: index)) as? XMLElement
            return element?.identifier.map(EditNodeReference.element) ?? reference
        }
        let command = switch command {
        case let .remove(node): EditCommand.remove(node: name(node))
        case let .move(node, place): EditCommand.move(node: name(node), to: place)
        default: command
        }
        switch command {
        case .setAttribute where !isComplete, .setName where !isComplete, .remove(.element) where !isComplete:
            self.init(command: command, found: Found())
        default:
            self.init(command, in: document, index: index)
        }
        if isOffline, case let .remove(.element(id)) = command {
            found.content = document.element(withID: id, index: index).map(Self.fingerprint)
        }
        if case let .setAttribute(id, name, value, _) = command, AttributeParts.canCompare(name) {
            let old = document.element(withID: id, index: index)?.attributeValue(name)
            found.changedParts = AttributeParts.changed(name, from: old, to: value)
        }
    }

    private static func fingerprint(of element: XMLElement) -> Data {
        Data(SHA256.hash(data: Data(element.xmlString(options: .nodePreserveCDATA).utf8)))
    }

    /// Does not hold a place that is not in the document.
    init(_ command: EditCommand, in document: XMLDocument, index: ElementIndex?) {
        self.command = command
        found = Found()

        func setNode(_ reference: EditNodeReference) -> XMLNode? {
            guard let node = try? document.node(for: reference, index: index), let parent = node.parent else { return nil }
            found.parent = (parent as? XMLElement)?.identifier
            found.siblings = Siblings(of: node, in: parent)
            if node.kind != .element { found.value = node.stringValue ?? "" }
            return node
        }
        func setNewPlace(_ place: EditPlace, without node: XMLNode?) {
            guard let parent = try? document.parent(for: place, index: index) else { return }
            let nodes = ChildNodes(parent, without: node)
            if (0...nodes.count).contains(place.index) { found.newSiblings = Siblings(at: place.index, in: nodes) }
        }
        switch command {
        case let .setAttribute(id, name, _, _):
            found.value = document.element(withID: id, index: index)?.attributeValue(name)
        case let .setName(id, _):
            found.value = document.element(withID: id, index: index)?.name
        case let .setText(reference, _):
            _ = setNode(reference)
        case let .insert(_, place):
            setNewPlace(place, without: nil)
        case let .remove(.element(id)):
            found.elements = document.element(withID: id, index: index)?.elementIDs
        case let .remove(reference):
            _ = setNode(reference)
        case let .move(reference, place):
            setNewPlace(place, without: setNode(reference))
        }
    }

    /// The command with its present places. Nil if there is nothing to do. Throws an `EditConflict` if something else
    /// has changed what it would change, see `Rule`. In a document where nothing else has changed, it is the same command.
    ///
    /// `changedTexts` has the `macsvgid` of parents whose texts must stay. One edit can change several texts side by
    /// side, and taking back only some of them would repeat or lose a part.
    func command(for document: XMLDocument, index: ElementIndex?, rule: Rule, changedTexts: inout Set<String?>) throws -> EditCommand? {
        func element(_ id: String) throws -> XMLElement {
            guard let element = document.element(withID: id, index: index) else { throw EditConflict.deleted }
            return element
        }
        func parent(_ place: EditPlace) throws -> XMLNode {
            guard let parent = try? document.parent(for: place, index: index) else { throw EditConflict.deleted }
            return parent
        }
        /// The text, comment or processing instruction, or nil if it must stay
        func child(_ place: EditPlace) throws -> (node: XMLNode, place: EditPlace)? {
            if changedTexts.contains(place.parent) { return nil }
            let parent = try parent(place)
            let places = [place.index] + (found.siblings?.nodeIndexes(in: ChildNodes(parent)) ?? [])
            for index in places where (0..<parent.childCount).contains(index) {
                if let node = parent.child(at: index), node.kind != .element, node.stringValue ?? "" == found.value {
                    return (node, EditPlace(parent: place.parent, index: index))
                }
            }
            // With only one text there, it is clear which one it was
            var onlyText: Int?
            if case .setText = command {
                let others = (0..<parent.childCount).filter { parent.child(at: $0)?.kind != .element }
                if others.count == 1, parent.child(at: others[0])?.kind == .text { onlyText = others[0] }
            }
            if rule == .goBack, let onlyText, let node = parent.child(at: onlyText) {
                return (node, EditPlace(parent: place.parent, index: onlyText))
            }
            changedTexts.insert(place.parent)
            throw EditConflict.text(in: parent, canGoBack: onlyText != nil)
        }
        func newPlace(_ place: EditPlace, without node: XMLNode? = nil) throws -> EditPlace {
            let nodes = ChildNodes(try parent(place), without: node)
            return EditPlace(parent: place.parent, index: found.newSiblings?.index(in: nodes, before: place.index) ?? place.index)
        }

        switch command {
        case let .setAttribute(id, name, value, position):
            let element = try element(id)
            func command(_ value: String?) -> EditCommand { .setAttribute(element: id, name: name, value: value, position: position) }
            if rule == .share {
                guard let parts = found.changedParts, let merged = AttributeParts.replacing(parts, of: name,
                    in: element.attributeValue(name), from: value) else { return self.command }
                return command(merged)
            }
            let now = element.attributeValue(name)
            if now == found.value { return self.command }
            if now == value { return nil }
            // A change and its Undo are one edit that does nothing
            if rule == .offline && value == found.value { return nil }
            // Someone else can have changed other points of the same path
            if AttributeParts.canCompare(name), let parts = AttributeParts.changed(name, from: found.value, to: value),
               let merged = AttributeParts.replacing(parts, of: name, in: now, from: value) {
                if AttributeParts.isSame(parts, of: name, in: now, value) { return nil }
                if rule == .goBack || AttributeParts.isSame(parts, of: name, in: now, found.value) { return command(merged) }
            }
            if rule == .goBack { return self.command }
            throw EditConflict.attribute(element, name)

        case let .setName(id, name):
            let element = try element(id)
            if rule == .share || element.name == found.value { return command }
            if element.name == name { return nil }
            if rule == .goBack { return command }
            throw EditConflict.name(element)

        case let .setText(.child(place), text):
            return try child(place).map { .setText(node: .child($0.place), text: text) }

        case let .insert(node, place):
            if node.isText && changedTexts.contains(place.parent) { return nil }
            return .insert(node, at: try newPlace(place))

        case let .remove(.element(id)):
            guard let element = document.element(withID: id, index: index) else { return nil }
            guard rule == .share || element.elementIDs.isSubset(of: found.elements ?? []) else { throw EditConflict.content(element) }
            if rule != .share, let content = found.content, content != Self.fingerprint(of: element) { throw EditConflict.changed(element) }
            return command

        case let .remove(.child(place)):
            return try child(place).map { .remove(node: .child($0.place)) }

        case let .move(.element(id), place):
            let element = try element(id)
            guard rule == .share || rule == .goBack || (element.parent as? XMLElement)?.identifier == found.parent
                    && found.siblings?.isStillPlace(of: element) ?? true else { throw EditConflict.moved(element) }
            return .move(node: .element(id), to: try newPlace(place, without: element))

        case let .move(.child(place), newParent):
            return try child(place).map { .move(node: .child($0.place), to: try newPlace(newParent, without: $0.node)) }

        case .setText(.element, _):
            return command
        }
    }
}

// MARK: - Places

/// The child nodes of a parent, as if one of them was not there. Without making an array, because there can be
/// thousands, for each of thousands of commands.
private struct ChildNodes {
    let parent: XMLNode
    private let missing: Int?

    init(_ parent: XMLNode, without node: XMLNode? = nil) {
        self.parent = parent
        missing = node.flatMap { $0.parent === parent ? $0.index : nil }
    }

    var count: Int { parent.childCount - (missing == nil ? 0 : 1) }

    func elementID(at index: Int) -> String?? {
        guard let element = parent.child(at: missing.map { index >= $0 } ?? false ? index + 1 : index) as? XMLElement else { return nil }
        return .some(element.identifier)
    }

    func isElement(at index: Int) -> Bool { elementID(at: index) != nil }

    func index(ofElement id: String) -> Int? {
        (0..<count).first { elementID(at: $0) == .some(id) }
    }
}

/// A place between child nodes, by the nearest elements. A number would be wrong if something else adds or removes
/// nodes. Only elements have a `macsvgid`, so other nodes in between are counted.
private struct Siblings: Codable, Hashable {
    /// Nil at the start and at the end
    var previous: String?
    var next: String?
    /// The number of other nodes up to the previous and the next element
    var nodesBefore = 0
    var nodesAfter = 0

    init(at index: Int, in nodes: ChildNodes) {
        var start = index - 1, end = index
        while start >= 0 && !nodes.isElement(at: start) { start -= 1 }
        while end < nodes.count && !nodes.isElement(at: end) { end += 1 }
        nodesBefore = index - 1 - start
        nodesAfter = end - index
        if start >= 0 { previous = nodes.elementID(at: start) ?? nil }
        if end < nodes.count { next = nodes.elementID(at: end) ?? nil }
    }

    init(of node: XMLNode, in parent: XMLNode) {
        self.init(at: node.index, in: ChildNodes(parent, without: node))
    }

    /// The place for a new node: after the same element, or else before the same one.
    func index(in nodes: ChildNodes, before oldIndex: Int) -> Int {
        if (0...nodes.count).contains(oldIndex) && Siblings(at: oldIndex, in: nodes) == self { return oldIndex }
        if let start = previous.map({ nodes.index(ofElement: $0) }) ?? -1 {
            var index = start + 1
            while index < nodes.count && index - start - 1 < nodesBefore && !nodes.isElement(at: index) { index += 1 }
            return index
        }
        if let end = next.map({ nodes.index(ofElement: $0) }) ?? nodes.count {
            var index = end
            while index > 0 && end - index < nodesAfter && !nodes.isElement(at: index - 1) { index -= 1 }
            return index
        }
        return min(oldIndex, nodes.count)
    }

    /// Where the node itself can be now
    func nodeIndexes(in nodes: ChildNodes) -> [Int] {
        let start = previous.map { nodes.index(ofElement: $0) } ?? -1
        let end = next.map { nodes.index(ofElement: $0) } ?? nodes.count
        // A number from someone else can be anything
        return [start.map { $0 + 1 &+ nodesBefore }, end.map { $0 - 1 &- nodesAfter }].compactMap { $0 }
    }

    /// False if something else has moved the element among its siblings.
    func isStillPlace(of element: XMLElement) -> Bool {
        guard let parent = element.parent else { return false }
        let now = Siblings(of: element, in: parent)
        if now.previous == previous || now.next == next { return true }
        // Other elements can have come in between
        let nodes = ChildNodes(parent), index = element.index
        return previous.flatMap { nodes.index(ofElement: $0) } ?? -1 < index && next.flatMap { nodes.index(ofElement: $0) } ?? .max > index
    }
}
