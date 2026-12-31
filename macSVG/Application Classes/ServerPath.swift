//
//  ServerPath.swift
//  macSVG
//

import Foundation

/// Paths in the commands that macSVG runs on a server over SSH
@objc(MacSVGServerPath)
final class ServerPath: NSObject {

    /// The path for sending or getting a file. Only a shell knows `~`. Transfers start in the home directory.
    @objc(transferPathForPath:)
    static func transferPath(for path: String) -> String {
        path.hasPrefix("~/") && path.count > 2 ? String(path.dropFirst(2)) : path
    }

    /// The same for a folder, which can be the home directory itself
    @objc(transferPathForFolder:)
    static func transferPath(forFolder path: String) -> String {
        ["", "~", "~/"].contains(path) ? "." : transferPath(for: path)
    }

    /// The path as one word for the shell of the server, so that spaces, quotes and characters such as `;` and `$`
    /// in it are only a part of the name. A home directory at the start, `~` or `~name`, still works.
    @objc(wordForPath:)
    static func word(for path: String) -> String {
        if path.isEmpty { return "" }
        var home = ""
        if let range = path.range(of: "^~[A-Za-z0-9._-]*(?=/|$)", options: .regularExpression) {
            home = String(path[range])
        }
        let rest = path.dropFirst(home.count)
        if rest.isEmpty { return home }
        // the slash after the home directory must not be in quotes, or some shells do not know it
        let slash = home.isEmpty ? "" : "/"
        let name = rest.dropFirst(slash.count)
        if name.isEmpty { return home + slash }
        return home + slash + "'" + name.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
