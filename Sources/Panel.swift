// The window with your clips: ⌃⌥C opens it over whatever you're doing, and the app in front stays in front.

import AppKit
import Observation
import SwiftUI

final class ClipPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    // A menu bar app has no Edit menu, so the usual keys have to be passed on by hand.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, let key = event.charactersIgnoringModifiers {
            let map = ["a": "selectAll:", "c": "copy:", "v": "paste:", "x": "cut:", "z": "undo:"]
            if let action = map[key], NSApp.sendAction(NSSelectorFromString(action), to: nil, from: self) { return true }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor @Observable
final class PanelModel {
    static let shared = PanelModel()
    var query = "" { didSet { selected = shown.first?.id } }
    var starredOnly = false { didSet { selected = shown.first?.id } }
    var selected: UUID?
    /// Goes up each time the panel opens, so the search field takes the keyboard again.
    var opened = 0
    var trusted = AXIsProcessTrusted()

    var shown: [Clip] {
        let all = Store.shared.clips
        return Shelf.search(starredOnly ? all.filter(\.starred) : all, query)
    }
    var current: Clip? { shown.first { $0.id == selected } }

    func move(_ by: Int) {
        let list = shown
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == selected } ?? 0
        selected = list[min(max(i + by, 0), list.count - 1)].id
    }
    func delete(_ id: UUID) {
        if id == selected {
            let list = shown
            if let i = list.firstIndex(where: { $0.id == id }) { selected = i + 1 < list.count ? list[i + 1].id : (i > 0 ? list[i - 1].id : nil) }
        }
        Store.shared.remove(id)
    }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    static let shared = PanelController()
    private var panel: ClipPanel?
    private var keys: Any?

    func toggle() { if panel?.isVisible == true { hide() } else { show() } }

    func show() {
        let p = panel ?? make()
        panel = p
        let m = PanelModel.shared
        m.query = ""; m.starredOnly = false
        m.selected = m.shown.first?.id
        m.trusted = AXIsProcessTrusted()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let area = screen?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: area.midX - p.frame.width / 2, y: area.midY - p.frame.height / 2 + area.height * 0.08))
        }
        p.makeKeyAndOrderFront(nil)
        m.opened += 1
        if keys == nil {
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
                MainActor.assumeIsolated { PanelController.shared.pressed(e) } ? nil : e
            }
        }
    }

    func hide() {
        panel?.orderOut(nil)
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
    }

    func windowDidResignKey(_ notification: Notification) { hide() }

    private func make() -> ClipPanel {
        let p = ClipPanel(contentRect: NSRect(x: 0, y: 0, width: 580, height: 480),
                          styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView], backing: .buffered, defer: false)
        p.titleVisibility = .hidden
        p.titlebarAppearsTransparent = true
        p.isMovableByWindowBackground = true
        p.level = .floating
        p.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.delegate = self
        p.contentView = NSHostingView(rootView: PanelView())
        return p
    }

    private func pressed(_ e: NSEvent) -> Bool {
        guard panel?.isKeyWindow == true else { return false }
        let m = PanelModel.shared
        let command = e.modifierFlags.contains(.command)
        let option = e.modifierFlags.contains(.option)
        switch e.keyCode {
        case 53: hide(); return true                                   // Esc
        case 125: m.move(1); return true                               // Down
        case 126: m.move(-1); return true                              // Up
        case 36, 76:                                                   // Return
            if let c = m.current { paste(c, as: command ? .withSource : (option ? .reference : .text)) }
            return true
        case 51 where command:                                         // Command-Delete
            if let c = m.current { m.delete(c.id) }
            return true
        case 2 where command:                                          // Command-D
            if let c = m.current { Store.shared.star(c.id) }
            return true
        case 31 where command:                                         // Command-O
            if let c = m.current { open(c.source) }
            return true
        default: return false
        }
    }

    /// Puts it on the clipboard and, with Accessibility allowed, presses ⌘V in the app you were in.
    func paste(_ clip: Clip, as style: PasteStyle) {
        let board = NSPasteboard.general
        board.clearContents()
        board.setString(Write.out(clip, as: style), forType: .string)
        board.setString("1", forType: Watcher.mine)
        hide()
        guard AXIsProcessTrusted() else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            let source = CGEventSource(stateID: .combinedSessionState)
            for down in [true, false] {
                let e = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down)
                e?.flags = .maskCommand
                e?.post(tap: .cghidEventTap)
            }
        }
    }

    func open(_ source: Source) {
        if let file = source.file {
            let url = URL(fileURLWithPath: file)
            guard FileManager.default.fileExists(atPath: file) else { NSSound.beep(); return }
            hide()
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else if let url = source.url.flatMap({ URL(string: $0) }) {
            hide()
            NSWorkspace.shared.open(url)
        } else { NSSound.beep() }
    }
}

// MARK: - Views

