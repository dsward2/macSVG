//
//  ContentPermissionQuestion.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

/// Asks whether the scripts and internet links of a document that someone else shares may work.
@MainActor
@objc(MacSVGContentPermissionQuestion)
final class ContentPermissionQuestion: NSObject {
    /// The answer is for the content as it is now. nil if everything stays off.
    @objc(askAboutContent:afterChange:window:completion:)
    static func ask(about content: SwitchedOffContent, afterChange: Bool, in window: NSWindow, completion: @escaping (ContentPermission?) -> Void) {
        let choice = SiteChoice(content)
        let alert = NSAlert()
        if afterChange {
            alert.messageText = "Allow the changed scripts in this document?"
        } else {
            alert.messageText = content.hasScripts ? "Allow the scripts in this document?" : "Load internet links in this document?"
        }
        var text = afterChange ? "Someone else has added or changed a script, so scripts and internet links are off again. " : ""
        if content.hasScripts {
            text += "This document comes from someone else. Its scripts are programs that run in this window, and in videos and pictures you export. Allow them only if you trust everyone who can change the document."
        } else {
            text += "This document comes from someone else. The servers it loads from can see your internet address, and when you look at the document."
        }
        if !choice.sites.isEmpty && content.hasScripts {
            text += "\n\nThe document loads files from these servers, which then get your internet address. Turn off those you do not want:"
        }
        text += choice.sites.isEmpty ? "\n\nThis is for this document only, until you close it." : ""
        alert.informativeText = text
        if !choice.sites.isEmpty {
            let view = NSHostingView(rootView: SiteList(choice: choice))
            view.frame.size = view.fittingSize
            alert.accessoryView = view
        }
        alert.addButton(withTitle: "Keep Off")
        alert.addButton(withTitle: "Allow")
        alert.beginSheetModal(for: window) {
            completion($0 == .alertSecondButtonReturn ? ContentPermission(content, sites: choice.allowed) : nil)
        }
    }
}

private final class SiteChoice: ObservableObject {
    struct Site: Identifiable {
        let id: String
        let addresses: [String]
        let hasScripts: Bool
        var name: String { id.replacing(#/^https?:\/\//#, with: "") + (id.hasPrefix("http:") ? " (not encrypted)" : "") }
    }

    let sites: [Site]
    @Published var allowed: Set<String>

    init(_ content: SwitchedOffContent) {
        sites = Dictionary(grouping: content.addresses, by: SwitchedOffContent.site).map {
            Site(id: $0, addresses: $1.sorted(), hasScripts: !content.scriptAddresses.isDisjoint(with: $1))
        }.sorted { ($0.hasScripts ? 0 : 1, $0.name) < ($1.hasScripts ? 0 : 1, $1.name) }
        allowed = Set(sites.map(\.id))
    }
}

private struct SiteList: View {
    @ObservedObject var choice: SiteChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if choice.sites.count > 5 {
                ScrollView { list }.frame(height: 150)
                Text("\(choice.sites.count) servers").font(.caption).foregroundStyle(.secondary)
            } else {
                list
            }
            Text("This is for this document only, until you close it.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(width: 300, alignment: .leading)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(choice.sites) { site in
                Toggle(isOn: Binding(get: { choice.allowed.contains(site.id) }, set: { isOn in
                    if isOn { choice.allowed.insert(site.id) } else { choice.allowed.remove(site.id) }
                })) {
                    VStack(alignment: .leading, spacing: 1) {
                        // The end of the name says whose server it is
                        Text(site.name).lineLimit(1).truncationMode(.head)
                        Text(site.hasScripts ? "Scripts of the document come from here" : "Pictures, styles or fonts")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .help(site.addresses.prefix(20).joined(separator: "\n"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
