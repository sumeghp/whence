import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem?
    private var hotKey: EventHotKeyRef?
    private var hotKeyTaken = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let i = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        i.button?.image = NSImage(systemSymbolName: "quote.opening", accessibilityDescription: "Whence")
        let menu = NSMenu()
        menu.delegate = self
        i.menu = menu
        item = i
        Watcher.shared.start()
        registerKey()
        if !UserDefaults.standard.bool(forKey: "asked") {
            UserDefaults.standard.set(true, forKey: "asked")
            Self.askForAccess()
        }
    }

    static func askForAccess() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    private func registerKey() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            Task { @MainActor in PanelController.shared.toggle() }
            return noErr
        }, 1, &spec, nil, nil)
        let id = EventHotKeyID(signature: 0x57484E43, id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKey)
        hotKeyTaken = status != noErr
    }

    // MARK: menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector?, on: Bool = false, to m: NSMenu? = nil, tag: Int = 0) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
            i.tag = tag
            (m ?? menu).addItem(i)
        }
        let recent = Store.shared.clips.prefix(8)
        if recent.isEmpty { add("Copy some text and it appears here", nil) }
        for clip in recent { menu.addItem(row(clip)) }
        menu.addItem(.separator())
        add(hotKeyTaken ? "Search All Clips… (⌃⌥C is used by another app)" : "Search All Clips…  ⌃⌥C", #selector(openPanel))
        add("Pause", #selector(pause), on: Watcher.shared.paused)
        menu.addItem(.separator())
        if !AXIsProcessTrusted() { add("Allow Accessibility…", #selector(allow)) }
        let keep = NSMenu()
        for (name, days) in [("30 days", 30), ("90 days", 90), ("1 year", 365)] {
            add(name, #selector(keepFor(_:)), on: Store.days == days, to: keep, tag: days)
        }
        let holder = NSMenuItem(title: "Keep Clips For", action: nil, keyEquivalent: "")
        holder.submenu = keep
        menu.addItem(holder)
        add("Open at Login", #selector(login), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Export as Markdown…", #selector(export))
        add("Clear All but Starred…", #selector(clear))
        menu.addItem(.separator())
        add("Quit Whence", #selector(quit))
    }

    /// The words, with where they came from underneath.
    private func row(_ clip: Clip) -> NSMenuItem {
        let i = NSMenuItem(title: Write.short(clip.text, 46), action: #selector(pasteClip(_:)), keyEquivalent: "")
        i.target = self
        i.representedObject = clip.id
        let words = NSMutableAttributedString(string: (clip.starred ? "★ " : "") + i.title + "\n", attributes: [.font: NSFont.menuFont(ofSize: 13)])
        var place = Write.short(clip.source.name, 44)
        if let page = clip.source.page { place += ", p. \(page)" }
        else if let host = clip.source.host, host != clip.source.name { place = Write.short(clip.source.name, 30) + " · " + host }
        words.append(NSAttributedString(string: place, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor]))
        i.attributedTitle = words
        if let icon = Icons.of(clip.source.bundleID)?.copy() as? NSImage {
            icon.size = NSSize(width: 18, height: 18)
            i.image = icon
        }
        i.toolTip = String(clip.text.prefix(600)) + "\n\nClick to paste. ⌘-click adds the source. ⌥-click pastes a reference."
        return i
    }

    @objc private func pasteClip(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID, let clip = Store.shared.clips.first(where: { $0.id == id }) else { return }
        let keys = NSEvent.modifierFlags
        PanelController.shared.paste(clip, as: keys.contains(.command) ? .withSource : (keys.contains(.option) ? .reference : .text))
    }

    @objc private func openPanel() { PanelController.shared.show() }
    @objc private func pause() { Watcher.shared.paused.toggle(); item?.button?.appearsDisabled = Watcher.shared.paused }
    @objc private func allow() { Self.askForAccess() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func keepFor(_ sender: NSMenuItem) {
        // A shorter time deletes clips, so say how many first.
        let gone = Store.shared.clips.count - Shelf.pruned(Store.shared.clips, days: sender.tag).count
        if gone > 0, !confirm("Delete \(gone) older clips?", "They're older than \(sender.title). Starred clips stay.", "Delete") { return }
        Store.days = sender.tag
    }

    @objc private func login() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
        } catch {
            _ = confirm("Couldn't change Open at Login", error.localizedDescription, nil)
        }
    }

    @objc private func export() {
        NSApp.activate(ignoringOtherApps: true)
        let save = NSSavePanel()
        save.nameFieldStringValue = "Whence clips.md"
        guard save.runModal() == .OK, let url = save.url else { return }
        do { try Write.markdown(Store.shared.clips).write(to: url, atomically: true, encoding: .utf8) }
        catch { _ = confirm("Couldn't export", error.localizedDescription, nil) }
    }

    @objc private func clear() {
        if confirm("Clear all clips that aren't starred?", "This can't be undone.", "Clear") { Store.shared.clear() }
    }

    /// With no action name it only tells, and there's nothing to agree to.
    private func confirm(_ title: String, _ detail: String, _ action: String?) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = detail
        a.addButton(withTitle: action ?? "OK")
        if action != nil { a.addButton(withTitle: "Cancel") }
        return a.runModal() == .alertFirstButtonReturn && action != nil
    }
}
