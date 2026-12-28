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
    /// A line that says why own edits were not kept
    func showRefusals(_ reasons: [String], texts: [String])
    /// True during a drag, or while a shape is being drawn
    var isBusyWithDrag: Bool { get }
    var displayName: String! { get }
    var windowForSheet: NSWindow? { get }
    var sharing: DocumentSharing? { get set }
    /// Below the title of the window, for the copy of a document that someone else shares
    var sharingStatus: String! { get set }
    /// Whether the window lets the person only look at the document
    var isViewOnly: Bool { get set }
    /// Right before someone else may change the document of the owner: scripts and links that others add do not work
    func protectFromOthers()
    /// False until the protection works. Edits of others wait then.
    var isReadyForEditsOfOthers: Bool { get }
}

/// Connects an open document with the copies of others. All edits of the document go through this while it is shared.
///
/// The copies are on other Macs, or in the same app, to test this without a network. For developers:
/// - With `-SharedEditing YES`, the owner can let others edit too. Without it, others can only watch.
/// - `-SharingOnThisMacOnly YES` uses no network, for two copies of the app on one Mac. They find each other by address,
///   because macOS asks for permission for Bonjour.
/// - With `-FollowingCopies YES`, it has Open Following Copy. `-FollowingCopyDelay 0.5` makes messages up to that many
///   seconds late, and `-FollowingCopyLoss 0.2` loses that part of them.
@MainActor
@objc(MacSVGDocumentSharing)
final class DocumentSharing: NSObject {
    private weak var document: SharableDocument?
    private var owner: SharedDocumentOwner?
    private var follower: SharedDocumentFollower?
    private var others: [String: DocumentSharing] = [:]
    /// The connections to other Macs
    private(set) var host: SharingHost?
    private(set) var guest: SharingGuest?
    private var ownerName = ""
    /// Makes the document when the first copy is here
    private var openDocument: ((XMLDocument) -> SharableDocument?)?
    private var timer: Timer?
    /// Without this, macOS slows down the timers of an app that nobody looks at, and the other Mac takes it for lost.
    private var activity: NSObjectProtocol?
    private var ticks = 0

    /// What could not be kept of the own edits
    @objc private(set) var refusals: [String] = []

    /// True if there is nothing on its way to the owner
    @objc var isUpToDate: Bool { !(follower?.hasUnconfirmedEdits ?? false) }

