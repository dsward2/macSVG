//
//  EditCommandList.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// Edit commands that belong together, for Objective-C. To change an open document, use
/// `-[MacSVGDocument applyEditCommands:error:]`, which also updates the window.
@objc(MacSVGEditCommandList)
final class EditCommandList: NSObject {
    let commands: [EditCommand]

    init(_ commands: [EditCommand]) {
        self.commands = commands
    }

    /// Reads commands from the JSON that `message()` makes.
    @objc init(message: Data) throws {
        commands = try JSONDecoder().decode([EditCommand].self, from: message)
    }

    @objc func message() throws -> Data {
        try JSONEncoder().encode(commands)
    }

    /// Changes the XML only, completely or not at all. Returns the commands that change it back.
    @objc(applyToXMLDocument:error:)
    func apply(to document: XMLDocument) throws -> EditCommandList {
        EditCommandList(try EditCommand.apply(commands, to: document))
    }

    /// If the commands only set or remove attributes: the names of the attributes, by the `macsvgid` of
    /// their element. Otherwise nil. Then nodes were added, removed or moved, or text has changed.
    @objc var changedAttributes: [String: Set<String>]? {
        var result: [String: Set<String>] = [:]
        for command in commands {
            guard case let .setAttribute(element, name, _, _) = command else { return nil }
            result[element, default: []].insert(name)
        }
        return result
    }
}
