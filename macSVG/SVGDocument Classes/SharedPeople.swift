//
//  SharedPeople.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// What someone does in a shared document now. Elements are named by their `macsvgid`.
struct SharedActivity: Codable, Hashable, Sendable {
    var selection: [String] = []
    /// Elements that nobody else can change, because this person drags them or has their XML text open
    var held: [String] = []
    /// For elements in `held` of which this person only drags some points. Others can change the other points.
    var heldParts: [String: HeldParts]?

    /// More than this would only be outlines everywhere, and large messages.
    static let largestCount = 200

    /// What someone else sent can be wrong.
    var limited: SharedActivity {
        SharedActivity(selection: Array(selection.prefix(Self.largestCount)), held: Array(held.prefix(Self.largestCount)),
                       heldParts: heldParts?.filter { $0.value.parts.count <= HeldParts.largestCount })
    }

    /// The same without the selection
    fileprivate var onlyHeld: SharedActivity { SharedActivity(held: held, heldParts: heldParts) }
}

private extension SharedActivity {
    mutating func stopHolding() {
        held = []
        heldParts = nil
    }
}

/// A place in the drawing, in the coordinates of the root element. So it is the same place for everyone, whatever part of
/// the drawing they see.
struct SharedPoint: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
}

/// Some points of a path, see `AttributeParts`
struct HeldParts: Codable, Hashable, Sendable {
    var attribute: String
    var parts: Set<String>

    /// Someone who drags more than this holds the whole element.
    static let largestCount = 50
}

/// Someone who has the document open, as the others see this person
struct SharedPerson: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    /// An index in the list of colors, the same on all Macs
    var color: Int
    var activity = SharedActivity()

    static let ownerID = "owner"
}

/// Who has a shared document open, and what each person has selected and holds.
///
/// Call `flush()` about 20 times a second, and `check()` about once a second. Every message has everything, so one
/// that is lost does not matter.
class SharedPeople {
    /// Everyone else, the owner first
    fileprivate(set) var others: [SharedPerson] = []
    /// The own color
    fileprivate(set) var color = 0
    var own = SharedActivity()
    /// Where the others point, by the `id` of the person. Someone whose pointer is not on the canvas is not in it.
    fileprivate(set) var pointers: [String: SharedPoint] = [:]
    var ownPointer: SharedPoint?

    /// Calls of `check()` without a message, after which someone does not hold anything anymore
    static let checksOfSilence = 6

    func flush() {}
    func check() {}
}

// MARK: - In charge

/// Decides who holds what: the first one who asks.
final class SharedPeopleOwner: SharedPeople {
    var send: (SharingMessage, _ to: String) -> Void = { _, _ in }

    private let name: String
    private let document: () -> XMLDocument?
    private var people: [String: Member] = [:]
    private var lastNumber = 0

    private struct Member {
        /// With what this person really holds
        var person: SharedPerson
        var mayEdit: Bool
        /// What this person wants to hold
        var wanted = SharedActivity()
        /// Someone else was first. It stays so until this person has let go of everything.
        var isRefused = false
        var lastNumber = 0
        var checksOfSilence = 0
        var sent: [SharedPerson]?
        var lastPointer = 0
        var sentPointers: [String: SharedPoint]? = [:]
    }

    init(name: String, document: @escaping () -> XMLDocument?) {
        self.name = name
        self.document = document
    }

    func add(_ id: String, name: String, mayEdit: Bool) {
        let used = Set(people.values.map(\.person.color))
        let color = (1...).first { !used.contains($0) } ?? 1
        people[id] = Member(person: SharedPerson(id: id, name: name, color: color), mayEdit: mayEdit)
        update()
    }

    func remove(_ id: String) {
        people[id] = nil
        pointers[id] = nil
        update()
    }

    func setMayEdit(_ mayEdit: Bool, for id: String) {
        people[id]?.mayEdit = mayEdit
        if !mayEdit { people[id]?.person.activity.stopHolding() }
        update()
    }

    func color(of id: String) -> Int? { people[id]?.person.color }

