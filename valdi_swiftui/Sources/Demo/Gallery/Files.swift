import Foundation
import SwiftUI

/// What an app keeps, and where: `tools/files_check.mjs` uses it and loads the page again.
struct FilesGallery: View {
    var body: some View {
        NavigationStack {
            List {
                SettingsSection()
                PlacesSection()
                NotesSection()
            }
            .navigationTitle("Files")
        }
    }
}

/// Files in Documents, which the user makes, changes and removes.
private struct NotesSection: View {
    private struct Note: Identifiable {
        let id: String, text: String
    }
    @State private var notes: [Note] = []
    @State private var problem: String?
    @Environment(\.scenePhase) private var phase
    private var folder: URL { URL.documentsDirectory.appendingPathComponent("Notes", isDirectory: true) }

    var body: some View {
        Section("Notes in Documents") {
            Button("Add a note") {
                attempt { try "note \(notes.count + 1)".write(to: folder.appendingPathComponent("\(notes.count + 1).txt"), atomically: false, encoding: .utf8) }
            }
            Button("Rename the first") { if let first = notes.first?.id { attempt { try FileManager.default.moveItem(at: folder.appendingPathComponent(first), to: folder.appendingPathComponent("renamed \(first)")) } } }
            Button("Remove the last") { if let last = notes.last?.id { attempt { try FileManager.default.removeItem(at: folder.appendingPathComponent(last)) } } }
            if let problem { Text(problem).foregroundStyle(.red) }
            ForEach(notes) { note in
                Button("\(note.id), \(note.text)") { attempt { try (note.text + "!").write(to: folder.appendingPathComponent(note.id), atomically: true, encoding: .utf8) } }
            }
        }
        .onAppear(perform: list)
        .onChange(of: phase) {
            guard phase == .background else { return }
            attempt { try "saved when the app was left".write(to: folder.appendingPathComponent("left.txt"), atomically: true, encoding: .utf8) }
        }
    }
    private func attempt(_ change: () throws -> Void) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try change()
            problem = nil
        } catch CocoaError.fileWriteVolumeReadOnly { problem = "The volume is read only"
        } catch CocoaError.fileWriteOutOfSpace { problem = "There is no space"
        } catch { problem = "\(error)" }
        list()
    }
    private func list() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        notes = names.sorted().map { Note(id: $0, text: (try? String(contentsOf: folder.appendingPathComponent($0), encoding: .utf8)) ?? "") }
    }
}

/// What is kept by a name.
private struct SettingsSection: View {
    @AppStorage("gallery.files.kept") private var isKept = false
    @SceneStorage("gallery.files.count") private var count = 0
    @State private var starts = 0
    @State private var names: [String] = []
    private static let own = UserDefaults(suiteName: "gallery.files")!

    var body: some View {
        Section("Settings") {
            Toggle("Kept by the app", isOn: $isKept)
            Button("Counted in this window: \(count)") { count += 1 }
            // Past every view, as a model does it.
            Button("Names: \(names.joined(separator: ", "))") {
                names.append("n\(names.count + 1)")
                Self.own.set(["all": names, "sizes": names.map(\.count)], forKey: "names")
            }
            LabeledContent("Starts", value: "\(starts)")
        }
        .onAppear {
            starts = UserDefaults.standard.integer(forKey: "gallery.files.starts") + 1
            UserDefaults.standard.set(starts, forKey: "gallery.files.starts")
            let kept = Self.own.dictionary(forKey: "names")
            names = kept?["sizes"] as? [Int] == (kept?["all"] as? [String])?.map(\.count) ? kept?["all"] as? [String] ?? [] : ["damaged"]
        }
    }
}

/// One file in each place that has a rule of its own.
private struct PlacesSection: View {
    private static let places: [(name: String, folder: URL)] = [
        ("Application Support", .applicationSupportDirectory), ("Caches", .cachesDirectory), ("tmp", FileManager.default.temporaryDirectory),
    ]
    @State private var found: [String: Bool] = [:]

    var body: some View {
        Section("Places") {
            ForEach(Self.places, id: \.name) { name, _ in LabeledContent(name, value: found[name] == true ? "kept" : "new") }
        }
        .onAppear {
            for (name, folder) in Self.places {
                let file = folder.appendingPathComponent("gallery.txt")
                found[name] = FileManager.default.fileExists(atPath: file.path)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? Data(name.utf8).write(to: file)
            }
        }
    }
}
