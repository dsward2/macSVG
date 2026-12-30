//
//  SharedDocument.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// What the copies of a shared document send to each other. Any message can be late, lost, or there twice.
enum SharingMessage: Codable, Hashable, Sendable {
    // To the one in charge
    /// `number` counts the edits of the sender from 1.
    case edit(number: Int, SharedEdit)
    /// The number of the last step that the sender has, or -1
    case have(step: Int, needsCopy: Bool)
    /// What the sender does now, see `SharedPeople`. `number` counts these messages.
    case activity(number: Int, SharedActivity)
    /// Where the sender points, or nil. `number` counts these messages.
    case pointer(number: Int, SharedPoint?)
    /// Texts for the chat, see `SharedChat`
    case say(ReliablePacket<String>)

    // From the one in charge
    case step(SharingStep)
    /// `lastEdit` is the number of the last edit of the receiver that is in the copy, or was refused.
    case copy(DocumentCopy, step: Int, lastEdit: Int)
    /// How the document is after this step
    case state(step: Int, fingerprint: Data)
    /// Everyone but the receiver, whose color is `color`
    case people(number: Int, color: Int, [SharedPerson])
    /// Where everyone but the receiver points, by the `id` of the person
    case pointers(number: Int, [String: SharedPoint])
    case chat(ReliablePacket<ChatLine>)
}

/// An edit in the order that is the same for everyone.
struct SharingStep: Codable, Hashable, Sendable {
    var number: Int
    var kind: Kind

    enum Kind: Codable, Hashable, Sendable {
        case edit(SharedEdit)
        /// An edit of the receiver, by its number. It still has the commands.
        case own(edit: Int)
        /// An edit of the receiver that does not count, with the reason for the person
        /// `isLate` if it is an Undo, and someone else has changed the same thing before it
        case refused(edit: Int, reason: String, isLate: Bool? = nil)
    }
}

/// What the owner of a copy needs to know. The XML has changed already, except for `willChange`.
protocol SharedDocumentDelegate: AnyObject {
    func sharedDocumentWillChange()
    /// The edits of others, and own edits that were taken back and made again
    func sharedDocumentDidChange(_ commands: [EditCommand])
    /// A complete copy replaces the document.
    func sharedDocumentWasReplaced(by document: XMLDocument)
    /// Own changes that are not in the document anymore, or a part of them, because of edits of others
    /// `texts` are the texts of the edit, because someone may have typed them
    func sharedDocumentDidRefuse(_ reasons: [String], texts: [String])
    /// Each `SharedUndo` did not happen, and the document is as it was before the first one. If they can happen again
    /// now, `reason` is nil. Not if there are later edits.
    func sharedDocumentDidNotUndo(_ undos: [SharedUndo], reason: String?)
    /// True while a drag goes on that the change of anything but attributes would interrupt
    var sharedDocumentIsBusy: Bool { get }
    /// For the one in charge: false while edits of others have to wait, until the document is protected
    var sharedDocumentTakesEdits: Bool { get }
}

extension SharedDocumentDelegate {
    var sharedDocumentTakesEdits: Bool { true }
}

// MARK: - In charge

/// The document of the one who shares it. Puts the edits of everyone in one order.
///
/// Call `flush()` about 20 times a second, and `check()` about once a second.
final class SharedDocumentOwner {
    private(set) var document: XMLDocument
    weak var delegate: SharedDocumentDelegate?
    /// Sends a message to a person. It is fine if that fails.
    var send: (SharingMessage, _ to: String) -> Void = { _, _ in }

    /// Why someone cannot make an edit now, such as while someone else drags the element. Nil if it is possible.
    var reasonToRefuse: (SharedEdit, _ from: String) -> String? = { _, _ in nil }

    /// The number of the last step
    private(set) var step = 0

    /// The last steps, for those who do not have them yet
    private var steps: [Step] = []
    private let stepsKept: Int

