//
//  ContentPermissionQuestion.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import AppKit
import SwiftUI

@objc(MacSVGContentQuestionReason)
enum ContentQuestionReason: Int {
    /// The person has chosen the menu command
    case request
    /// Someone else has added or changed a script
    case changedScript
    /// Someone else has added a link to the internet. Only the new ones are asked about.
    case newLinks
}

/// Asks whether the scripts and internet links of a document that others can change may work.
@MainActor
@objc(MacSVGContentPermissionQuestion)
final class ContentPermissionQuestion: NSObject {
    /// The answer is for the content as it is now. nil if everything stays as it is. `present` is what is allowed already.
    @objc(askAboutContent:reason:isOwner:present:window:completion:)
    static func ask(about content: SwitchedOffContent, reason: ContentQuestionReason, isOwner: Bool, present: ContentPermission?,
                    in window: NSWindow, completion: @escaping (ContentPermission?) -> Void) {
        let onlyLinks = reason == .newLinks
        let choice = SiteChoice(content, addresses: onlyLinks ? present?.addressesOff(in: content) ?? content.addresses : content.addresses)
        let hasScripts = content.hasScripts && !onlyLinks
        let alert = NSAlert()
        alert.messageText = switch reason {
        case .changedScript: "Allow the changed scripts in this document?"
        case .newLinks: "Load the new internet links in this document?"
        case .request: hasScripts ? "Allow the scripts in this document?" : "Load internet links in this document?"
        }
        var text = switch reason {
        case .changedScript: "Someone else has added or changed a script, so scripts and internet links are off \(isOwner ? "now" : "again"). "
        case .newLinks: "Someone else has added a link to the internet. "
        case .request: isOwner ? "Other people can change this document. " : "This document comes from someone else. "
        }
        if hasScripts {
            if reason == .changedScript && !isOwner { text += "This document comes from someone else. " }
            text += (reason == .changedScript && isOwner ? "Scripts" : "Its scripts") + " are programs that run in this window, and in videos and pictures you export. Allow them only if you trust everyone who can change the document."
        } else {
            text += "The servers it loads from can see your internet address, and when you look at the document."
        }
        if isOwner && hasScripts {
            text += "\n\nThe scripts are saved with the document, and can run when it is opened again."
        }
        if !choice.sites.isEmpty && hasScripts {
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
            guard $0 == .alertSecondButtonReturn else { return completion(nil) }
            if onlyLinks, let present {
                let refused = content.addresses.filter { !choice.allowed.contains(SwitchedOffContent.site(of: $0)) }
                completion(present.addingAddresses(of: content, except: refused))
            } else {
                completion(ContentPermission(content, sites: choice.allowed))
            }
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

    init(_ content: SwitchedOffContent, addresses: Set<String>) {
        sites = Dictionary(grouping: addresses, by: SwitchedOffContent.site).map {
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
