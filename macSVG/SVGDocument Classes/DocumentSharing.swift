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
    /// These did not happen, because someone else was faster, or for the reason. Puts the steps back on their lists.
    func didNotUndo(_ undos: [SharedUndo], reason: String?)
    /// The canvas shows again what the XML has: a drag changes the canvas first, but someone else holds the element.
    func showUnchangedElements(of commands: EditCommandList)
    /// The `macsvgid` of the selected elements
    var selectedElementIDs: [String] { get }
    /// A WebView
    var canvasView: NSView? { get }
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
/// - `-SharingOnThisMacOnly YES` uses no network, for two copies of the app on one Mac. They find each other by address,
///   because macOS asks for permission for Bonjour.
/// - `-SharingTestRouter 203.0.113.5:4000` stands in for the router, see `TestRouterPort`.
/// - With `-FollowingCopies YES`, it has Open Following Copy. `-FollowingCopyDelay 0.5` makes messages up to that many
///   seconds late, and `-FollowingCopyLoss 0.2` loses that part of them.
@MainActor
@objc(MacSVGDocumentSharing)
final class DocumentSharing: NSObject {
    private weak var document: SharableDocument?
    private var owner: SharedDocumentOwner?
    private var follower: SharedDocumentFollower?
    private var others: [String: DocumentSharing] = [:]
    /// Everyone who had the document open until now
    private var idsOfOthers: Set<String> = []
    /// The connections to other Macs
    private(set) var host: SharingHost?
    private(set) var guest: SharingGuest?
    private var ownerName = ""

    /// Everyone who has the document open
    private var people: SharedPeople?
    private(set) var chat: SharedChat?
    private var chatWindow: ChatWindow?
    /// Lines of others that came while the chat was not open
    private var unreadLines = 0
    private var display: OthersDisplay?
    /// What the present drag has changed
    private var dragged = DraggedElements()
    /// The present drag began on something that someone else holds. It does nothing until its end.
    private var isDragRefused = false
    /// An element whose XML text is open
    private var elementInTextEditor: String?
    private var lastSelection: [String] = []
    /// Makes the document when the first copy is here
    private var openDocument: ((XMLDocument) -> SharableDocument?)?
    /// Opens another window for a joined document, with this title
    private var openCopy: (String) -> SharableDocument? = { _ in nil }
    /// From the moment the connection is back until the changes made offline are in the shared document
    private var offlineReturn: OfflineReturn?
    private var timer: Timer?
    /// Without this, macOS slows down the timers of an app that nobody looks at, and the other Mac takes it for lost.
    private var activity: NSObjectProtocol?
    private var ticks = 0

    private struct OfflineReturn {
        /// The document as this person left it
        var ownVersion: DocumentCopy?
        var refusals: [String] = []
    }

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
    static func sharing(of document: SharableDocument) -> DocumentSharing { sharing(of: document, name: SharingName.current) }

    private static func sharing(of document: SharableDocument, name: String) -> DocumentSharing {
        let sharing = DocumentSharing(document)
        let owner = SharedDocumentOwner(document.svgXmlDocument)
        owner.delegate = sharing
        let people = SharedPeopleOwner(name: SharingNetwork.displayName(name)) { [weak owner] in owner?.document }
        let send = { [weak sharing] (message: SharingMessage, name: String) in
            MainActor.assumeIsolated {
                guard let sharing else { return }
                if sharing.others[name] == nil { return sharing.host?.send(message, to: name) ?? () }
                sharing.deliver(message) { [weak sharing] in sharing?.others[name]?.receive($0) }
            }
        }
        owner.send = send
        owner.reasonToRefuse = { [weak people] in people?.reasonToRefuse($0, from: $1) }
        people.send = send
        let chat = SharedChatOwner(name: SharingNetwork.displayName(name))
        chat.send = send
        sharing.owner = owner
        sharing.people = people
        sharing.use(chat)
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
        let people = SharedPeopleFollower()
        let send = { [weak self, weak sharing] (message: SharingMessage) -> Void in
            MainActor.assumeIsolated { sharing?.deliver(message) { self?.receive($0, from: name) } }
        }
        follower.send = send
        people.send = send
        let chat = SharedChatFollower()
        chat.send = send
        sharing.follower = follower
        sharing.people = people
        sharing.use(chat)
        others[name] = sharing
        owner?.add(name, mayEdit: mayEdit)
        addPerson(name, name: "Copy \(others.count)", mayEdit: mayEdit)
        owner?.flush()
        sharing.start()
        return sharing
    }

    private var ownPeople: SharedPeopleOwner? { people as? SharedPeopleOwner }

    /// For the one in charge
    private func addPerson(_ id: String, name: String, mayEdit: Bool) {
        ownPeople?.add(id, name: name, mayEdit: mayEdit)
        (chat as? SharedChatOwner)?.add(id, name: name, color: color(of: id) ?? 1)
    }