    /// Own edits since the last `flush()`, not a step yet
    private var openEdit: SharedEdit?

    private var people: [String: Person] = [:]
    private var fingerprint: (step: Int, data: Data)?

    private struct Step {
        var edit: SharedEdit
        var author: String?
        var editNumber = 0
        /// Why it does not count
        var refusal: String?
        var isLate = false
    }

    private struct Person {
        var mayEdit: Bool
        var lastEdit = 0
        /// Edits that came too early, or have to wait for the end of a drag
        var waiting: [Int: SharedEdit] = [:]
        var sentStep = -1
        var receivedStep = -1
        /// The step of the last complete copy, and the number of calls of `check()` since then
        var copyStep = -1
        var checksSinceCopy = 0
    }

    init(_ document: XMLDocument, stepsKept: Int = 2000) {
        self.document = document
        self.stepsKept = stepsKept
    }

    func add(_ person: String, mayEdit: Bool) {
        people[person] = Person(mayEdit: mayEdit)
    }

    func remove(_ person: String) {
        people[person] = nil
    }

    func setMayEdit(_ mayEdit: Bool, for person: String) {
        people[person]?.mayEdit = mayEdit
    }

    /// Call this after an own edit has changed the document.
    func didEdit(_ commands: [PlacedCommand]) {
        guard !commands.isEmpty else { return }
        let edit = SharedEdit(commands)
        var ignored: [EditCommand] = []
        if openEdit?.merge(edit, inverse: &ignored, otherInverse: commands.map(\.command)) ?? false { return }
        closeEdit()
        openEdit = edit
    }

    /// Call this if there is another document now, such as an earlier version. Everyone gets a new copy.
    func didReplaceDocument(by document: XMLDocument) {
        self.document = document
        openEdit = nil
        step += 1
        steps = []
        fingerprint = nil
    }

    func receive(_ message: SharingMessage, from name: String) {
        guard var person = people[name] else { return }
        switch message {
        case let .edit(number, edit):
            // One that is missing comes again. Someone who sends thousands ahead has to do that again too.
            guard number > person.lastEdit, number - person.lastEdit <= 1000 else { return }
            person.waiting[number] = edit
            people[name] = person
            applyWaiting(from: name)

        case let .have(received, needsCopy):
            // Not a message that is late, or cannot be true
            guard received >= person.receivedStep, received <= step else { return }
            person.receivedStep = received
            // A complete copy can take a while to arrive
            let isCopyUnderway = person.checksSinceCopy < 3 && (received < person.copyStep || needsCopy && received == person.copyStep)
            // Send again what is missing. A message that is only late comes twice then.
            if !isCopyUnderway { person.sentStep = needsCopy ? -1 : min(person.sentStep, received) }
            people[name] = person

        case .step, .copy, .state, .activity, .people, .pointer, .pointers, .say, .chat:
            return
        }
    }

    /// Applies the edits of a person in their order, as far as they are here.
    private func applyWaiting(from name: String) {
        while let person = people[name], let edit = person.waiting[person.lastEdit + 1] {
            if person.mayEdit && !edit.changesOnlyAttributes && delegate?.sharedDocumentIsBusy ?? false { return }
            if person.mayEdit && !(delegate?.sharedDocumentTakesEdits ?? true) { return }
            closeEdit()
            var refusal = person.mayEdit ? reasonToRefuse(edit, name) : "The owner of the document does not allow changes."
            // The person made it long ago, so it can wait until the other one is done
            if person.mayEdit && refusal != nil && edit.isOffline { return }
            let number = person.lastEdit + 1
            people[name]?.lastEdit = number
            people[name]?.waiting[number] = nil
            let isLate = refusal == nil && !edit.fits(document)
            if isLate { refusal = "Someone else changed the same thing right before your Undo or Redo, so it was not done." }
            addStep(Step(edit: edit, author: name, editNumber: number, refusal: refusal, isLate: isLate))
            guard refusal == nil else { continue }
            delegate?.sharedDocumentWillChange()
            let result = edit.apply(to: document)
            if !result.commands.isEmpty { delegate?.sharedDocumentDidChange(result.commands) }
        }
    }

