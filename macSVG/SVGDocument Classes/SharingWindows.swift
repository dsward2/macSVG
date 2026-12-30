//
//  SharingWindows.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import Network
import Observation
import SwiftUI

/// The name that others see. It starts as the name of the Mac.
@MainActor
enum SharingName {
    static var current: String {
        get { UserDefaults.standard.string(forKey: "SharingName") ?? Host.current().localizedName ?? "Mac" }
        set { UserDefaults.standard.set(newValue, forKey: "SharingName") }
    }
}

/// For people who set up the router themselves. macSVG does not remember that others may join from the internet.
@MainActor
private enum SharingPort {
    static let usual = 8475

    static var current: String {
        get { UserDefaults.standard.string(forKey: "SharingPort") ?? String(usual) }
        set { UserDefaults.standard.set(newValue, forKey: "SharingPort") }
    }

    static var address: String {
        get { UserDefaults.standard.string(forKey: "SharingInternetAddress") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "SharingInternetAddress") }
    }

    static var way: ShareWindow.Way {
        get { UserDefaults.standard.string(forKey: "SharingInternetWay").flatMap(ShareWindow.Way.init) ?? .router }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "SharingInternetWay") }
    }

    static var relayAddress: String {
        get { UserDefaults.standard.string(forKey: "SharingRelayAddress") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "SharingRelayAddress") }
    }

    /// Only allows using the relay. It does not protect any document.
    static var relayKey: String {
        get { UserDefaults.standard.string(forKey: "SharingRelayKey") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "SharingRelayKey") }
    }
}

// MARK: - Share Document

/// The window of the one who shares a document: the invitation code, and who may join.
@MainActor
@Observable
@objc(MacSVGShareWindow)
final class ShareWindow: NSObject, NSWindowDelegate {
    @ObservationIgnored private static var open: [ShareWindow] = []

    @ObservationIgnored private weak var document: SharableDocument?
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let typingUndoManager = UndoManager()
    fileprivate var host: SharingHost?
    var name = SharingName.current
    var allowsInternet = false
    enum Way: String { case router, manual, relay }

    var way = SharingPort.way
    var relayAddress = SharingPort.relayAddress
    var relayKey = SharingPort.relayKey
    var port = SharingPort.current
    var address = SharingPort.address

    fileprivate var usesFixedPort: Bool { allowsInternet && way == .manual }

    /// Ports below 1024 are for the system.
    fileprivate var fixedPort: UInt16? {
        UInt16(port.trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 1024 ? $0 : nil }
    }

    fileprivate var isAddressValid: Bool {
        address.allSatisfy(\.isWhitespace) || SharingHost.outsideAddress(address, port: 1024) != nil
    }

    var canStart: Bool {
        !name.allSatisfy(\.isWhitespace) && (!usesFixedPort || fixedPort != nil && isAddressValid)
            && (!usesRelay || SharingRelay.endpoint(relayAddress) != nil && SharingRelay.isKey(relayKey))
    }

    fileprivate var usesRelay: Bool { allowsInternet && way == .relay }

    @objc(showForDocument:)
    static func show(for document: SharableDocument) {
        if document.sharing?.isFollowing ?? false {
            let alert = NSAlert()
            alert.messageText = "This document is shared by someone else"
            alert.informativeText = "To share it yourself, save a copy, and open that."
            if let window = document.windowForSheet { alert.beginSheetModal(for: window) } else { alert.runModal() }
            return
        }
        let share = open.first { $0.document === document } ?? ShareWindow(document)
        share.window?.makeKeyAndOrderFront(nil)
    }

    private init(_ document: SharableDocument) {
        self.document = document
        super.init()
        let window = NSWindow(contentViewController: NSHostingController(rootView: ShareView(share: self)))
        window.title = "Share “\(document.displayName ?? "")”"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.delegate = self
        window.center()
        self.window = window
        Self.open.append(self)

        // Closing this window does not stop sharing. Share Document shows it again.
        observe(window) { $0.host == nil ? $0.forget() : () }
        if let documentWindow = document.windowForSheet {
            observe(documentWindow) {
                $0.window?.close()
                $0.forget()
            }
        }
    }