    func receive(_ message: SharingMessage, from id: String) {
        if case let .pointer(number, point) = message, number > people[id]?.lastPointer ?? .max {
            people[id]?.lastPointer = number
            pointers[id] = point
            return
        }
        guard case let .activity(number, sent) = message, var member = people[id], number > member.lastNumber else { return }
        let activity = sent.limited
        member.lastNumber = number
        member.checksOfSilence = 0
        member.person.activity.selection = activity.selection
        if activity.held.isEmpty { member.isRefused = false }
        if activity.onlyHeld != member.wanted || member.person.activity.held.isEmpty {
            member.wanted = activity.onlyHeld
            let others = [own] + people.filter { $0.key != id }.map(\.value.person.activity)
            if member.mayEdit, let document = document(), others.contains(where: { ElementHolds.overlap(activity, $0, in: document) }) {
                member.isRefused = true
            }
            member.person.activity.stopHolding()
            if member.mayEdit && !member.isRefused {
                member.person.activity.held = activity.held
                member.person.activity.heldParts = activity.heldParts
            }
        }
        people[id] = member
        update()
    }

    /// Why someone cannot make an edit now. It can have been on its way when someone else began to hold the element.
    func reasonToRefuse(_ edit: SharedEdit, from id: String) -> String? {
        guard let document = document() else { return nil }
        let everyone = [SharedPerson(id: SharedPerson.ownerID, name: name, color: 0, activity: own)] + others
        return ElementHolds.error(for: edit.commands, people: everyone.filter { $0.id != id }, in: document)?.localizedDescription
    }

    private func update() {
        others = people.values.map(\.person).sorted { $0.color < $1.color }
    }

    override func flush() {
        let everyone = [SharedPerson(id: SharedPerson.ownerID, name: name, color: 0, activity: own.limited)] + others
        for (id, member) in people {
            let list = everyone.filter { $0.id != id }
            guard list != member.sent else { continue }
            lastNumber += 1
            people[id]?.sent = list
            send(.people(number: lastNumber, color: member.person.color, list), id)
        }
        var allPointers = pointers
        allPointers[SharedPerson.ownerID] = ownPointer
        for (id, member) in people {
            var list = allPointers
            list[id] = nil
            guard list != member.sentPointers else { continue }
            lastNumber += 1
            people[id]?.sentPointers = list
            send(.pointers(number: lastNumber, list), id)
        }
    }

    override func check() {
        for id in people.keys {
            people[id]?.checksOfSilence += 1
            if people[id]!.checksOfSilence >= Self.checksOfSilence {
                people[id]?.person.activity = SharedActivity()
                pointers[id] = nil
            }
            people[id]?.sent = nil
            people[id]?.sentPointers = nil
        }
        update()
        flush()
    }
}

// MARK: - Following

final class SharedPeopleFollower: SharedPeople {
    var send: (SharingMessage) -> Void = { _ in }

    private var sent: SharedActivity?
    private var lastNumber = 0
    private var lastReceived = 0
    private var sentPointer: SharedPoint?
    private var lastPointers = 0
    private var silence = 0

    func receive(_ message: SharingMessage) {
        if case let .pointers(number, pointers) = message, number > lastPointers {
            lastPointers = number
            self.pointers = pointers
            return
        }
        guard case let .people(number, color, people) = message, number > lastReceived else { return }
        lastReceived = number
        silence = 0
        self.color = color
        others = people.prefix(20).map { person in
            var person = person
            person.name = SharingNetwork.displayName(person.name)
            person.activity = person.activity.limited
            return person
        }
    }

    override func flush() {
        if own != sent {
            sent = own
            lastNumber += 1
            send(.activity(number: lastNumber, own.limited))
        }
        if ownPointer != sentPointer { sendPointer() }
    }

    private func sendPointer() {
        sentPointer = ownPointer
        lastNumber += 1
        send(.pointer(number: lastNumber, ownPointer))
    }

