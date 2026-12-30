//
//  DocumentSize.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// The length that the document would have as a file, for the title of its window.
///
/// Writing the whole document as text just to count it takes too long for a large drawing, and XML nodes can only be
/// used on the main thread. So the main thread only collects the texts, a few milliseconds at a time and not before the
/// document has been left alone for a moment. Another thread counts them.
@MainActor
@objc(MacSVGDocumentSize)
final class DocumentSize: NSObject {
    /// Such as "24 KB", as the Finder counts. nil until it is known.
    @objc private(set) var text: String?

    /// How long the document must be left alone, and how long to wait at most if it never is
    var quietTime: TimeInterval = 1
    var longestWait: TimeInterval = 5

    /// The longest time that a turn on the main thread takes, and the time between two turns
    private static let turnTime: TimeInterval = 0.002
    private static let pause: TimeInterval = 0.02

    private let document: () -> XMLDocument?
    private let didChange: () -> Void
    private var timer: Timer?
    private var firstChange: TimeInterval?      // since the last count began
    private var lastChange: TimeInterval = 0
    private var reader: DocumentTextReader?     // nil if no count is under way
    private var counter = ByteCounter()
    private var countID = 0

    /// `didChange` is called when there is another text
    @objc init(document: @escaping () -> XMLDocument?, didChange: @escaping () -> Void) {
        self.document = document
        self.didChange = didChange
    }

    /// Call this after every change. It costs next to nothing, also many times during a drag.
    @objc func documentDidChange() {
        let now = ProcessInfo.processInfo.systemUptime
        lastChange = now
        firstChange = firstChange ?? now
        if reader != nil {      // what was collected is out of date
            stopReading()
        }
        if timer == nil {
            wait(quietTime)
        }
    }

    /// Call this when the window closes
    @objc func stop() {
        stopReading()
        firstChange = nil
    }

    private func stopReading() {
        timer?.invalidate()
        timer = nil
        reader = nil
        countID += 1
    }

    // In the default mode only, so that nothing happens while the mouse drags something or a menu is open
    private func wait(_ time: TimeInterval) {
        let timer = Timer(timeInterval: time, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.takeTurn() }
        }
        timer.tolerance = time / 10
        self.timer = timer
        RunLoop.main.add(timer, forMode: .default)
    }

    private func takeTurn() {
        timer = nil
        let now = ProcessInfo.processInfo.systemUptime
        if reader == nil {
            guard let firstChange else { return }
            let remaining = min(lastChange + quietTime, firstChange + longestWait) - now
            if remaining > 0.01 {
                wait(remaining)
                return
            }
            guard let document = document() else { return }
            self.firstChange = nil
            reader = DocumentTextReader(document)
            counter = ByteCounter()
            countID += 1
        }
        guard let reader else { return }

        let isComplete = reader.read(until: now + Self.turnTime)
        let pieces = reader.takePieces()
        let counter = counter, id = countID
        ByteCounter.queue.async { [weak self] in
            counter.add(pieces)
            if isComplete {
                let count = counter.count
                DispatchQueue.main.async { self?.show(count, id: id) }
            }
        }
        if isComplete {
            self.reader = nil
        } else {
            wait(Self.pause)
        }
    }

    private func show(_ count: Int, id: Int) {
        guard id == countID else { return }     // the window has closed, or a newer count has begun
        let newText = Self.text(forByteCount: count)
        if newText != text {
            text = newText
            didChange()
        }
    }

    nonisolated static func text(forByteCount count: Int) -> String {
        let kilobytes = max(1, Int((Double(count) / 1000).rounded()))
        return kilobytes.formatted() + " KB"
    }
}

/// The parts of a document's text, whose bytes are still to be counted
struct TextPieces: @unchecked Sendable {        // the strings are never changed
    var countedBytes = 0
    var written: [NSString] = []    // parts of the document as they are in the file, but with the macsvgids
    var plain: [NSString] = []      // as they are in the file
    var values: [NSString] = []     // of attributes: some characters are longer in the file
}

/// Goes through a document in the order of the file, and can stop after any part of it.
///
/// It lets macOS write small elements with all that is in them. That is quick, and only this way the spaces and line ends
/// between the elements are counted: macOS keeps them where no property shows them. Those around an element that is too
/// large for this are missed, which is less than one percent.
@MainActor
final class DocumentTextReader {
    private var pieces = TextPieces()
    private var levels: [(nodes: [XMLNode], next: Int)]