    /// Sends what is new, and shows changes that were waiting for the end of a drag.
    func flush() {
        for name in people.keys.sorted() { applyWaiting(from: name) }
        closeEdit()
        let firstKept = step - steps.count + 1
        var copy: DocumentCopy?
        for (name, person) in people where person.sentStep < step {
            var person = person
            if person.sentStep < firstKept - 1 {
                if copy == nil { copy = try? DocumentCopy(document) }
                guard let copy else { continue }
                person.copyStep = step
                person.checksSinceCopy = 0
                send(.copy(copy, step: step, lastEdit: person.lastEdit), name)
            } else {
                for number in person.sentStep + 1 ... step {
                    let step = steps[number - firstKept]
                    let kind: SharingStep.Kind = step.author == name
                        ? step.refusal.map { .refused(edit: step.editNumber, reason: $0, isLate: step.isLate ? true : nil) } ?? .own(edit: step.editNumber)
                        : .edit(step.refusal == nil ? step.edit : SharedEdit())
                    send(.step(SharingStep(number: number, kind: kind)), name)
                }
            }
            person.sentStep = step
            people[name] = person
        }
    }

    /// Finds lost messages and copies that are different.
    func check() {
        flush()
        if let last = people.values.map(\.receivedStep).min() {
            steps.removeFirst(min(steps.count, max(0, steps.count - (step - last))))
        }
        guard !people.isEmpty else { return }
        if fingerprint?.step != step { fingerprint = (step, document.editFingerprint) }
        for name in people.keys {
            people[name]?.checksSinceCopy += 1
            send(.state(step: step, fingerprint: fingerprint!.data), name)
        }
    }

    private func closeEdit() {
        guard let edit = openEdit else { return }
        openEdit = nil
        addStep(Step(edit: edit))
    }

    private func addStep(_ newStep: Step) {
        step += 1
        steps.append(newStep)
        if steps.count > stepsKept { steps.removeFirst(steps.count - stepsKept * 3 / 4) }
    }
}

// MARK: - Following

/// A copy of the document of someone else, and the edits made in it.
///
/// The document is always the last known step, and then the own edits that are not confirmed yet. If an edit of someone
/// else comes before those, they are taken back for a moment.
///
/// Call `flush()` about 20 times a second, and `check()` about once a second.
final class SharedDocumentFollower {
    /// Nil until the first copy is here
    private(set) var document: XMLDocument?
    weak var delegate: SharedDocumentDelegate?
    /// Sends a message to the one in charge. It is fine if that fails.
    var send: (SharingMessage) -> Void = { _ in }
    /// Whether a part of a large message is here already
    var isReceiving: () -> Bool = { false }
    /// Without a connection, edits are kept, and marked as made offline. Call `didReturn()` when it is back.
    var isConnected: () -> Bool = { true }

    /// The most edits that are on their way at once. After hours without a connection, there can be thousands.
    private static let largestNumberSent = 200
    /// More edits than this are not taken back and made again for each step of others. A new copy is faster.
    private static let largestNumberForSteps = 50

    /// The last step that is in the document
    private(set) var step = -1
    var hasUnconfirmedEdits: Bool { !unconfirmed.isEmpty }
    /// The edits that were made offline and are not in the shared document yet. A drag is one edit.
    var numberOfOfflineEdits: Int { unconfirmed.count { $0.edit.isOffline } }
    /// After a loss of the connection: what others did comes first, so that what does not fit is known here.
    private var isCatchingUp = false

    private var unconfirmed: [OwnEdit] = []
    private var lastEdit = 0