    private func removePerson(_ id: String) {
        owner?.remove(id)
        ownPeople?.remove(id)
        (chat as? SharedChatOwner)?.remove(id)
    }

    /// For the one in charge
    private func receive(_ message: SharingMessage, from id: String) {
        switch message {
        case .activity, .pointer: ownPeople?.receive(message, from: id)
        case .say: (chat as? SharedChatOwner)?.receive(message, from: id)
        default: owner?.receive(message, from: id)
        }
    }

    /// From the one in charge
    private func receive(_ message: SharingMessage) {
        switch message {
        case .people, .pointers: (people as? SharedPeopleFollower)?.receive(message)
        case .chat: (chat as? SharedChatFollower)?.receive(message)
        default: follower?.receive(message)
        }
    }

    /// For the one in charge: the color of someone who has joined
    func color(of id: String) -> Int? { ownPeople?.color(of: id) }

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

    static var isOnThisMacOnly: Bool { UserDefaults.standard.bool(forKey: "SharingOnThisMacOnly") }

    /// True for the copy of a document that someone else shares
    @objc var isFollowing: Bool { follower != nil }

    /// Announces the document on the local network. The host asks before it lets anyone in.
    static func share(_ document: SharableDocument, name: String, port: UInt16? = nil, internet: SharingHost.InternetWay = .none) -> SharingHost? {
        if document.sharing?.owner == nil { document.sharing = sharing(of: document, name: name) }
        return document.sharing?.startHost(name: name, port: port, internet: internet)
    }

    private func startHost(name: String, port: UInt16?, internet: SharingHost.InternetWay) -> SharingHost {
        if let host { return host }
        let host = SharingHost(name: name, isOnThisMacOnly: Self.isOnThisMacOnly)
        host.title = { [weak self] in self?.document?.displayName ?? "" }
        host.didJoin = { [weak self] in
            if $0.mayEdit { self?.document?.protectFromOthers() }
            self?.owner?.add($0.id, mayEdit: $0.mayEdit)
            self?.addPerson($0.id, name: $0.name, mayEdit: $0.mayEdit)
            self?.owner?.flush()
        }
        host.didChange = { [weak self] in
            if $0.mayEdit { self?.document?.protectFromOthers() }
            self?.owner?.setMayEdit($0.mayEdit, for: $0.id)
            self?.ownPeople?.setMayEdit($0.mayEdit, for: $0.id)
        }
        host.didLeave = { [weak self] in self?.removePerson($0.id) }
        host.didReceive = { [weak self] in self?.receive($0, from: $1) }
        self.host = host
        host.isAnnounced = !Self.isOnThisMacOnly
        host.fixedPort = port
        if let answer = UserDefaults.standard.string(forKey: "SharingTestRouter") { host.makeRouterPort = { TestRouterPort(answer) } }
        host.setInternetWay(internet)
        host.start()
        return host
    }

    func stopHost() {
        chat?.flush()
        host?.end()
        host = nil
        guard others.isEmpty else { return }
        stop()
        document?.sharing = nil
    }

    /// For someone who has just joined. `openDocument` gets the first copy.
    /// `openCopy` opens another window with a title.
    static func follow(_ guest: SharingGuest, ownerName: String, openCopy: @escaping (String) -> SharableDocument? = { _ in nil }, openDocument: @escaping (XMLDocument) -> SharableDocument?) {
        let sharing = DocumentSharing(nil)
        let follower = SharedDocumentFollower()
        follower.delegate = sharing
        let people = SharedPeopleFollower()
        follower.send = { [weak guest] message in MainActor.assumeIsolated { guest?.send(message) } }
        people.send = follower.send
        let chat = SharedChatFollower()
        chat.send = follower.send
        follower.isConnected = { [weak guest] in MainActor.assumeIsolated { guest?.status == .joined } }
        follower.isReceiving = { [weak guest] in MainActor.assumeIsolated { guest?.isReceivingLargeMessage ?? false } }
        sharing.follower = follower
        sharing.people = people
        sharing.use(chat)
        sharing.guest = guest
        sharing.openDocument = openDocument
        sharing.openCopy = openCopy
        // Keeps this object until there is a document
        guest.didReceive = { sharing.receive($0) }
        guest.didEnd = { [weak sharing] in sharing?.guestDidEnd($0) }
        guest.didChangeConnection = { [weak sharing] in sharing?.showConnection() }
        sharing.ownerName = ownerName
        sharing.start()
    }