    /// Undo and Redo in this window are for the drawing, except while someone types the name
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        if let text = window.firstResponder as? NSText, text.isEditable { return typingUndoManager }
        return document?.windowForSheet?.undoManager ?? typingUndoManager
    }

    private func observe(_ window: NSWindow, _ action: @escaping @MainActor (ShareWindow) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        })
    }

    private func forget() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        Self.open.removeAll { $0 === self }
    }

    func start() {
        guard let document, canStart else { return }
        SharingName.current = name
        if allowsInternet { SharingPort.way = way }
        if usesRelay {
            SharingPort.relayAddress = relayAddress
            SharingPort.relayKey = relayKey
        }
        if usesFixedPort {
            SharingPort.current = port
            SharingPort.address = address
        }
        let internet: SharingHost.InternetWay = switch way {
        case _ where !allowsInternet: .none
        case .router: .router
        case .manual: .manual(address: address)
        case .relay: .relay(address: relayAddress, key: relayKey)
        }
        host = DocumentSharing.share(document, name: name, port: usesFixedPort ? fixedPort : nil, internet: internet)
        host?.didAsk = { [weak self] _ in
            // In front, but not the key window: what someone types must not answer the question
            self?.window?.orderFront(nil)
            NSApp.requestUserAttention(.criticalRequest)
            NSSound(named: "Ping")?.play()
        }
    }

    func color(of id: String) -> Int? { document?.sharing?.color(of: id) }

    func stop() {
        document?.sharing?.stopHost()
        host = nil
    }
}

private struct ShareView: View {
    @Bindable var share: ShareWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let host = share.host { HostView(host: host, stop: share.stop, color: share.color) } else { start }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .fixedSize()
    }

    @ViewBuilder private var start: some View {
        Text("Others on the same local network or VPN can join and see your changes as you make them. You decide about each person.")
            .fixedSize(horizontal: false, vertical: true)
        LabeledContent("Your name:") { TextField("Your name", text: $share.name).labelsHidden() }
        Text("Anyone on the network can see this name, but not the name of the document.")
            .font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        Toggle("Allow people on the internet", isOn: $share.allowsInternet)
        if share.allowsInternet { internet }
        HStack {
            Spacer()
            Button("Start Sharing", action: share.start)
                .keyboardShortcut(.defaultAction)
                .disabled(!share.canStart)
        }
    }

    private var note: String {
        switch share.way {
        case .router: "The port is closed again when you stop sharing or quit macSVG."
        case .manual: "The router must pass this TCP port on to this Mac. macSVG accepts connections only while you share."
        case .relay: "A relay is a small program on a computer that everyone can reach. It prints its key when it starts. It passes on what you send, but cannot read it."
        }
    }

    @ViewBuilder private var internet: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Router", selection: $share.way) {
                Text("macSVG opens a port in the router").tag(ShareWindow.Way.router)
                Text("I have opened a port in the router myself").tag(ShareWindow.Way.manual)
                Text("Use a relay").tag(ShareWindow.Way.relay)
            }
            .pickerStyle(.radioGroup).labelsHidden()
            if share.way == .relay {
                LabeledContent("Relay address:") {
                    TextField("Relay address", text: $share.relayAddress, prompt: Text("relay.example.com")).labelsHidden()
                }
                if !share.relayAddress.isEmpty, SharingRelay.endpoint(share.relayAddress) == nil {
                    Text("This is not an address.").font(.callout).foregroundStyle(.red)
                }
                LabeledContent("Access key:") { TextField("Access key", text: $share.relayKey).labelsHidden() }
                if !share.relayKey.isEmpty, !SharingRelay.isKey(share.relayKey) {
                    Text("The key has at least \(SharingRelay.shortestKey) letters and digits.").font(.callout).foregroundStyle(.red)
                }
            }
            if share.way == .manual {
                LabeledContent("Port:") { TextField("Port", text: $share.port).labelsHidden().frame(width: 80) }
                if share.fixedPort == nil {
                    Text("Use a number from 1024 to 65535.").font(.callout).foregroundStyle(.red)
                }
                LabeledContent("Internet address:") {
                    TextField("Internet address", text: $share.address, prompt: Text("Ask the router")).labelsHidden()
                }
                if !share.isAddressValid { Text("This is not an address.").font(.callout).foregroundStyle(.red) }
            }
            Text(note)
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 20)
    }
}