    /// Steps that came too early, or have to wait for the end of a drag
    private var waiting: [Int: SharingStep.Kind] = [:]
    private var waitingCopy: (copy: DocumentCopy, step: Int, lastEdit: Int)?
    private var needsCopy = true
    /// The last step that the owner knows to be here. A lower number would look like a message that is late.
    private var reported = -1

    private struct OwnEdit {
        var number: Int
        var edit: SharedEdit
        /// Takes it back. Nothing, if the edit was not possible anymore.
        var inverse: [EditCommand]
        var conflicts: [String] = []
        var isSent = false
        var checksSinceSent = 0
        /// For Undo
        let origin = SharedEditOrigin()
        /// If this edit is an Undo or Redo
        var undo: SharedUndo?
    }

    /// Call this after an own edit has changed the document. `inverse` has the commands that take it back, in the
    /// order to apply them. The result is the `origin` for the Undo step.
    @discardableResult
    func didEdit(_ commands: [PlacedCommand], inverse: [EditCommand], undo: SharedUndo? = nil, mustFit: Bool = false) -> EditCommandList.Origin? {
        guard !commands.isEmpty else { return nil }
        // Offline, an Undo does not wait for an answer. The rule for all offline edits is enough.
        let isOffline = !isConnected()
        let undo = isOffline ? nil : undo
        let edit = SharedEdit(commands, mustFit: mustFit && !isOffline, isOffline: isOffline)
        if var last = unconfirmed.last, !last.isSent, last.undo == nil, undo == nil, last.conflicts.isEmpty,
           last.edit.merge(edit, inverse: &last.inverse, otherInverse: inverse) {
            unconfirmed[unconfirmed.count - 1] = last
            return (last.origin, last.origin.add(inverse))
        }
        lastEdit += 1
        let own = OwnEdit(number: lastEdit, edit: edit, inverse: inverse, undo: undo)
        unconfirmed.append(own)
        return (own.origin, own.origin.add(inverse))
    }

    func receive(_ message: SharingMessage) {
        switch message {
        case let .step(newStep):
            guard newStep.number > step, !needsCopy, newStep.number - step <= 10_000 else { return }
            waiting[newStep.number] = newStep.kind
            applyWaiting()

        case let .copy(copy, newStep, lastEdit):
            guard newStep > step || (needsCopy && newStep == step), newStep > waitingCopy?.step ?? -1 else { return }
            waitingCopy = (copy, newStep, lastEdit)
            applyWaiting()

        case let .state(lastStep, fingerprint):
            if lastStep == step && !needsCopy { isCatchingUp = false }
            guard lastStep == step, !needsCopy, unconfirmed.isEmpty, let document else { return }
            if document.editFingerprint != fingerprint {
                NSLog("A shared document is different, so it is copied again.")
                requestCopy()
            }

        case .edit, .have, .activity, .people, .pointer, .pointers, .say, .chat:
            return
        }
    }

    /// Sends new edits, and shows changes that were waiting for the end of a drag.
    func flush() {
        applyWaiting()
        guard isConnected(), !isCatchingUp else { return }
        for index in unconfirmed.indices.prefix(Self.largestNumberSent) where !unconfirmed[index].isSent {
            // What Undo has to do can change until the edits before it are confirmed
            if unconfirmed[index].undo != nil && index > 0 { break }
            unconfirmed[index].isSent = true
            send(.edit(number: unconfirmed[index].number, unconfirmed[index].edit))
        }
    }

    /// Call this when the connection is back.
    func didReturn() {
        guard numberOfOfflineEdits > 0 else { return }
        isCatchingUp = true
        if unconfirmed.count > Self.largestNumberForSteps { requestCopy() }
    }