struct PanelView: View {
    @FocusState private var searching: Bool
    var body: some View {
        @Bindable var m = PanelModel.shared
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search words, titles or websites", text: $m.query).textFieldStyle(.plain).font(.system(size: 16)).focused($searching)
                Button { m.starredOnly.toggle() } label: { Image(systemName: m.starredOnly ? "star.fill" : "star") }
                    .buttonStyle(.plain).foregroundStyle(m.starredOnly ? Color.orange : Color.secondary).help("Show only starred")
            }
            .padding(.horizontal, 16).frame(height: 50)
            Divider()
            if let problem = Store.shared.problem { Banner(text: problem) }
            if !m.trusted { AccessBanner() }
            ClipList()
            Divider()
            Footer()
        }
        .frame(width: 580, height: 480)
        .background(.regularMaterial)
        .ignoresSafeArea()
        .onChange(of: m.opened, initial: true) { _, _ in searching = true }
    }
}

private struct ClipList: View {
    var body: some View {
        let m = PanelModel.shared
        let clips = m.shown
        if clips.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "quote.opening").font(.system(size: 30)).foregroundStyle(.tertiary)
                Text(Store.shared.clips.isEmpty ? "Copy some text and it appears here" : "Nothing matches").font(.system(size: 14, weight: .medium))
                Text("Whence remembers where each piece came from.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) { ForEach(clips) { clip in ClipRow(clip: clip, selected: clip.id == m.selected).id(clip.id) } }
                        .padding(8)
                }
                .onChange(of: m.selected) { _, id in if let id { scroll.scrollTo(id) } }
            }
        }
    }
}

private struct ClipRow: View {
    let clip: Clip
    let selected: Bool
    @State private var hover = false
    var body: some View {
        let fill: Color = selected ? Color.accentColor.opacity(0.22) : (hover ? Color.primary.opacity(0.06) : Color.clear)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(preview).font(.system(size: 13)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                SourceLine(clip: clip)
            }
            if clip.starred || hover || selected {
                Button { Store.shared.star(clip.id) } label: { Image(systemName: clip.starred ? "star.fill" : "star") }
                    .buttonStyle(.plain).foregroundStyle(clip.starred ? Color.orange : Color.secondary).help("Star to keep it (⌘D)")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { PanelController.shared.paste(clip, as: .text) }
        .simultaneousGesture(TapGesture().onEnded { PanelModel.shared.selected = clip.id })
        .contextMenu {
            Button("Paste") { PanelController.shared.paste(clip, as: .text) }
            Button("Paste with Source") { PanelController.shared.paste(clip, as: .withSource) }
            Button("Paste Reference") { PanelController.shared.paste(clip, as: .reference) }
            Divider()
            Button("Open Source") { PanelController.shared.open(clip.source) }.disabled(clip.source.url == nil && clip.source.file == nil)
            Button("Delete") { PanelModel.shared.delete(clip.id) }
        }
    }
    private var preview: String {
        clip.text.prefix(400).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

private struct SourceLine: View {
    let clip: Clip
    var body: some View {
        let s = clip.source
        HStack(spacing: 5) {
            if let icon = Icons.of(s.bundleID) { Image(nsImage: icon).resizable().frame(width: 14, height: 14) }
            Text(s.name).lineLimit(1).truncationMode(.middle)
            if let detail { Text(detail).foregroundStyle(.tertiary).lineLimit(1).fixedSize() }
            Spacer(minLength: 6)
            Text(clip.date, format: .relative(presentation: .named)).foregroundStyle(.tertiary).lineLimit(1).fixedSize()
        }
        .font(.system(size: 11)).foregroundStyle(.secondary)
        .help(s.url ?? s.file ?? s.app)
    }
    private var detail: String? {
        if let page = clip.source.page { return "p. \(page)" }
        guard let host = clip.source.host, host != clip.source.name else { return nil }
        return host
    }
}

@MainActor
private enum Icons {
    private static var kept: [String: NSImage] = [:]
    static func of(_ id: String) -> NSImage? {
        if let hit = kept[id] { return hit }
        guard !id.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        kept[id] = icon
        return icon
    }
}

private struct Footer: View {
    var body: some View {
        let clip = PanelModel.shared.current
        HStack(spacing: 8) {
            action("Paste", "↩", clip, .text)
            action("With source", "⌘↩", clip, .withSource)
            action("Reference", "⌥↩", clip, .reference)
            Spacer()
            Button("Open source  ⌘O") { if let clip { PanelController.shared.open(clip.source) } }
                .disabled(clip?.source.url == nil && clip?.source.file == nil)
        }
        .controlSize(.regular)
        .padding(.horizontal, 12).frame(height: 46)
    }
    private func action(_ name: String, _ key: String, _ clip: Clip?, _ style: PasteStyle) -> some View {
        Button("\(name)  \(key)") { if let clip { PanelController.shared.paste(clip, as: style) } }.disabled(clip == nil)
    }
}

private struct Banner: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.vertical, 8).background(Color.orange.opacity(0.15))
    }
}

private struct AccessBanner: View {
    var body: some View {
        HStack {
            Text("Allow Accessibility so Whence can see page titles and file names, and paste for you.").font(.system(size: 12))
            Spacer()
            Button("Allow…") { AppDelegate.askForAccess() }
        }
        .padding(.horizontal, 16).padding(.vertical, 8).background(Color.accentColor.opacity(0.12))
    }
}
