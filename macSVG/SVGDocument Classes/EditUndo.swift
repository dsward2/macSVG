//
//  EditUndo.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import Foundation

/// What one Undo takes back. A drag or a slider adds all its changes to one step.
@objc(MacSVGEditUndoStep)
final class EditUndoStep: NSObject {
    /// The commands that take back all changes, the last change first.
    @objc var inverse: EditCommandList { EditCommandList(commands) }

    private var commands: [EditCommand] = []

    /// The attributes that the commands at the start of the list restore, before one that is not `setAttribute`.
    private var restored: Set<Attribute> = []

    /// Elements that this step added. Undo removes them, so it does not need their attributes.
    private var added: Set<String> = []

    private struct Attribute: Hashable {
        var element: String
        var name: String
    }

    @objc init(inverse: EditCommandList) {
        super.init()
        add(inverse)
    }

    /// Adds what takes back a later change. Values from the middle of a drag are left out.
    @objc(addInverse:)
    func add(_ inverse: EditCommandList) {
        var newCommands: [EditCommand] = []     // the last change last
        for command in inverse.commands.reversed() {
            guard case let .setAttribute(element, name, value, position) = command else {
                restored = []
                if case let .remove(node: .element(id)) = command { added.insert(id) }
                newCommands.append(command)
                continue
            }
            if added.contains(element) { continue }
            let isNew = restored.insert(Attribute(element: element, name: name)).inserted
            // A value without a position: the attribute was there before the change, and still is.
            // So an earlier command in the list is enough to restore it.
            if !isNew && value != nil && position == nil { continue }
            newCommands.append(command)
        }
        commands = newCommands.reversed() + commands
    }
}
