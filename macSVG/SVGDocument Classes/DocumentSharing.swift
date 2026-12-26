//
//  DocumentSharing.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit

/// An open document that is shared, or that follows a shared one.
@MainActor
@objc(MacSVGSharableDocument)
protocol SharableDocument: AnyObject {
    var svgXmlDocument: XMLDocument! { get }
    /// Right before the edits of others change the XML
    func willApplyEditCommandsOfOthers()
    /// Updates the window, and marks the document as edited. There is no Undo step.
    func showEditCommandsOfOthers(_ commands: EditCommandList)
    func replaceSvgXmlDocument(byCopy document: XMLDocument)
    /// True during a drag, or while a shape is being drawn
    var isBusyWithDrag: Bool { get }
}

/// Connects an open document with the copies of others. All edits of the document go through this while it is shared.
///
/// So far, the copies are in the same app, to test this without a network. For developers: with `-FollowingCopies YES`,
/// the File menu has Open Following Copy. `-FollowingCopyDelay 0.5` makes messages up to that many seconds late, and
/// `-FollowingCopyLoss 0.2` loses that part of them.
@MainActor
@objc(MacSVGDocumentSharing)
final class DocumentSharing: NSObject {
    private weak var document: SharableDocument?
    private var owner: SharedDocumentOwner?
    private var follower: SharedDocumentFollower?
    private var others: [String: DocumentSharing] = [:]
    private var timer: Timer?
    private var ticks = 0

    /// What could not be kept of the own edits
    @objc private(set) var refusals: [String] = []

    /// True if there is nothing on its way to the owner
    @objc var isUpToDate: Bool { !(follower?.hasUnconfirmedEdits ?? false) }

    private init(_ document: SharableDocument) {
        self.document = document
        super.init()
    }

    // MARK: - copies in this app

    @objc static var allowsFollowingCopies: Bool { UserDefaults.standard.bool(forKey: "FollowingCopies") }

    /// For the one in charge
    @objc(sharingOfDocument:)
    static func sharing(of document: SharableDocument) -> DocumentSharing {
        let sharing = DocumentSharing(document)
        let owner = SharedDocumentOwner(document.svgXmlDocument)
        owner.delegate = sharing
        owner.send = { [weak sharing] message, name in
            MainActor.assumeIsolated { sharing?.deliver(message) { sharing?.others[name]?.follower?.receive($0) } }
        }
        sharing.owner = owner
        sharing.start()
        return sharing
    }

    /// Makes a document follow this one. Its present contents are replaced.
    @objc(addFollower:mayEdit:)
    func add(_ document: SharableDocument, mayEdit: Bool) -> DocumentSharing {
        let name = UUID().uuidString
        let sharing = DocumentSharing(document)
        let follower = SharedDocumentFollower()
        follower.delegate = sharing
        follower.send = { [weak self, weak sharing] message in
            MainActor.assumeIsolated { sharing?.deliver(message) { self?.owner?.receive($0, from: name) } }
        }
        sharing.follower = follower
        others[name] = sharing
        owner?.add(name, mayEdit: mayEdit)
        owner?.flush()
        sharing.start()
        return sharing
    }

    /// Sends a message as a network would: as data, later, and perhaps not at all.
    private func deliver(_ message: SharingMessage, to receive: @escaping @MainActor (SharingMessage) -> Void) {
        let settings = UserDefaults.standard
        guard let data = try? JSONEncoder().encode(message), Double.random(in: 0..<1) >= settings.double(forKey: "FollowingCopyLoss") else { return }
        let delay = settings.double(forKey: "FollowingCopyDelay")
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 0...max(0, delay))) {
            if let message = try? JSONDecoder().decode(SharingMessage.self, from: data) { receive(message) }
        }
    }

    // MARK: - time

    private func start() {
        // Also during a drag, so not in the default mode only
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.document != nil else { return timer.invalidate() }
                self.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        ticks += 1
        for (name, other) in others where other.document == nil || other.timer == nil {
            others[name] = nil
            owner?.remove(name)
        }
        if ticks.isMultiple(of: 20) {
            owner?.check()
            follower?.check()
        } else {
            owner?.flush()
            follower?.flush()
        }
    }

    /// The copies stay as they are. Each one is an ordinary document then.
    @objc func stop() {
        timer?.invalidate()
        timer = nil
        owner = nil
        follower = nil
        others = [:]
    }

    // MARK: - own edits

    /// Like `apply(to:)` of the commands, and sends them.
    @objc(applyEditCommands:error:)
    func apply(_ commands: EditCommandList) throws -> EditCommandList {
        guard let xml = document?.svgXmlDocument else { throw EditCommandError.noSuchNode }
        var shared: [PlacedCommand] = []
        let inverse = EditCommandList(inverses: try EditCommand.apply(commands.commands, to: xml) { command, index in
            shared.append(PlacedCommand(sharing: command, in: xml, index: index))
        })
        if !commands.changeNothing(inverse: inverse) { didEdit(shared, inverse) }
        return inverse
    }

    /// Undo and Redo are edits too.
    @objc(takeBackEditStep:)
    func takeBack(_ step: EditUndoStep) -> EditUndoResult? {
        guard let xml = document?.svgXmlDocument else { return nil }
        let result = step.takeBack(in: xml, sharing: true)
        didEdit(result.shared, result.inverse)
        return result
    }

    private func didEdit(_ commands: [PlacedCommand], _ inverse: EditCommandList) {
        owner?.didEdit(commands)
        follower?.didEdit(commands, inverse: inverse.commands)
    }

    /// For another XML document in the shared document, such as after reverting to the saved file. A document that
    /// follows cannot do that, so it stops.
    @objc func didReplaceDocument() {
        guard let xml = document?.svgXmlDocument else { return }
        if let owner { owner.didReplaceDocument(by: xml) } else { stop() }
    }
}

// MARK: - edits of others

extension DocumentSharing: SharedDocumentDelegate {
    nonisolated func sharedDocumentWillChange() {
        MainActor.assumeIsolated { document?.willApplyEditCommandsOfOthers() }
    }

    nonisolated func sharedDocumentDidChange(_ commands: [EditCommand]) {
        MainActor.assumeIsolated { document?.showEditCommandsOfOthers(EditCommandList(commands)) }
    }

    nonisolated func sharedDocumentWasReplaced(by newDocument: XMLDocument) {
        MainActor.assumeIsolated { document?.replaceSvgXmlDocument(byCopy: newDocument) }
    }

    nonisolated func sharedDocumentDidRefuse(_ reasons: [String]) {
        MainActor.assumeIsolated {
            refusals += reasons
            NSLog("Shared document: %@", reasons.joined(separator: " "))
        }
    }

    nonisolated var sharedDocumentIsBusy: Bool {
        MainActor.assumeIsolated { document?.isBusyWithDrag ?? false }
    }
}
