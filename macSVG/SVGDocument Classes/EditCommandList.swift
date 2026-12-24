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

    /// Sets an attribute of an element, or removes it if `value` is nil.
    @objc(initWithElement:attribute:value:)
    convenience init(element: XMLElement, attribute name: String, value: String?) {
        self.init([.setAttribute(element: element.identifier, name: name, value: value)])
    }

    /// Gives an attribute another name. It keeps its value and its place.
    @objc(initWithElement:renameAttribute:to:)
    convenience init(element: XMLElement, renameAttribute oldName: String, to newName: String) {
        let position = element.attributes?.firstIndex { $0.name == oldName }
        self.init([
            .setAttribute(element: element.identifier, name: oldName, value: nil),
            .setAttribute(element: element.identifier, name: newName,
                          value: element.attribute(forName: oldName)?.stringValue ?? "", position: position)
        ])
    }

    /// All commands of the lists, in order.
    @objc(initWithLists:)
    convenience init(lists: [EditCommandList]) {
        self.init(lists.flatMap(\.commands))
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
    @objc var changedAttributes: [String: Set<String>]? { EditCommand.attributesChanged(by: commands) }

    /// The elements in `changedAttributes`, by their `macsvgid`.
    @objc(changedElementsInXMLDocument:)
    func changedElements(in document: XMLDocument) -> [String: XMLElement] {
        document.elements(withIDs: Set((changedAttributes ?? [:]).keys))
    }
}

private extension XMLElement {
    /// Commands for an element without a `macsvgid` fail with `noSuchNode`.
    var identifier: String { attribute(forName: EditNode.identifierName)?.stringValue ?? "" }
}
