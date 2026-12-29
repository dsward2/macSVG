//
//  TextAndPathTests.swift
//  macSVGTests
//

import XCTest

final class TextAndPathTests: XCTestCase {

    // MARK: - text between child elements

    private func check(_ old: [String], _ text: String, _ expected: [String], line: UInt = #line) {
        let result = ElementText.pieces(from: old, changedTo: text)
        XCTAssertEqual(result, expected, line: line)
        XCTAssertEqual(result.joined(), text, line: line)
    }

    func testTextKeepsItsPlace() {
        check(["one ", " three"], "one  three", ["one ", " three"])
        check(["one ", " three"], "ones  three", ["ones ", " three"])
        check(["one ", " three"], "one  thirty three", ["one ", " thirty three"])
        check(["one ", " three"], "zero one  three four", ["zero one ", " three four"])
        check(["a", "b", "c"], "aXbc", ["aX", "b", "c"])
        check(["a", "b", "c"], "abXc", ["a", "bX", "c"])
        check(["a", "b", "c"], "abcX", ["a", "b", "cX"])
        check(["a", "b", "c"], "Xabc", ["Xa", "b", "c"])
    }

    func testReplacedAndDeletedText() {
        check(["one", "two", "three"], "oneTWOthree", ["one", "TWO", "three"])
        check(["one", "two", "three"], "onethree", ["one", "", "three"])
        check(["one ", " three"], "one ", ["one ", ""])
        check(["one", " two ", "three"], "one three", ["one", " ", "three"])
        check(["one", "two", "three"], "oXe", ["oX", "", "e"])
        check(["one", "two"], "", ["", ""])
        check(["one", "two"], "completely different", ["completely different", ""])
        check([""], "new", ["new"])
        check(["one"], "two", ["two"])
    }

    func testSeveralChangesAtOnce() {
        check(["The quick ", " fox jumps ", " dog"], "The very quick  red fox leaps  old dog",
              ["The very quick ", " red fox leaps ", " old dog"])
        check(["Hello ", ", how are you?"], "Dear , how is everyone?", ["Dear ", ", how is everyone?"])
        check(["a", "\n    ", "\n"], "ab\n    c\n", ["ab", "\n    c", "\n"])
    }

    func testLongText() {
        let line = "All work and no play makes a dull day. "
        let first = String(repeating: line, count: 60), second = String(repeating: line, count: 60)
        check([first, second], "x" + first + "y" + second + "z", ["x" + first + "y", second + "z"])
    }

    func testCharactersOfSeveralParts() {
        check(["😀", "😀"], "😁😀", ["😁", "😀"])
        check(["a😀", "b"], "a😁b", ["a😁", "b"])
        check(["😀", "b"], "😀😁b", ["😀😁", "b"])
        check(["cafe", "\u{301}s"], "cafe\u{301}st", ["cafe", "\u{301}st"])
    }

    // MARK: - paths on a server

    func testPathsWithoutHomeDirectory() {
        XCTAssertEqual(ServerPath.word(for: "/var/www/a.svg"), "'/var/www/a.svg'")
        XCTAssertEqual(ServerPath.word(for: "/my files/a b.svg"), "'/my files/a b.svg'")
        XCTAssertEqual(ServerPath.word(for: "it's.svg"), "'it'\\''s.svg'")
        XCTAssertEqual(ServerPath.word(for: ""), "")
    }

    func testHomeDirectories() {
        XCTAssertEqual(ServerPath.word(for: "~"), "~")
        XCTAssertEqual(ServerPath.word(for: "~/"), "~/")
        XCTAssertEqual(ServerPath.word(for: "~/my files/a.svg"), "~/'my files/a.svg'")
        XCTAssertEqual(ServerPath.word(for: "~ann/a b.svg"), "~ann/'a b.svg'")
        XCTAssertEqual(ServerPath.word(for: "~$(id)/a.svg"), "'~$(id)/a.svg'")
        XCTAssertEqual(ServerPath.word(for: "a.svg~"), "'a.svg~'")
    }

    /// What the shell makes of the words
    func testInShell() throws {
        for shell in ["/bin/sh", "/bin/zsh", "/bin/bash"] {
            for path in ["/a b/c  d.svg", "it's \"x\".svg", "a;b&c|d$(id)`id`$HOME*?[a]{b,c}\\!#.svg", "é ü.svg", "a\nb"] {
                let process = Process(), pipe = Pipe()
                process.executableURL = URL(fileURLWithPath: shell)
                process.arguments = ["-c", "printf %s, " + ServerPath.word(for: path)]
                process.standardOutput = pipe
                try process.run()
                let output = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                XCTAssertEqual(String(decoding: output, as: UTF8.self), path + ",", shell)
            }
        }
    }
}