    override func check() {
        silence += 1
        if silence >= Self.checksOfSilence {
            for index in others.indices { others[index].activity = SharedActivity() }
            pointers = [:]
        }
        sent = nil
        flush()
        sendPointer()       // the last message can be lost
    }
}

// MARK: - Holds

/// An edit that is not possible while someone else changes the same element
struct ElementIsHeldError: LocalizedError {
    var person: String
    var element: String

    var errorDescription: String? { "\(person) is changing \(element) now. Try again in a moment." }
}

/// What a drag has changed so far
struct DraggedElements {
    private(set) var elements: Set<String> = []
    /// For elements of which only some points have changed
    private(set) var parts: [String: HeldParts] = [:]

    /// Call this before the commands change the document.
    mutating func add(_ commands: [EditCommand], in document: XMLDocument) {
        let changed = ElementHolds.elementsChanged(by: commands)
        var newParts: [String: HeldParts] = [:], whole: Set<String> = []
        for command in commands {
            guard case let .setAttribute(id, name, _, _) = command, !whole.contains(id) else { continue }
            if let changedParts = ElementHolds.changedParts(of: command, in: document), newParts[id] == nil {
                newParts[id] = HeldParts(attribute: name, parts: changedParts)
            } else {
                whole.insert(id)
            }
        }
        for id in changed {
            guard !whole.contains(id), var held = newParts[id] else { parts[id] = nil; elements.insert(id); continue }
            if elements.contains(id) {
                // Held as a whole already, or for another attribute
                guard let before = parts[id], before.attribute == held.attribute else { parts[id] = nil; continue }
                held.parts.formUnion(before.parts)
            }
            elements.insert(id)
            parts[id] = held.parts.count <= HeldParts.largestCount ? held : nil
        }
    }
}

/// Which edits a hold stops. It covers the element with everything in it, and keeps it in its place.
enum ElementHolds {
    /// Whether one of the elements that one person holds is one that the other holds, or inside it, or around it.
    /// Two people can hold different points of the same path.
    static func overlap(_ one: SharedActivity, _ other: SharedActivity, in document: XMLDocument) -> Bool {
        guard !one.held.isEmpty, !other.held.isEmpty else { return false }
        let first = Set(one.held), second = Set(other.held), both = first.intersection(second)
        for id in both {
            guard let parts = one.heldParts?[id], let otherParts = other.heldParts?[id], parts.attribute == otherParts.attribute,
                  parts.parts.isDisjoint(with: otherParts.parts) else { return true }
        }
        let elements = document.elements(withIDs: first.union(second))
        return elements.contains { id, element in
            guard let start = both.contains(id) ? element.parent as? XMLElement : element else { return false }
            return innermost(from: start, in: first.contains(id) ? second : first) != nil
                || both.contains(id) && innermost(from: start, in: first) != nil
        }
    }

    static func error(for commands: [PlacedCommand], people: [SharedPerson], in document: XMLDocument) -> ElementIsHeldError? {
        error(for: commands.map(\.command), people: people, in: document) { commands[$0].changedParts }
    }

    static func error(for commands: [EditCommand], people: [SharedPerson], in document: XMLDocument) -> ElementIsHeldError? {
        error(for: commands, people: people, in: document) { changedParts(of: commands[$0], in: document) }
    }

    fileprivate static func changedParts(of command: EditCommand, in document: XMLDocument) -> Set<String>? {
        guard case let .setAttribute(id, name, value, _) = command, AttributeParts.canCompare(name),
              let element = document.element(withID: id, index: nil) else { return nil }
        return AttributeParts.changed(name, from: element.attributeValue(name), to: value)
    }