    /// Finds lost messages.
    func check() {
        guard isConnected() else { return applyWaiting() }
        // What seems to be missing may be behind a large message, such as a copy on a slow network
        if isReceiving() { return flush() }
        for index in unconfirmed.indices where unconfirmed[index].isSent {
            unconfirmed[index].checksSinceSent += 1
            if unconfirmed[index].checksSinceSent > 1 { send(.edit(number: unconfirmed[index].number, unconfirmed[index].edit)) }
        }
        flush()
        // What is waiting for the end of a drag is not missing
        var received = step
        while waiting[received + 1] != nil { received += 1 }
        if needsCopy && waitingCopy != nil { return }
        sendHave(received)
    }

    // MARK: - steps

    private func requestCopy() {
        needsCopy = true
        waiting = [:]
        sendHave(step)
    }

    private func sendHave(_ received: Int) {
        reported = max(reported, received)
        // Steps that were here are gone, such as after a copy that was late. The owner may not have them anymore.
        send(.have(step: reported, needsCopy: needsCopy || received < reported))
    }

    private func applyWaiting() {
        if let waitingCopy {
            guard !isBusy else { return }
            self.waitingCopy = nil
            replaceDocument(by: waitingCopy.copy, step: waitingCopy.step, lastEdit: waitingCopy.lastEdit)
        }
        while let kind = waiting[step + 1], let document, !needsCopy, apply(kind, to: document) {
            // Another copy can be needed now
            if needsCopy { return }
            step += 1
            waiting[step] = nil
        }
    }

    private var isBusy: Bool { delegate?.sharedDocumentIsBusy ?? false }

    /// Returns false if the step has to wait.
    private func apply(_ kind: SharingStep.Kind, to document: XMLDocument) -> Bool {
        switch kind {
        case let .own(number):
            // The document has this edit already
            guard let own = unconfirmed.first, own.number == number else { requestCopy(); return true }
            unconfirmed.removeFirst()
            if !own.conflicts.isEmpty { delegate?.sharedDocumentDidRefuse(own.conflicts, texts: own.edit.texts) }

        case let .refused(number, reason, isLate):
            guard let own = unconfirmed.first, own.number == number else { requestCopy(); return true }
            guard !isBusy || unconfirmed.allSatisfy(\.edit.changesOnlyAttributes) else { return false }
            let reason = String(reason.prefix(300))
            // With later edits, the step does not fit on the list anymore
            guard let undo = own.undo, unconfirmed.allSatisfy({ $0.undo != nil }) else {
                change(document) { unconfirmed.removeFirst(); return [] }
                delegate?.sharedDocumentDidRefuse([reason], texts: own.edit.texts)
                return true
            }
            change(document, undo: undo, reason: isLate ?? false ? nil : reason) { unconfirmed.removeFirst(); return [] }

        case let .edit(edit):
            guard !edit.commands.isEmpty else { return true }
            if isIndependent(edit, in: document) {
                guard !isBusy || edit.changesOnlyAttributes else { return false }
                delegate?.sharedDocumentWillChange()
                let commands = edit.apply(to: document).commands
                if !commands.isEmpty { delegate?.sharedDocumentDidChange(commands) }
            } else {
                guard !isBusy || edit.changesOnlyAttributes && unconfirmed.allSatisfy(\.edit.changesOnlyAttributes) else { return false }
                change(document) { edit.apply(to: document).commands }
            }
        }
        return true
    }

    /// Takes back the own edits, makes a change, and makes the own edits again. But an Undo at the end that was not
    /// sent yet has to start again, because now it can have to do something else. `undo` is one that was refused.
    private func change(_ document: XMLDocument, undo: SharedUndo? = nil, reason: String? = nil, _ change: () -> [EditCommand]) {
        delegate?.sharedDocumentWillChange()
        var commands: [EditCommand] = []
        for own in unconfirmed.reversed() {
            for command in own.inverse {
                do {
                    _ = try command.apply(to: document)
                    commands.append(command)
                } catch {
                    // Something changed the document without telling
                    NSLog("An own edit of a shared document cannot be taken back: %@", "\(error)")
                    if !commands.isEmpty { delegate?.sharedDocumentDidChange(commands) }
                    requestCopy()
                    return
                }
            }
        }
        commands += change()
        let undos = [undo].compactMap { $0 } + removeUnsentUndos()
        for index in unconfirmed.indices { commands += applyAgain(index, to: document) }
        if !commands.isEmpty { delegate?.sharedDocumentDidChange(commands) }
        if !undos.isEmpty { delegate?.sharedDocumentDidNotUndo(undos, reason: reason) }
    }