    init(_ document: XMLDocument) {
        levels = [(document.children ?? [], 0)]
        pieces.countedBytes = "<?xml version=\"\" encoding=\"\"?>".utf8.count
        pieces.plain = [(document.version ?? "1.0") as NSString, (document.characterEncoding ?? "UTF-8") as NSString]
        if document.isStandalone {
            pieces.countedBytes += " standalone=\"yes\"".utf8.count
        }
        if let dtd = document.dtd {
            pieces.countedBytes += "\n<!DOCTYPE >\n".utf8.count
            pieces.plain.append((dtd.name ?? "") as NSString)
            if let publicID = dtd.publicID, !publicID.isEmpty {
                pieces.countedBytes += " PUBLIC \"\"".utf8.count
                pieces.plain.append(publicID as NSString)
            } else if let systemID = dtd.systemID, !systemID.isEmpty {
                pieces.countedBytes += " SYSTEM".utf8.count
            }
            if let systemID = dtd.systemID, !systemID.isEmpty {
                pieces.countedBytes += " \"\"".utf8.count
                pieces.plain.append(systemID as NSString)
            }
            if let declarations = dtd.children, !declarations.isEmpty {
                pieces.countedBytes += " [\n]".utf8.count + declarations.count * "    \n".utf8.count
                pieces.plain += declarations.map { $0.xmlString as NSString }
            }
        }
    }

    /// Returns true when it has read everything. It reads at least one part.
    func read(until end: TimeInterval) -> Bool {
        while let level = levels.last {
            if level.next == level.nodes.count {
                levels.removeLast()
                continue
            }
            levels[levels.count - 1].next += 1
            autoreleasepool { add(level.nodes[level.next]) }
            if ProcessInfo.processInfo.systemUptime >= end {
                break
            }
        }
        return levels.isEmpty
    }

    func takePieces() -> TextPieces {
        defer { pieces = TextPieces() }
        return pieces
    }

    private static let mostNodes = 40
    private static let longestValue = 50_000    // such as an embedded picture

    /// If the node can be written at once. `room` is the number of nodes that still may be in it.
    private static func isSmall(_ node: XMLNode, room: inout Int) -> Bool {
        room -= 1
        guard room >= 0 else { return false }
        guard let element = node as? XMLElement else { return true }
        guard room >= element.childCount else { return false }
        for attribute in element.attributes ?? []
        where ((attribute.stringValue ?? "") as NSString).length > longestValue {
            return false
        }
        for child in element.children ?? [] where !isSmall(child, room: &room) {
            return false
        }
        return true
    }

    private func add(_ node: XMLNode) {
        var room = Self.mostNodes
        guard let element = node as? XMLElement, !Self.isSmall(element, room: &room) else {
            pieces.written.append(node.xmlString(options: .nodePreserveCDATA) as NSString)
            return
        }
        let name = (element.name ?? "") as NSString
        pieces.plain.append(name)
        pieces.plain.append(name)
        pieces.countedBytes += 5                // <a></a>

        for namespace in element.namespaces ?? [] {
            let prefix = namespace.name ?? ""
            add(name: prefix.isEmpty ? "xmlns" : "xmlns:" + prefix, value: namespace.stringValue)
        }
        for attribute in element.attributes ?? [] where attribute.name != "macsvgid" {
            add(name: attribute.name ?? "", value: attribute.stringValue)
        }
        if let children = element.children, !children.isEmpty {
            levels.append((children, 0))
        }
    }

    private func add(name: String, value: String?) {
        pieces.countedBytes += 4                // the space, = and the quotation marks
        pieces.plain.append(name as NSString)
        pieces.values.append((value ?? "") as NSString)
    }
}

/// Counts the bytes, on its queue
final class ByteCounter: @unchecked Sendable {
    static let queue = DispatchQueue(label: "com.arkphone.macsvg.document-size", qos: .utility)

    private(set) var count = 0

    func add(_ pieces: TextPieces) {
        count += pieces.countedBytes
        for text in pieces.written {
            autoreleasepool { count += Self.lengthWithoutMacsvgids(text) }
        }
        for text in pieces.plain {
            count += text.lengthOfBytes(using: String.Encoding.utf8.rawValue)
        }
        for value in pieces.values {
            autoreleasepool { count += Self.lengthInFile(value) }
        }
    }

    static func lengthWithoutMacsvgids(_ text: NSString) -> Int {
        guard let data = text.data(using: String.Encoding.utf8.rawValue) else { return 0 }
        var count = data.count
        var position = data.startIndex
        while let start = data.range(of: macsvgidStart, in: position..<data.endIndex),
              let end = data[start.upperBound...].firstIndex(of: UInt8(ascii: "\"")) {
            position = end + 1
            count -= position - start.lowerBound
        }
        return count
    }

    private static let macsvgidStart = Data(" macsvgid=\"".utf8)

    /// With &amp; &lt; &gt; and &quot; for the characters that cannot be in a value
    static func lengthInFile(_ value: NSString) -> Int {
        guard let data = value.data(using: String.Encoding.utf8.rawValue) else { return 0 }
        return data.withUnsafeBytes { bytes in
            var count = bytes.count
            for byte in bytes {
                switch byte {
                case UInt8(ascii: "&"): count += 4
                case UInt8(ascii: "<"), UInt8(ascii: ">"): count += 3
                case UInt8(ascii: "\""): count += 5
                default: break
                }
            }
            return count
        }
    }
}