    /// Nil if the commands do not touch what someone else holds. `changedParts` is for a command by its index.
    private static func error(for commands: [EditCommand], people: [SharedPerson], in document: XMLDocument,
                              changedParts: (Int) -> Set<String>?) -> ElementIsHeldError? {
        var holders: [String: SharedPerson] = [:]
        var parts: [String: [HeldParts]] = [:], whole: Set<String> = []
        for person in people {
            for id in person.activity.held {
                holders[id] = person
                if let held = person.activity.heldParts?[id] { parts[id, default: []].append(held) } else { whole.insert(id) }
            }
        }
        guard !holders.isEmpty else { return nil }

        var changed: Set<String> = [], moved: Set<String> = [], changedBeside: Set<String> = []
        for (index, command) in commands.enumerated() {
            switch command {
            case let .setAttribute(id, name, _, _) where parts[id] != nil && !whole.contains(id):
                // Other points than those that are held
                if let changedParts = changedParts(index),
                   parts[id]!.allSatisfy({ $0.attribute == name && $0.parts.isDisjoint(with: changedParts) }) {
                    changedBeside.insert(id)
                } else {
                    changed.insert(id)
                }
            case let .setAttribute(id, _, _, _), let .setName(id, _): changed.insert(id)
            case let .setText(node, _): add(node, to: &changed)
            case let .insert(_, place): place.parent.map { _ = changed.insert($0) }
            case let .remove(node): add(node, to: &moved)
            case let .move(node, place):
                add(node, to: &moved)
                place.parent.map { _ = changed.insert($0) }
            }
        }
        // A removed text only changes its parent
        for case let .remove(.child(place)) in commands { place.parent.map { _ = moved.remove($0); changed.insert($0) } }

        // What is around the element can still be held
        for element in document.elements(withIDs: changedBeside).values {
            (element.parent as? XMLElement)?.identifier.map { _ = changed.insert($0) }
        }
        let held = Set(holders.keys)
        let elements = document.elements(withIDs: held.union(changed).union(moved))
        func error(_ id: String) -> ElementIsHeldError? {
            guard let person = holders[id], let element = elements[id] else { return nil }
            return ElementIsHeldError(person: person.name, element: EditConflict.name(of: element))
        }
        for id in changed.union(moved).sorted() {
            if let element = elements[id], let found = innermost(from: element, in: held) { return error(found) }
        }
        guard !moved.isEmpty else { return nil }
        for id in held.sorted() {
            if let element = elements[id], innermost(from: element, in: moved) != nil { return error(id) }
        }
        return nil
    }

    /// The elements that the commands change or add, to hold them
    static func elementsChanged(by commands: [EditCommand]) -> Set<String> {
        var result: Set<String> = []
        for command in commands {
            switch command {
            case let .setAttribute(id, _, _, _), let .setName(id, _): result.insert(id)
            case let .setText(node, _), let .move(node, _): add(node, to: &result)
            case let .insert(node, _): node.identifier.map { _ = result.insert($0) }
            case .remove: break
            }
        }
        return result
    }

    /// Leaves out what is inside another one of the elements.
    static func outermost(_ ids: [String], in document: XMLDocument) -> [String] {
        let all = Set(ids), elements = document.elements(withIDs: all)
        return ids.filter { id in
            guard let element = elements[id] else { return false }
            return (element.parent as? XMLElement).flatMap { innermost(from: $0, in: all) } == nil
        }
    }

    /// The elements themselves, or what is around them if there are too many for a message
    static func limited(_ ids: Set<String>, in document: XMLDocument) -> [String] {
        guard ids.count > SharedActivity.largestCount else { return ids.sorted() }
        let parents = Set(document.elements(withIDs: ids).values.compactMap { ($0.parent as? XMLElement)?.identifier })
        if parents.count <= SharedActivity.largestCount { return parents.sorted() }
        return [document.rootElement()?.identifier].compactMap { $0 }
    }

    private static func add(_ node: EditNodeReference, to ids: inout Set<String>) {
        switch node {
        case let .element(id): ids.insert(id)
        case let .child(place): place.parent.map { _ = ids.insert($0) }
        }
    }

    /// The first one of `ids` on the way from the element to the root
    private static func innermost(from element: XMLElement, in ids: Set<String>) -> String? {
        sequence(first: element as XMLNode, next: \.parent).lazy.compactMap { ($0 as? XMLElement)?.identifier }.first(where: ids.contains)
    }
}
