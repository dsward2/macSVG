//
//  ElementText.swift
//  macSVG
//

import Foundation

/// The Text Content Editor shows the texts between the child elements of an element as one text. This finds out
/// which part of the edited text belongs to which of them, so that the texts keep their places.
@objc(MacSVGElementText)
final class ElementText: NSObject {

    /// The new content of each of `pieces`, after their joined text was changed to `text`. The result has as many
    /// strings as `pieces`, some of them may be empty. Together they are `text`.
    ///
    /// What was typed belongs to the piece where it was typed. Between two pieces, that is the first one. If one
    /// change covers several pieces, it goes to the first of them.
    @objc(piecesFromPieces:changedTo:)
    static func pieces(from pieces: [String], changedTo text: String) -> [String] {
        let new = Array(text.unicodeScalars)
        let old = pieces.flatMap { Array($0.unicodeScalars) }
        var ends: [Int] = []
        for piece in pieces { ends.append((ends.last ?? 0) + piece.unicodeScalars.count) }
        let changes = moved(changes(from: old, to: new), old: old, new: new, ends: ends)
        var result: [String] = []
        var newPlace = 0
        for (index, end) in ends.enumerated() {
            let next = (index == ends.count - 1) ? new.count : newPosition(of: end, after: changes)
            var scalars = String.UnicodeScalarView()
            scalars.append(contentsOf: new[newPlace..<next])
            result.append(String(scalars))
            newPlace = next
        }
        return result
    }

    private struct Change {
        let old: Range<Int>, new: Range<Int>
    }

    /// Where the end of a piece is in the new text
    private static func newPosition(of place: Int, after changes: [Change]) -> Int {
        var position = place
        for change in changes {
            if place < change.old.lowerBound { break }
            if place == change.old.lowerBound && change.old.isEmpty == false { return change.new.lowerBound }
            if place <= change.old.upperBound { return change.new.upperBound }
            position = place + change.new.upperBound - change.old.upperBound
        }
        return position
    }

    /// Adding "old " to "a dog" after "a " or " old" after "a" gives the same text. This prefers the place inside one
    /// piece to a place between two pieces, and for deleted text, one piece to parts of two.
    private static func moved(_ changes: [Change], old: [Unicode.Scalar], new: [Unicode.Scalar], ends: [Int]) -> [Change] {
        changes.enumerated().map { index, change in
            guard change.old.isEmpty != change.new.isEmpty else { return change }
            let isInsertion = change.old.isEmpty
            let text = isInsertion ? new : old, range = isInsertion ? change.new : change.old
            func fits(_ distance: Int) -> Bool {
                let start = change.old.lowerBound + distance, end = change.old.upperBound + distance
                return ends.dropLast().contains { isInsertion ? $0 == start : ($0 > start && $0 < end) } == false
            }
            // not beyond the text that stays before and after it
            let first = (index == 0) ? 0 : changes[index - 1].old.upperBound
            let last = (index == changes.count - 1) ? old.count : changes[index + 1].old.lowerBound
            var left = 0, right = 0
            while fits(-left) == false, change.old.lowerBound - left > first,
                    text[range.lowerBound - left - 1] == text[range.upperBound - left - 1] { left += 1 }
            while fits(right) == false, change.old.upperBound + right < last,
                    text[range.lowerBound + right] == text[range.upperBound + right] { right += 1 }
            let distance = fits(0) ? 0 : fits(-left) ? -left : fits(right) ? right : 0
            return Change(old: change.old.lowerBound + distance..<change.old.upperBound + distance,
                          new: change.new.lowerBound + distance..<change.new.upperBound + distance)
        }
    }

    /// The changed places, from the start to the end. Between them is text that stays.
    private static func changes(from old: [Unicode.Scalar], to new: [Unicode.Scalar]) -> [Change] {
        var result: [Change] = []

        func compare(_ oldRange: Range<Int>, _ newRange: Range<Int>) {
            var start = (oldRange.lowerBound, newRange.lowerBound), end = (oldRange.upperBound, newRange.upperBound)
            while start.0 < end.0, start.1 < end.1, old[start.0] == new[start.1] { start.0 += 1; start.1 += 1 }
            while start.0 < end.0, start.1 < end.1, old[end.0 - 1] == new[end.1 - 1] { end.0 -= 1; end.1 -= 1 }
            if start == end { return }
            if let same = longestSameText(start.0..<end.0, start.1..<end.1) {
                compare(start.0..<same.old, start.1..<same.new)
                compare(same.old + same.length..<end.0, same.new + same.length..<end.1)
            } else {
                result.append(Change(old: start.0..<end.0, new: start.1..<end.1))
            }
        }

        // One or two characters are often the same by chance
        func longestSameText(_ oldRange: Range<Int>, _ newRange: Range<Int>) -> (old: Int, new: Int, length: Int)? {
            if oldRange.count < 3 || newRange.count < 3 || oldRange.count > 30_000_000 / newRange.count { return nil }
            var best: (old: Int, new: Int, length: Int)?
            var lengths = [Int](repeating: 0, count: newRange.count + 1)    // of the same text that ends here
            for oldPlace in oldRange {
                var previous = 0
                for column in 1...newRange.count {
                    let above = lengths[column]
                    let newPlace = newRange.lowerBound + column - 1
                    lengths[column] = (old[oldPlace] == new[newPlace]) ? previous + 1 : 0
                    previous = above
                    let length = lengths[column]
                    if length >= 3 && length > best?.length ?? 0 {
                        best = (oldPlace - length + 1, newPlace - length + 1, length)
                    }
                }
            }
            return best
        }

        compare(0..<old.count, 0..<new.count)
        return result
    }
}
