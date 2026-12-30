//
//  PeopleBar.swift
//  macSVG
//
//  Copyright © 2026 ArkPhone LLC. All rights reserved.
//

import SwiftUI

/// The color of a person in a shared document, the same on all Macs. White text is readable on all of them.
enum PersonColor {
    private static let colors: [NSColor] = [
        NSColor(srgbRed: 0.00, green: 0.42, blue: 0.84, alpha: 1),      // blue
        NSColor(srgbRed: 0.75, green: 0.31, blue: 0.00, alpha: 1),      // orange
        NSColor(srgbRed: 0.00, green: 0.48, blue: 0.27, alpha: 1),      // green
        NSColor(srgbRed: 0.76, green: 0.10, blue: 0.48, alpha: 1),      // pink
        NSColor(srgbRed: 0.45, green: 0.28, blue: 0.80, alpha: 1),      // purple
        NSColor(srgbRed: 0.42, green: 0.35, blue: 0.20, alpha: 1)       // brown
    ]

    static func color(_ index: Int) -> NSColor { colors[max(0, index) % colors.count] }
}

/// Circles in the title bar of a shared document, one for each person. Not in OthersDisplay.swift, because WebView is
/// also the name of a SwiftUI type.
@MainActor
@Observable
final class PeopleBar {
    fileprivate struct Entry: Hashable, Identifiable {
        var id: String
        var name: String
        var color: Int
        var isChanging: Bool

        init(_ person: SharedPerson) {
            id = person.id
            name = person.name
            color = person.color
            isChanging = !person.activity.held.isEmpty
        }
    }

    fileprivate private(set) var entries: [Entry] = []
    fileprivate private(set) var ownColor = 0
    fileprivate private(set) var unreadLines = 0
    @ObservationIgnored let accessory = NSTitlebarAccessoryViewController()
    @ObservationIgnored fileprivate let openChat: () -> Void

    init(openChat: @escaping () -> Void) {
        self.openChat = openChat
        accessory.view = NSHostingView(rootView: PeopleView(bar: self))
        accessory.layoutAttribute = .right
    }

    func show(_ people: [SharedPerson], ownColor: Int) {
        let entries = people.map(Entry.init)
        guard entries != self.entries || ownColor != self.ownColor else { return }
        self.entries = entries
        self.ownColor = ownColor
        accessory.view.setFrameSize(accessory.view.fittingSize)
    }

    func showUnreadLines(_ count: Int) {
        if count != unreadLines { unreadLines = count }
    }
}

private struct PeopleView: View {
    let bar: PeopleBar

    var body: some View {
        HStack(spacing: 4) {
            chat
            PersonCircle(text: "You", color: bar.ownColor).help("You").accessibilityLabel("You")
            ForEach(bar.entries) { person in
                PersonCircle(text: person.name.first.map { String($0).uppercased() } ?? "", color: person.color)
                    .help(person.name)
                    .accessibilityLabel(person.name + (person.isChanging ? ", is changing something" : ""))
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("People in this document")
    }

    private var chat: some View {
        Button(action: bar.openChat) {
            Image(systemName: bar.unreadLines > 0 ? "bubble.left.fill" : "bubble.left")
                .foregroundStyle(bar.unreadLines > 0 ? Color.accentColor : .secondary)
                .frame(width: 34, height: 24)
                .contentShape(Rectangle())
                .overlay(alignment: .topTrailing) {
                    if bar.unreadLines > 0 {
                        Text(bar.unreadLines > 9 ? "9+" : String(bar.unreadLines))
                            .font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 3).frame(minWidth: 13, minHeight: 13)
                            .background(Capsule().fill(.red))
                    }
                }
        }
        .buttonStyle(.plain)
        .help("Chat")
        .accessibilityLabel("Chat")
        .accessibilityValue(bar.unreadLines > 0 ? "\(bar.unreadLines) unread" : "")
    }
}

/// The first letter of a name, in the color of the person
private struct PersonCircle: View {
    let text: String
    let color: Int

    var body: some View {
        Text(text)
            .font(.system(size: text.count > 1 ? 9 : 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(Color(nsColor: PersonColor.color(color))))
    }
}