private struct HostView: View {
    let host: SharingHost
    let stop: () -> Void
    let color: (String) -> Int?

    var body: some View {
        switch host.status {
        case .starting: Text("Starting…")
        case let .failed(reason): Text(reason).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        case .ended: Text("Not shared")
        case let .ready(port): invitation(port)
        }
        Divider()
        if host.people.isEmpty {
            Text("Nobody has joined yet.").foregroundStyle(.secondary)
        }
        ForEach(host.people) { PersonView(host: host, person: $0, color: color($0.id)) }
        if let problem = host.problem { Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
        Divider()
        HStack {
            Text("Everyone keeps a copy when you stop.").font(.callout).foregroundStyle(.secondary)
            Spacer()
            Button("Stop Sharing", action: stop)
        }
    }

    @ViewBuilder private func invitation(_ port: UInt16) -> some View {
        Text("Send this invitation code to the people who may ask to join:")
        HStack {
            Text(host.code.text).font(.title2.monospaced()).textSelection(.enabled)
                .accessibilityLabel("Invitation code")
                .accessibilityValue(host.code.text)
            Spacer()
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(host.code.text, forType: .string)
            }
            Button("New Code", action: host.makeNewCode)
                .help("The old code stops working, and links with it too. Those who have joined stay.")
        }
        let link = SharingInvitation(code: host.code, name: host.announcedName, addresses: addresses(port)).url
        HStack {
            Text("Or send a link:")
            Spacer()
            ShareLink("Invite…", item: link)
                .help("Send the link with AirDrop, Messages or Mail")
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link.absoluteString, forType: .string)
            }
        }
        VStack(alignment: .leading, spacing: 2) {
            Text("In the list, this Mac is “\(host.announcedName)”.")
            Text("If the list is empty, or on a VPN, people can type the address:")
            ForEach(LocalAddress.all, id: \.self) {
                Text("\($0.address):\(String(port))" + ($0.isVPN ? " (VPN)" : "")).textSelection(.enabled)
            }
        }
        .font(.callout).foregroundStyle(.secondary)
        internet
    }

    /// A link can only have numbers, so an internet address with a name is left out.
    private func addresses(_ port: UInt16) -> [String] {
        let local = LocalAddress.all.map { "\($0.address):\(port)" }
        guard case let .open(address) = host.internetStatus, SharingNetwork.endpoint(address: address, allowsNames: false) != nil else { return local }
        return [address] + local
    }

    @ViewBuilder private var internet: some View {
        VStack(alignment: .leading, spacing: 4) {
            if host.internetWay == .none || host.internetWay == .router {
                Toggle("Allow people on the internet", isOn: Binding(get: { host.internetWay != .none },
                                                                    set: { host.setInternetWay($0 ? .router : .none) }))
            }
            switch host.internetStatus {
            case .off: EmptyView()
            case .asking: Text(host.usesRelay ? "Asking the relay…" : "Asking the router…").font(.callout).foregroundStyle(.secondary)
            case let .open(address):
                let isInLink = SharingNetwork.endpoint(address: address, allowsNames: false) != nil
                Text(isInLink ? "People on the internet can use the link, or type the address:"
                     : "People on the internet need the code and this address. The link cannot contain it, because it is not a number.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Text(address).font(.callout).textSelection(.enabled)
            case let .failed(reason): Text(reason).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PersonView: View {
    let host: SharingHost
    let person: SharingHost.Person
    /// The color of the outlines on the canvas
    let color: Int?

    var body: some View {
        if person.state == .asking {
            VStack(alignment: .leading, spacing: 6) {
                Text("“\(person.name)” wants to join.").fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
                if let address = person.internetAddress {
                    Text("From the internet, address \(address)").font(.callout).foregroundStyle(.secondary)
                }
                HStack {
                    Button("View Only") { host.accept(person.id, mayEdit: false) }
                    Button("Can Edit") { host.accept(person.id, mayEdit: true) }
                    Spacer()
                    Button("Decline") { host.decline(person.id) }
                }
            }
        } else {
            HStack {
                if let color { Circle().fill(Color(nsColor: PersonColor.color(color))).frame(width: 10, height: 10).accessibilityHidden(true) }
                Text(person.name).lineLimit(1).truncationMode(.middle)
                if person.state == .away { Text("Offline").foregroundStyle(.secondary).help("The changes of \(person.name) come when the connection is back.") }
                Spacer()
                Picker("Permission", selection: Binding(get: { person.mayEdit }, set: { host.setMayEdit($0, for: person.id) })) {
                    Text("View Only").tag(false)
                    Text("Can Edit").tag(true)
                }
                .labelsHidden().fixedSize()
                Button("Remove") { host.remove(person.id) }
                    .help("Also makes a new invitation code")
            }
        }
    }
}

/// An IPv4 address of this Mac that others can type
private struct LocalAddress: Hashable {
    var address: String
    var isVPN: Bool

    @MainActor static var all: [LocalAddress] {
        if DocumentSharing.isOnThisMacOnly { return [LocalAddress(address: "127.0.0.1", isVPN: false)] }
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        var result: [LocalAddress] = []
        for item in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let item = item?.pointee, let address = item.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
                  item.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            let interface = String(cString: item.ifa_name)
            let isVPN = ["utun", "ipsec", "ppp", "tun", "tap", "wg"].contains { interface.hasPrefix($0) }
            guard isVPN || interface.hasPrefix("en") else { continue }
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let found = LocalAddress(address: String(cString: name), isVPN: isVPN)
            if !found.address.hasPrefix("169.254."), !result.contains(found) { result.append(found) }
        }
        return result.filter { !$0.isVPN } + result.filter(\.isVPN)
    }
}

// MARK: - Join Shared Document

/// The window for someone who wants to join
@MainActor
@Observable
@objc(MacSVGJoinWindow)
final class JoinWindow: NSObject {
    @ObservationIgnored private static var current: JoinWindow?

    let browser = SharingBrowser()
    var selection: NWEndpoint?
    enum Way { case list, address, link }

    var way = Way.list
    var address = ""
    var link = ""
    var code = ""
    var name = SharingName.current
    private(set) var guest: SharingGuest?
    private(set) var isReceiving = false
    private(set) var problem: String?

    @ObservationIgnored private let opener: (String) -> SharableDocument?
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var observer: NSObjectProtocol?

    @objc(showWithOpener:)
    static func show(opener: @escaping (String) -> SharableDocument?) {
        let join = current ?? JoinWindow(opener)
        current = join
        join.window?.makeKeyAndOrderFront(nil)
    }

    /// For someone who has clicked an invitation. The link can come from anywhere, so nothing is connected yet.
    @objc(showInvitation:opener:)
    static func show(invitation link: String, opener: @escaping (String) -> SharableDocument?) {
        show(opener: opener)
        guard let join = current, join.guest == nil else { return }
        join.way = .link
        join.link = link
        join.problem = nil
    }

    private init(_ opener: @escaping (String) -> SharableDocument?) {
        self.opener = opener
        super.init()
        let window = NSWindow(contentViewController: NSHostingController(rootView: JoinView(join: self)))
        window.title = "Join Shared Document"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.center()
        self.window = window
        observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.didClose() }
        }
        if DocumentSharing.isOnThisMacOnly { way = .address } else { browser.start() }
    }

    private func didClose() {
        cancel()
        browser.stop()
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        if Self.current === self { Self.current = nil }
    }

    /// The selected Mac, if it is still there
    private var selected: SharingBrowser.Found? { browser.found.first { $0.endpoint == selection } }

    var invitation: SharingInvitation? { SharingInvitation(link: link) }

    var canJoin: Bool {
        guard guest == nil, !name.allSatisfy(\.isWhitespace) else { return false }
        return switch way {
        case .list: selected != nil && !code.isEmpty
        case .address: SharingNetwork.endpoint(address: address) != nil && !code.isEmpty
        case .link: invitation != nil
        }
    }

    func start() {
        guard canJoin else { return }
        let endpoints: [NWEndpoint], owner: String
        switch way {
        case .list:
            endpoints = selected.map { [$0.endpoint] } ?? []
            owner = selected?.name ?? ""
        case .address:
            endpoints = SharingNetwork.endpoint(address: address).map { [$0] } ?? []
            owner = address
        case .link:
            endpoints = invitation?.endpoints(usesBonjour: !DocumentSharing.isOnThisMacOnly) ?? []
            owner = invitation.map { SharingNetwork.displayName($0.name) } ?? ""
        }
        guard let code = way == .link ? invitation?.code : InvitationCode(typed: code) else {
            problem = "This is not an invitation code. It has 16 letters and digits, such as K7QF-2MXD-9TRA-HW3P."
            return
        }
        SharingName.current = name
        problem = nil
        let guest = SharingGuest(endpoints, code: code, name: name, isOnThisMacOnly: DocumentSharing.isOnThisMacOnly)
        guest.didEnd = { [weak self] in self?.didFail($0) }
        guest.didJoin = { [weak self, weak guest] in
            guard let self, let guest else { return }
            self.isReceiving = true
            DocumentSharing.follow(guest, ownerName: owner, openCopy: self.opener) { [weak self] _ in
                guard let self else { return nil }
                let document = self.opener(guest.title)
                self.guest = nil        // the document has it now
                self.window?.close()
                return document
            }
            // Until there is a document, a problem belongs in this window
            let didEnd = guest.didEnd
            guest.didEnd = { [weak self] reason in
                didEnd(reason)
                self?.didFail(reason)
            }
        }
        self.guest = guest
        guest.start()
    }

    func cancel() {
        guest?.leave()
        guest = nil
        isReceiving = false
    }

    private func didFail(_ reason: String) {
        guard guest != nil else { return }
        guest = nil
        isReceiving = false
        problem = reason
    }

    var progress: String? {
        guard let guest else { return nil }
        if isReceiving { return "Receiving the document…" }
        return guest.status == .asking ? "Waiting for the owner to let you in…" : "Connecting…"
    }
}

private struct JoinView: View {
    @Bindable var join: JoinWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Group {
                Picker("Find the document by", selection: $join.way) {
                    Text("List").tag(JoinWindow.Way.list)
                    Text("Address").tag(JoinWindow.Way.address)
                    Text("Link").tag(JoinWindow.Way.link)
                }
                .pickerStyle(.segmented)
                switch join.way {
                case .list: list
                case .address:
                    LabeledContent("Address:") { TextField("Address", text: $join.address, prompt: Text("192.168.1.20:50123")).labelsHidden() }
                case .link:
                    LabeledContent("Invitation link:") {
                        TextField("Invitation link", text: $join.link, prompt: Text("macsvg://join…")).labelsHidden()
                    }
                    if let invitation = join.invitation {
                        Text("“\(SharingNetwork.displayName(invitation.name))” invites you to a shared document. Join only if you know who sent this.")
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !join.link.isEmpty {
                        Text("This is not an invitation link, or a part of it is missing.").foregroundStyle(.red)
                    }
                }
                if join.way != .link {
                    LabeledContent("Invitation code:") {
                        TextField("Invitation code", text: $join.code, prompt: Text("XXXX-XXXX-XXXX-XXXX"))
                            .labelsHidden().font(.body.monospaced())
                    }
                }
                LabeledContent("Your name:") { TextField("Your name", text: $join.name).labelsHidden() }
            }
            .disabled(join.guest != nil)

            if let problem = join.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if let progress = join.progress {
                    ProgressView().controlSize(.small)
                    Text(progress).foregroundStyle(.secondary)
                }
                Spacer()
                if join.guest != nil {
                    Button("Cancel", action: join.cancel).keyboardShortcut(.cancelAction)
                } else {
                    // Return must not accept a link that a web page has opened
                    Button("Join", action: join.start).keyboardShortcut(join.way == .link ? nil : .defaultAction).disabled(!join.canJoin)
                }
            }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
        .fixedSize()
    }

    private var list: some View {
        List(join.browser.found, selection: $join.selection) { Text($0.name).lineLimit(1) }
            .frame(height: 110)
            .overlay {
                if join.browser.found.isEmpty {
                    Text(join.browser.problem ?? "Looking for Macs that share a document…")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                        .allowsHitTesting(false)
                }
            }
    }
}
