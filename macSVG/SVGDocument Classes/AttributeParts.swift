//
//  AttributeParts.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Attributes with many values in one text: the points of a path or a polyline, and the properties of a `style`.
/// If two people change different points of the same path, both changes can stay.
///
/// A part has a name: the number of the point, or the property. Points only have the same number while nobody adds
/// or removes one, so everything here returns nil if that is different.
enum AttributeParts {
    /// The parts that are different. Nil if the values cannot be compared part by part.
    static func changed(_ attribute: String, from old: String?, to new: String?) -> Set<String>? {
        if attribute == "style" {
            guard let old = Style(old), let new = Style(new) else { return nil }
            return Set((old.properties + new.properties).map(\.name).filter { old[$0]?.value != new[$0]?.value })
        }
        guard let old = Numbers(attribute, old), let new = Numbers(attribute, new), old.shape == new.shape else { return nil }
        return Set(old.groups.indices.filter { !old.isSame($0, as: new) }.map(String.init))
    }

    /// True if these parts are the same in both values
    static func isSame(_ parts: Set<String>, of attribute: String, in first: String?, _ second: String?) -> Bool {
        changed(attribute, from: first, to: second)?.isDisjoint(with: parts) ?? false
    }

    /// `value` with these parts of `source`. The other parts keep their text. But if they are the same in both, this is
    /// `source` itself: then nobody else has changed anything, and the text must be exactly what it was.
    static func replacing(_ parts: Set<String>, of attribute: String, in value: String?, from source: String?) -> String?? {
        guard let changed = changed(attribute, from: value, to: source) else { return nil }
        if changed.isSubset(of: parts) { return .some(source) }
        if attribute == "style" {
            guard let old = Style(value), let source = Style(source) else { return nil }
            return .some(old.replacing(parts, from: source))
        }
        guard let old = Numbers(attribute, value), let source = Numbers(attribute, source), old.shape == source.shape else { return nil }
        return .some(old.replacing(parts, from: source))
    }

    static func canCompare(_ attribute: String) -> Bool { ["d", "points", "style"].contains(attribute) }
}

// MARK: - Points

/// The numbers of a path or a list of points. One group is a point, or what belongs to it, such as the radii of an arc.
private struct Numbers {
    /// The commands. `M 0 0 1 1` is the same as `M 0 0 L 1 1`.
    private(set) var shape: [UInt8] = []
    private(set) var groups: [Range<Int>] = []
    /// The groups with the radii, the angle and the flags of an arc
    private var arcs: Set<Int> = []
    private let text: [UInt8]

    init?(_ attribute: String, _ value: String?) {
        guard let value else { return nil }
        text = Array(value.utf8)
        switch attribute {
        case "d": guard readPath() else { return nil }
        case "points": guard readPoints() else { return nil }
        default: return nil
        }
    }

    func isSame(_ group: Int, as other: Numbers) -> Bool {
        let first = text[groups[group]], second = other.text[other.groups[group]]
        if first.elementsEqual(second) { return true }
        let isArc = arcs.contains(group), numbers = Self.values(first, isArc: isArc), others = Self.values(second, isArc: isArc)
        // The point editor writes all points again, as Float and with 6 decimal places
        return numbers.count == others.count && zip(numbers, others).allSatisfy { abs($0 - $1) <= 0.000_001 + abs($0) * 1.2e-7 }
    }

    func replacing(_ parts: Set<String>, from source: Numbers) -> String {
        var result: [UInt8] = [], end = 0
        func isSeparate(_ byte: UInt8?) -> Bool { byte.map { Self.isSpace($0) || Self.isLetter($0) } ?? true }
        for (index, group) in groups.enumerated() where parts.contains(String(index)) {
            result += text[end..<group.lowerBound]
            if !isSeparate(result.last) { result.append(0x20) }
            result += source.text[source.groups[index]]
            end = group.upperBound
            if end < text.count, !isSeparate(text[end]) { result.append(0x20) }
        }
        result += text[end...]
        return String(decoding: result, as: UTF8.self)
    }

    // MARK: reading

    private static func isSpace(_ byte: UInt8) -> Bool { [0x20, 0x09, 0x0A, 0x0C, 0x0D, 0x2C].contains(byte) }
    private static func isDigit(_ byte: UInt8) -> Bool { (0x30...0x39).contains(byte) }
    private static func isLetter(_ byte: UInt8) -> Bool { (0x41...0x5A).contains(byte & 0xDF) }

    private static func values(_ bytes: ArraySlice<UInt8>, isArc: Bool) -> [Double] {
        var result: [Double] = [], index = bytes.startIndex
        while index < bytes.endIndex {
            if isSpace(bytes[index]) { index += 1; continue }
            // The two flags of an arc can be written without a space after them
            guard let end = isArc && result.count >= 3 ? index + 1 : numberEnd(in: bytes, from: index) else { return [] }
            result.append(Double(String(decoding: bytes[index..<end], as: UTF8.self)) ?? 0)
            index = end
        }
        return result
    }

