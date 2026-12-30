//
//  LongValueReader.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Reads XML that can have large embedded pictures.
///
/// The XML reader of macOS suddenly becomes extremely slow for an attribute of more than about 5.5 MB, and for several
/// large ones together: 36 seconds for 12 MB. So long picture data is taken out before the XML is read, and put back
/// into the attributes after that. The result is the same.
@objc(MacSVGLongValueReader)
final class LongValueReader: NSObject {
    private static let smallestFile = 2_000_000
    private static let shortestRun = 200_000

    @objc(documentWithData:options:forOutline:error:)
    static func document(data: Data, options: XMLNode.Options, forOutline: Bool) throws -> XMLDocument {
        func read(_ data: Data) throws -> XMLDocument {
            forOutline ? try OutlineXMLDocument(data: data, options: options) : try XMLDocument(data: data, options: options)
        }
        if let cut = CutXML(data), let document = try? read(cut.data), cut.putBack(in: document) {
            return document
        }
        return try read(data)
    }

    @objc(documentWithXMLString:options:error:)
    static func document(xmlString: String, options: XMLNode.Options) throws -> XMLDocument {
        if let cut = CutXML(Data(xmlString.utf8)),
           let document = try? XMLDocument(xmlString: String(decoding: cut.data, as: UTF8.self), options: options),
           cut.putBack(in: document) {
            return document
        }
        return try XMLDocument(xmlString: xmlString, options: options)
    }

    @objc(elementWithXMLString:error:)
    static func element(xmlString: String) throws -> XMLElement {
        if let cut = CutXML(Data(xmlString.utf8)),
           let element = try? XMLElement(xmlString: String(decoding: cut.data, as: UTF8.self)),
           cut.putBack(in: element) {
            return element
        }
        return try XMLElement(xmlString: xmlString)
    }

    /// XML in which each long run of Base64 characters is replaced by a short mark
    private struct CutXML {
        private(set) var data = Data()
        private var runs: [String] = []
        private let mark = "cut" + UUID().uuidString.replacingOccurrences(of: "-", with: "") + "n"

        /// nil if there is nothing to cut
        init?(_ original: Data) {
            guard original.count >= LongValueReader.smallestFile else { return nil }
            original.withUnsafeBytes { bytes in
                var copied = 0, start = 0
                func endRun(at end: Int, _ result: inout CutXML) {
                    guard end - start >= LongValueReader.shortestRun else { return }
                    result.data.append(contentsOf: bytes[copied..<start])
                    result.data.append(contentsOf: "\(result.mark)\(result.runs.count)n".utf8)
                    result.runs.append(Self.attributeText(bytes[start..<end]))
                    copied = end
                }
                for index in bytes.indices where !Self.isInRun[Int(bytes[index])] {
                    endRun(at: index, &self)
                    start = index + 1
                }
                endRun(at: bytes.count, &self)
                data.append(contentsOf: bytes[copied...])
            }
            if runs.isEmpty { return nil }
        }

        /// The characters of Base64, and the white space between its lines. None of them means anything in XML.
        private static let isInRun: [Bool] = (0..<256).map { byte in
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/= \t\r\n".utf8.contains(UInt8(byte))
        }

        /// In an attribute, a line end or a tab is read as a space
        private static func attributeText(_ run: Slice<UnsafeRawBufferPointer>) -> String {
            var text: [UInt8] = []
            text.reserveCapacity(run.count)
            var previous: UInt8 = 0
            for byte in run {
                if byte > 0x20 {
                    text.append(byte)
                } else if !(byte == 0x0A && previous == 0x0D) {
                    text.append(0x20)
                }
                previous = byte
            }
            return String(decoding: text, as: UTF8.self)
        }

        /// Returns false if not all runs were in attributes. Then the original must be read.
        func putBack(in top: XMLNode) -> Bool {
            var count = 0
            var nodes = [top]
            while let node = nodes.popLast() {
                nodes += node.children ?? []
                for attribute in (node as? XMLElement)?.attributes ?? [] {
                    guard var value = attribute.stringValue, value.contains(mark) else { continue }
                    for (index, run) in runs.enumerated() {
                        let place = "\(mark)\(index)n"
                        if value.contains(place) {
                            value = value.replacingOccurrences(of: place, with: run)
                            count += 1
                        }
                    }
                    attribute.stringValue = value
                }
            }
            return count == runs.count
        }
    }
}