    private func showConnection() {
        guard let guest else { return }
        // Before a change to View Only
        if guest.status == .joined, let follower, follower.numberOfOfflineEdits > 0 {
            if offlineReturn?.refusals.isEmpty ?? true {
                offlineReturn = OfflineReturn(ownVersion: follower.document.flatMap { try? DocumentCopy($0) })
            }
            follower.didReturn()
        }
        document?.isViewOnly = !guest.mayEdit
        showStatus()
    }

    private func showStatus() {
        guard let guest else { return }
        var status = "Shared by \(ownerName)" + (guest.mayEdit ? "" : " – View Only")
        let count = follower?.numberOfOfflineEdits ?? 0
        let changes = count == 1 ? "1 change" : "\(count) changes"
        if guest.status == .returning {
            status += guest.mayEdit ? " – Offline" + (count > 0 ? ", \(changes) to send" : ", you can go on") : " – Reconnecting…"
        } else if count > 0 {
            status += " – Sending \(changes)…"
        }
        if status != document?.sharingStatus { document?.sharingStatus = status }
    }

    /// Tells the person when all changes that were made offline are in the shared document, or were refused.
    private func updateOfflineReturn() {
        showStatus()
        guard let ended = offlineReturn, guest?.status == .joined, follower?.numberOfOfflineEdits == 0 else { return }
        offlineReturn = nil
        guard !ended.refusals.isEmpty, let document, let window = document.windowForSheet else { return }
        let alert = NSAlert()
        alert.messageText = "Some of your offline changes do not fit anymore"
        alert.informativeText = "While you were offline, others changed the same things, or your permission has changed. "
            + "The shared document stays as it is there:\n\n" + EditUndoResult.message(ended.refusals)
            + "\n\nAll other changes of yours are in the shared document. Your version can be opened as a document of its own, to copy from it."
        alert.addButton(withTitle: "OK")
        if ended.ownVersion != nil { alert.addButton(withTitle: "Open My Version") }
        let title = "\(document.displayName ?? "") – my version"
        alert.beginSheetModal(for: window) { [openCopy] answer in
            guard answer == .alertSecondButtonReturn, let xml = try? ended.ownVersion?.makeDocument() else { return }
            openCopy(title)?.replaceSvgXmlDocument(byCopy: xml)
        }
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
            removePerson(name)
        }
        updateOwnActivity()
        people?.flush()     // before the edits of a drag
        if ticks.isMultiple(of: 20) {
            owner?.check()
            follower?.check()
            if follower != nil { updateOfflineReturn() }
            people?.check()
            chat?.check()
        } else {
            owner?.flush()
            follower?.flush()
            chat?.flush()
        }
        showOthers()
    }

    // MARK: - what each person does

    private func updateOwnActivity() {
        guard let document, let people else { return }
        if !document.isBusyWithDrag {
            dragged = DraggedElements()
            isDragRefused = false
        }
        guard let xml = document.svgXmlDocument else { return }
        if ticks.isMultiple(of: 5) {
            let selection = document.selectedElementIDs
            if selection != lastSelection {
                lastSelection = selection
                people.own.selection = Array(ElementHolds.outermost(selection, in: xml).prefix(SharedActivity.largestCount))
            }
        }
        let held = ElementHolds.limited(dragged.elements.union([elementInTextEditor].compactMap { $0 }), in: xml)
        if held != people.own.held { people.own.held = held }
        let parts = dragged.parts.filter { $0.key != elementInTextEditor }
        if parts != people.own.heldParts ?? [:] { people.own.heldParts = parts.isEmpty ? nil : parts }
    }

    /// The other person, if there was only one until now. Nobody else can have changed something then.
    @objc var nameOfOnlyOther: String? {
        guard idsOfOthers.count == 1 else { return nil }
        return people?.others.first?.name
    }

    private func showOthers() {
        guard let people, let document else { return }
        idsOfOthers.formUnion(people.others.map(\.id))
        if people.others.isEmpty {
            display?.remove()
            display = nil
            return
        }
        if display == nil, let canvas = document.canvasView, let window = document.windowForSheet {
            display = OthersDisplay(canvas, window: window) { [weak self] in self?.showChat() }
        }
        display?.show(people.others, ownColor: people.color)
        display?.showUnreadLines(unreadLines)
        display?.update(pointers: PointersOfOthers.areShown ? people.pointers : [:])
        people.ownPointer = display?.ownPointer
    }

    // MARK: - chat

    private func use(_ chat: SharedChat) {
        self.chat = chat
        chat.didChange = { [weak self] entry in MainActor.assumeIsolated { self?.chatDidChange(entry) } }
    }

    private func chatDidChange(_ entry: SharedChat.Entry?) {
        chatWindow?.update()
        guard let line = entry?.line, !line.isOwn else { return }
        if chatWindow?.isVisible != true {
            unreadLines += 1
            display?.showLine(line)
            NSSound(named: "Pop")?.play()
        }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: "\(line.name): \(line.text)", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    @objc func showChat() {
        guard let chat, let window = document?.windowForSheet else { return }
        let chatWindow = chatWindow ?? ChatWindow(chat, documentWindow: window)
        self.chatWindow = chatWindow
        unreadLines = 0
        display?.showLine(nil)
        chatWindow.show()
    }

    private func checkHolds(_ commands: [EditCommand], in xml: XMLDocument) throws {
        guard let document, let people else { return }
        let isDrag = document.isBusyWithDrag
        guard let error = ElementHolds.error(for: commands, people: people.others, in: xml) else {
            if isDrag && isDragRefused { throw CocoaError(.userCancelled) }
            if isDrag { dragged.add(commands, in: xml) }
            return
        }
        if isDrag {
            isDragRefused = true
            dragged = DraggedElements()
        }
        document.showRefusals([error.localizedDescription], texts: [])
        throw error
    }

    /// Nobody else can change the element until `endEditingText()`. Returns why it is not possible, or nil.
    @objc(beginEditingTextOfElement:)
    func beginEditingText(of id: String) -> String? {
        guard let people, let xml = document?.svgXmlDocument else { return nil }
        if let error = ElementHolds.error(for: [.remove(node: .element(id))], people: people.others, in: xml) { return error.localizedDescription }
        elementInTextEditor = id
        updateOwnActivity()
        people.flush()
        return nil
    }

    @objc func endEditingText() { elementInTextEditor = nil }

    /// Whether Undo has to wait, because someone else holds an element. Says so in the window.
    @objc(isUndoStepHeld:)
    func isHeld(_ step: EditUndoStep) -> Bool {
        guard let xml = document?.svgXmlDocument, let people,
              let error = ElementHolds.error(for: step.placedCommands, people: people.others, in: xml) else { return false }
        document?.showRefusals([error.localizedDescription], texts: [])
        return true
    }

    /// The copies stay as they are. Each one is an ordinary document then.
    @objc func stop() {
        endActivity()
        timer?.invalidate()
        timer = nil
        owner = nil
        follower = nil
        people = nil
        chatWindow?.sharingDidEnd()
        chat = nil
        display?.remove()
        display = nil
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
        do { try checkHolds(commands.commands, in: xml) } catch {
            // A drag has changed the canvas already
            if document?.isBusyWithDrag ?? false { document?.showUnchangedElements(of: commands) }
            throw error
        }
        var shared: [PlacedCommand] = []
        let isOffline = self.isOffline
        let inverse = EditCommandList(inverses: try EditCommand.apply(commands.commands, to: xml) { command, index in
            shared.append(PlacedCommand(sharing: command, in: xml, index: index, isOffline: isOffline))
        })
        if !commands.changeNothing(inverse: inverse) { didEdit(shared, inverse) }
        return inverse
    }

    /// Undo and Redo are edits too.
    @objc(takeBackEditStep:whileRedoing:)
    func takeBack(_ step: EditUndoStep, isRedoing: Bool) -> EditUndoResult? {
        guard let xml = document?.svgXmlDocument else { return nil }
        let result = step.takeBack(in: xml, sharing: true, isOffline: isOffline), undo = SharedUndo(step, isRedo: isRedoing)
        didEdit(result.shared, result.inverse, undo: undo, mustFit: result.mustFit)
        undo.didTakeBack(result)
        return result
    }

    private var isOffline: Bool { follower.map { !$0.isConnected() } ?? false }

    private func didEdit(_ commands: [PlacedCommand], _ inverse: EditCommandList, undo: SharedUndo? = nil, mustFit: Bool = false) {
        owner?.didEdit(commands)
        inverse.origin = follower?.didEdit(commands, inverse: inverse.commands, undo: undo, mustFit: mustFit)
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
            guest?.didReceive = { [weak self] in self?.receive($0) }
            showConnection()
        }
    }

    nonisolated func sharedDocumentDidRefuse(_ reasons: [String], texts: [String]) {
        MainActor.assumeIsolated {
            refusals += reasons
            if offlineReturn != nil {
                for reason in reasons where !offlineReturn!.refusals.contains(reason) { offlineReturn!.refusals.append(reason) }
                return
            }
            document?.showRefusals(reasons, texts: texts)
            NSLog("Shared document: %@", reasons.joined(separator: " "))
        }
    }

    nonisolated func sharedDocumentDidNotUndo(_ undos: [SharedUndo], reason: String?) {
        MainActor.assumeIsolated { document?.didNotUndo(undos, reason: reason) }
    }

    nonisolated var sharedDocumentIsBusy: Bool {
        MainActor.assumeIsolated { document?.isBusyWithDrag ?? false }
    }

    nonisolated var sharedDocumentTakesEdits: Bool {
        MainActor.assumeIsolated { document?.isReadyForEditsOfOthers ?? false }
    }
}
