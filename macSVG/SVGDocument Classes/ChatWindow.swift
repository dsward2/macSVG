//
//  ChatWindow.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import SwiftUI

/// Whether the canvas shows where the others point
@MainActor
enum PointersOfOthers {
    static var areShown: Bool {
        get { UserDefaults.standard.object(forKey: "ShowsPointersOfOthers") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "ShowsPointersOfOthers") }
    }
}

/// The chat of a shared document. The window stays in front of the document, and moves with it.
@MainActor
@Observable
final class ChatWindow: NSObject, NSWindowDelegate {
    fileprivate private(set) var entries: [SharedChat.Entry]
    fileprivate private(set) var waiting: [String]
    /// False after the end of sharing. What was written can still be read and copied.
    fileprivate private(set) var isShared = true
    fileprivate var draft = ""
    fileprivate var showsPointers = PointersOfOthers.areShown {
        didSet { PointersOfOthers.areShown = showsPointers }
    }

    /// Counts how often the window became the one for typing
    fileprivate private(set) var activations = 0

    @ObservationIgnored private let chat: SharedChat
    @ObservationIgnored private let panel: NSPanel
    @ObservationIgnored private weak var documentWindow: NSWindow?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private let typingUndoManager = UndoManager()

    init(_ chat: SharedChat, documentWindow: NSWindow) {
        self.chat = chat
        self.documentWindow = documentWindow
        entries = chat.entries
        waiting = chat.waiting
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 300, height: 360), styleMask: [.titled, .closable, .resizable, .utilityWindow],
                        backing: .buffered, defer: true)
        super.init()
        panel.delegate = self       // before the contents: they ask for the Undo manager, and the window keeps the answer
        panel.contentViewController = NSHostingController(rootView: ChatView(chat: self))
        panel.setContentSize(NSSize(width: 300, height: 360))
        panel.contentMinSize = NSSize(width: 220, height: 200)
        panel.title = "Chat"
        panel.isFloatingPanel = false       // not above other apps
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        observer = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: documentWindow, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        let frame = documentWindow.frame
        panel.setFrameTopLeftPoint(NSPoint(x: frame.maxX - panel.frame.width - 24, y: frame.maxY - 90))
    }

    var isVisible: Bool { panel.isVisible }

    func show() {
        // One that is left from sharing the document before
        for case let old as ChatWindow in documentWindow?.childWindows?.map(\.delegate) ?? [] where !old.isShared { old.close() }
        if panel.parent == nil { documentWindow?.addChildWindow(panel, ordered: .above) }
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel.close()
        forget()
    }

    /// The panel and its contents would keep each other.
    private func forget() {
        observer.map(NotificationCenter.default.removeObserver)
        observer = nil
        panel.contentViewController = nil
    }

    func update() {
        entries = chat.entries
        waiting = chat.waiting
    }

    func sharingDidEnd() {
        update()
        isShared = false
        if !isVisible { forget() }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if !(panel.firstResponder is NSText) { activations += 1 }
    }

    func windowWillClose(_ notification: Notification) {
        panel.parent?.removeChildWindow(panel)
        if !isShared { DispatchQueue.main.async { self.forget() } }
    }

    /// Undo and Redo in this window are for the drawing, except while someone types
    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        if let text = window.firstResponder as? NSText, text.isEditable { return typingUndoManager }
        return documentWindow?.undoManager ?? typingUndoManager
    }

    fileprivate func send() {
        guard isShared, chat.say(draft) else { return }
        chat.flush()
        draft = ""
    }
}

private struct ChatView: View {
    @Bindable var chat: ChatWindow
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(spacing: 0) {
            lines
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                if chat.isShared {
                    HStack(alignment: .bottom) {
                        TextField("Message", text: $chat.draft, prompt: Text("Message to everyone"), axis: .vertical)
                            .labelsHidden()
                            .lineLimit(1...5)
                            .focused($isTyping)
                            .onSubmit(send)
                        Button("Send", action: send)
                            .disabled(chat.draft.allSatisfy(\.isWhitespace))
                    }
                    Toggle("Show where others point", isOn: $chat.showsPointers)
                        .controlSize(.small)
                } else {
                    Text("The document is not shared anymore. macSVG does not save the chat.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
        }
        .frame(minWidth: 220, minHeight: 200)
        .onAppear { isTyping = true }
        .onChange(of: chat.activations) { startTyping() }
    }

    private func send() {
        chat.send()
        startTyping()       // Return ends it
    }

    private func startTyping() {
        isTyping = false
        DispatchQueue.main.async { isTyping = true }
    }

    private var lines: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    ForEach(chat.entries) { LineView(line: $0.line, date: $0.date) }
                    ForEach(Array(chat.waiting.enumerated()), id: \.offset) { _, text in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sending…").font(.caption)
                            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(.secondary)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .overlay {
                if chat.entries.isEmpty && chat.waiting.isEmpty {
                    Text("Everyone who has this document open can read what you write. People who join later see only new messages.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: chat.entries.last?.id) { reader.scrollTo("end", anchor: .bottom) }
            .onChange(of: chat.waiting.count) { reader.scrollTo("end", anchor: .bottom) }
            .onAppear { reader.scrollTo("end", anchor: .bottom) }
        }
    }
}

private struct LineView: View {
    let line: ChatLine
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(Color(nsColor: PersonColor.color(line.color))).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(verbatim: line.isOwn ? "You" : line.name).fontWeight(.semibold).lineLimit(1)
                Text(date, style: .time).foregroundStyle(.secondary)
            }
            .font(.caption)
            Text(verbatim: line.text).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }
}
