// Keeps the clips, on this Mac only, in a file no other account can read.

import AppKit
import Observation

@MainActor @Observable
final class Store {
    static let shared = Store()
    private(set) var clips: [Clip] = []
    /// Shown in the panel when the list couldn't be read or saved.
    private(set) var problem: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var file: URL { folder.appendingPathComponent("clips.json") }

    static var days: Int {
        get { let d = UserDefaults.standard.integer(forKey: "keepDays"); return d > 0 ? d : 90 }
        set { UserDefaults.standard.set(newValue, forKey: "keepDays"); shared.prune() }
    }

    private init() {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Whence")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        load()
    }

    private func load() {
        guard let data = try? Data(contentsOf: file) else { return }
        if let saved = try? JSONDecoder().decode([Clip].self, from: data) {
            clips = Shelf.pruned(saved, days: Self.days)
        } else {
            // Set it aside rather than write over it.
            let name = "clips-unreadable-\(Int(Date().timeIntervalSince1970)).json"
            try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent(name))
            problem = "Your earlier clips couldn't be read. They're kept in \(name)."
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(clips)
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            problem = "Couldn't save: \(error.localizedDescription)"
        }
    }

    func add(_ clip: Clip) {
        clips = Shelf.pruned(Shelf.adding(clip, to: clips), days: Self.days)
        save()
    }
    func prune() { clips = Shelf.pruned(clips, days: Self.days); save() }
    func star(_ id: UUID) {
        guard let i = clips.firstIndex(where: { $0.id == id }) else { return }
        clips[i].starred.toggle()
        save()
    }
    func remove(_ id: UUID) { clips.removeAll { $0.id == id }; save() }
    func clear() { clips.removeAll { !$0.starred }; save() }
}