    private static func numberEnd(in bytes: ArraySlice<UInt8>, from start: Int) -> Int? {
        var index = start
        func skipDigits() -> Int {
            let first = index
            while index < bytes.endIndex, isDigit(bytes[index]) { index += 1 }
            return index - first
        }
        if index < bytes.endIndex, bytes[index] == 0x2B || bytes[index] == 0x2D { index += 1 }
        var digits = skipDigits()
        if index < bytes.endIndex, bytes[index] == 0x2E { index += 1; digits += skipDigits() }
        guard digits > 0 else { return nil }
        if index < bytes.endIndex, bytes[index] | 0x20 == 0x65 {
            let end = index
            index += 1
            if index < bytes.endIndex, bytes[index] == 0x2B || bytes[index] == 0x2D { index += 1 }
            if skipDigits() == 0 { return end }
        }
        return index
    }

    private func skipSpace(_ index: inout Int) {
        while index < text.count, Self.isSpace(text[index]) { index += 1 }
    }

    /// Reads `count` numbers as one group.
    private mutating func readGroup(_ count: Int, _ index: inout Int, isArc: Bool = false) -> Bool {
        skipSpace(&index)
        let start = index
        for number in 0..<count {
            skipSpace(&index)
            if isArc && number >= 3 {
                guard index < text.count, text[index] == 0x30 || text[index] == 0x31 else { return false }
                index += 1
            } else {
                guard let end = Self.numberEnd(in: text[...], from: index) else { return false }
                index = end
            }
        }
        if isArc { arcs.insert(groups.count) }
        groups.append(start..<index)
        return true
    }

    private mutating func readPoints() -> Bool {
        var index = 0
        skipSpace(&index)
        while index < text.count {
            guard readGroup(2, &index) else { return false }
            shape.append(0x4C)
            skipSpace(&index)
        }
        return true
    }

    private mutating func readPath() -> Bool {
        var index = 0
        skipSpace(&index)
        while index < text.count {
            guard Self.isLetter(text[index]) else { return false }
            var command = text[index]
            index += 1
            let sizes: [Int]
            switch command & 0xDF {
            case UInt8(ascii: "M"), UInt8(ascii: "L"), UInt8(ascii: "T"): sizes = [2]
            case UInt8(ascii: "H"), UInt8(ascii: "V"): sizes = [1]
            case UInt8(ascii: "C"): sizes = [2, 2, 2]
            case UInt8(ascii: "S"), UInt8(ascii: "Q"): sizes = [2, 2]
            case UInt8(ascii: "A"): sizes = [5, 2]
            case UInt8(ascii: "Z"): sizes = []
            default: return false
            }
            if shape.isEmpty {
                guard command & 0xDF == UInt8(ascii: "M") else { return false }
            }
            var isFirst = true
            repeat {
                // The first command is absolute in any case
                shape.append(shape.isEmpty || sizes.isEmpty ? command & 0xDF : command)
                for size in sizes { guard readGroup(size, &index, isArc: size == 5) else { return false } }
                if isFirst && command & 0xDF == UInt8(ascii: "M") { command = command - UInt8(ascii: "M") + UInt8(ascii: "L") }
                isFirst = false
                skipSpace(&index)
            } while !sizes.isEmpty && index < text.count && !Self.isLetter(text[index])
        }
        return true
    }
}

// MARK: - Style

/// The properties of a `style` attribute. An element without the attribute has none.
private struct Style {
    struct Property {
        var name: String
        var value: String
        /// With the spaces around it
        var text: String
    }

    private(set) var properties: [Property] = []
    private let isMissing: Bool
    private var endsWithSemicolon = false

    /// Nil if the text has something unusual, such as a comment or the same property twice
    init?(_ text: String?) {
        isMissing = text == nil
        guard let text, !text.contains("/*"), !text.contains("\\"), !text.contains("{") else {
            if text == nil { return }
            return nil
        }
        var parts: [Substring] = [], start = text.startIndex, depth = 0, quote: Character?
        for index in text.indices {
            let character = text[index]
            if let open = quote {
                if character == open { quote = nil }
                continue
            }
            switch character {
            case "\"", "'": quote = character
            case "(": depth += 1
            case ")": depth -= 1
            case ";" where depth == 0:
                parts.append(text[start..<index])
                start = text.index(after: index)
            default: break
            }
        }
        guard depth == 0, quote == nil else { return nil }
        let rest = text[start...]
        endsWithSemicolon = !parts.isEmpty && rest.allSatisfy(\.isWhitespace)
        if !endsWithSemicolon { parts.append(rest) }
        for part in parts where !part.allSatisfy(\.isWhitespace) {
            guard let colon = part.firstIndex(of: ":") else { return nil }
            var name = part[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.hasPrefix("--") { name = name.lowercased() }
            guard !name.isEmpty, self[name] == nil else { return nil }
            let value = part[part.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
            properties.append(Property(name: name, value: value, text: String(part)))
        }
    }

    subscript(name: String) -> Property? { properties.first { $0.name == name } }

    func replacing(_ parts: Set<String>, from source: Style) -> String? {
        var texts = properties.compactMap { property in
            guard parts.contains(property.name), property.value != source[property.name]?.value else { return property.text }
            return source[property.name]?.text
        }
        texts += source.properties.filter { parts.contains($0.name) && self[$0.name] == nil }.map(\.text)
        if texts.isEmpty && (isMissing || source.isMissing) { return nil }
        let isClosed = properties.isEmpty ? source.endsWithSemicolon : endsWithSemicolon
        return texts.joined(separator: ";") + (isClosed && !texts.isEmpty ? ";" : "")
    }
}