    private func removeUnsentUndos() -> [SharedUndo] {
        // The answer to an earlier Undo comes first
        if unconfirmed.contains(where: { $0.undo != nil && $0.isSent }) { return [] }
        var undos: [SharedUndo] = []
        while let last = unconfirmed.last, !last.isSent, let undo = last.undo {
            unconfirmed.removeLast()
            lastEdit = last.number - 1
            undos.insert(undo, at: 0)
        }
        return undos
    }

    private func applyAgain(_ index: Int, to document: XMLDocument) -> [EditCommand] {
        let result = unconfirmed[index].edit.apply(to: document, placingInverse: true)
        unconfirmed[index].inverse = result.inverse
        unconfirmed[index].origin.didApplyAgain(inverse: result.placedInverse)
        unconfirmed[index].conflicts = result.conflicts
        return result.commands
    }

    private func replaceDocument(by copy: DocumentCopy, step newStep: Int, lastEdit confirmedEdit: Int) {
        guard let newDocument = try? copy.makeDocument() else {
            NSLog("The copy of a shared document cannot be used.")
            return
        }
        document = newDocument
        step = newStep
        needsCopy = false
        isCatchingUp = false
        waiting = waiting.filter { $0.key > newStep }
        unconfirmed.removeAll { $0.number <= confirmedEdit }
        lastEdit = max(lastEdit, confirmedEdit)
        let undos = removeUnsentUndos()
        for index in unconfirmed.indices { _ = applyAgain(index, to: newDocument) }
        delegate?.sharedDocumentWasReplaced(by: newDocument)
        if !undos.isEmpty { delegate?.sharedDocumentDidNotUndo(undos, reason: nil) }
    }

    /// True if the edit gives the same result before and after the own unconfirmed edits. Then the canvas does not
    /// need to load the page again for adding a shape, only because someone else moves another one.
    private func isIndependent(_ edit: SharedEdit, in document: XMLDocument) -> Bool {
        if unconfirmed.isEmpty { return true }
        let own = unconfirmed.flatMap { $0.edit.commands.map(\.command) + $0.inverse }
        let other = edit.commands.map(\.command)
        if edit.changesOnlyAttributes {
            return Self.elementsChanged(by: other).isDisjoint(with: Self.elementsChanged(by: own))
        }
        guard unconfirmed.allSatisfy(\.edit.changesOnlyAttributes) else { return false }
        // A command can depend on the ones before it, such as removing a group after moving elements into it
        let moves = other.contains { if case .move = $0 { true } else { false } }
        let removes = other.contains { if case .remove(.element) = $0 { true } else { false } }
        if moves && removes { return false }
        var changed = Self.elementsChanged(by: other)
        for case let .remove(.element(id)) in other {
            changed.formUnion(document.element(withID: id, index: nil)?.elementIDs ?? [])
        }
        return changed.isDisjoint(with: Self.elementsChanged(by: own))
    }

    /// The elements with other attributes after the commands, and all that are added or removed
    private static func elementsChanged(by commands: [EditCommand]) -> Set<String> {
        var result: Set<String> = []
        for command in commands {
            switch command {
            case let .setAttribute(id, _, _, _), let .remove(.element(id)): result.insert(id)
            case let .insert(node, _): result.formUnion(node.elementIDs)
            case .setName, .setText, .move, .remove(.child): break
            }
        }
        return result
    }
}