    private init(_ document: SharableDocument?) {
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
            MainActor.assumeIsolated {
                guard let sharing else { return }
                if sharing.others[name] == nil { return sharing.host?.send(message, to: name) ?? () }
                sharing.deliver(message) { [weak sharing] in sharing?.others[name]?.follower?.receive($0) }
            }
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

    // MARK: - other Macs

    /// Not ready for everyone yet
    static var allowsSharedEditing: Bool { UserDefaults.standard.bool(forKey: "SharedEditing") }
    static var isOnThisMacOnly: Bool { UserDefaults.standard.bool(forKey: "SharingOnThisMacOnly") }

    /// True for the copy of a document that someone else shares
    @objc var isFollowing: Bool { follower != nil }

    /// Announces the document on the local network. The host asks before it lets anyone in.
    static func share(_ document: SharableDocument, name: String) -> SharingHost? {
        if document.sharing?.owner == nil { document.sharing = sharing(of: document) }
        return document.sharing?.startHost(name: name)
    }

    private func startHost(name: String) -> SharingHost {
        if let host { return host }
        let host = SharingHost(name: name, isOnThisMacOnly: Self.isOnThisMacOnly)
        host.title = { [weak self] in self?.document?.displayName ?? "" }
        host.didJoin = { [weak self] in
            if $0.mayEdit { self?.document?.protectFromOthers() }
            self?.owner?.add($0.id, mayEdit: $0.mayEdit)
            self?.owner?.flush()
        }
        host.didChange = { [weak self] in
            if $0.mayEdit { self?.document?.protectFromOthers() }
            self?.owner?.setMayEdit($0.mayEdit, for: $0.id)
        }
        host.didLeave = { [weak self] in self?.owner?.remove($0.id) }
        host.didReceive = { [weak self] in self?.owner?.receive($0, from: $1) }
        self.host = host
        host.isAnnounced = !Self.isOnThisMacOnly
        host.start()
        return host
    }

    func stopHost() {
        host?.end()
        host = nil
        guard others.isEmpty else { return }
        stop()
        document?.sharing = nil
    }

    /// For someone who has just joined. `openDocument` gets the first copy.
    static func follow(_ guest: SharingGuest, ownerName: String, openDocument: @escaping (XMLDocument) -> SharableDocument?) {
        let sharing = DocumentSharing(nil)
        let follower = SharedDocumentFollower()
        follower.delegate = sharing
        follower.send = { [weak guest] message in MainActor.assumeIsolated { guest?.send(message) } }
        follower.isReceiving = { [weak guest] in MainActor.assumeIsolated { guest?.isReceivingLargeMessage ?? false } }
        sharing.follower = follower
        sharing.guest = guest
        sharing.openDocument = openDocument
        // Keeps this object until there is a document
        guest.didReceive = { sharing.follower?.receive($0) }
        guest.didEnd = { [weak sharing] in sharing?.guestDidEnd($0) }
        guest.didChangeConnection = { [weak sharing] in sharing?.showConnection() }
        sharing.ownerName = ownerName
        sharing.start()
    }

    private func showConnection() {
        guard let guest else { return }
        document?.isViewOnly = !guest.mayEdit
        document?.sharingStatus = "Shared by \(ownerName)" + (guest.mayEdit ? "" : " – View Only")
            + (guest.status == .returning ? " – Reconnecting…" : "")
    }

    /// The copy is an ordinary document from now on, and not saved yet.
    private func guestDidEnd(_ reason: String) {
        makeOrdinary()
        guard let window = document?.windowForSheet else { return }
        let alert = NSAlert()
        alert.messageText = "This document is not shared anymore"
        alert.informativeText = reason + "\n\nYou can keep this copy: it has not been saved yet. Your changes to it are not sent to anyone."
        alert.beginSheetModal(for: window)
    }

    private func makeOrdinary() {
        stop()
        document?.sharing = nil
        document?.sharingStatus = nil
        document?.isViewOnly = false
    }

    // MARK: - time

    private func start() {
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Shared document")
        }
        // Also during a drag, so not in the default mode only
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, self.document != nil || self.openDocument != nil else {
                    self?.endActivity()
                    return timer.invalidate()
                }
                self.tick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func endActivity() {
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = nil
    }

    private func tick() {
        ticks += 1
        // Someone gave up before the first copy was here
        if openDocument != nil, case .ended = guest?.status { return stop() }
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
        endActivity()
        timer?.invalidate()
        timer = nil
        owner = nil
        follower = nil
        others = [:]
        openDocument = nil
        host?.end()
        host = nil
        guest?.leave()
        guest?.didReceive = { _ in }
        guest = nil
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
        inverse.origin = follower?.didEdit(commands, inverse: inverse.commands)
    }

    /// For another XML document in the shared document, such as after reverting to the saved file. A document that
    /// follows cannot do that, so it stops.
    @objc func didReplaceDocument() {
        guard let xml = document?.svgXmlDocument else { return }
        if let owner { owner.didReplaceDocument(by: xml) } else { makeOrdinary() }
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
        MainActor.assumeIsolated {
            guard let openDocument else { document?.replaceSvgXmlDocument(byCopy: newDocument); return }
            self.openDocument = nil
            document = openDocument(newDocument)
            guard let document else { return stop() }
            document.sharing = self
            document.replaceSvgXmlDocument(byCopy: newDocument)
            guest?.didReceive = { [weak self] in self?.follower?.receive($0) }
            showConnection()
        }
    }

    nonisolated func sharedDocumentDidRefuse(_ reasons: [String], texts: [String]) {
        MainActor.assumeIsolated {
            refusals += reasons
            document?.showRefusals(reasons, texts: texts)
            NSLog("Shared document: %@", reasons.joined(separator: " "))
        }
    }

    nonisolated var sharedDocumentIsBusy: Bool {
        MainActor.assumeIsolated { document?.isBusyWithDrag ?? false }
    }

    nonisolated var sharedDocumentTakesEdits: Bool {
        MainActor.assumeIsolated { document?.isReadyForEditsOfOthers ?? false }
    }
}
