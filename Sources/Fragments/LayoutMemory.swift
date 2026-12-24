import SwiftUI
import UniformTypeIdentifiers

// Photos are immutable imports. Layouts store their filenames and ordering,
// keeping the same local images available across any number of restores.
struct LayoutSnapshot: Codable, Identifiable {
    let id: UUID
    let title: String
    let created: Date
    let scene: Scene
    let tiles: [Tile]
    let rightMargin: Double?
    let tint: String?
    let backdrop: String?
    let wallpaperFile: String?
    let twelveHour: Bool
    let selected: UUID?
    

    init(_ board: Board, title: String, selected: UUID?) {
        self.id = UUID()
        self.created = Date()
        self.scene = board.scene ?? .study
        self.title = title
        self.tiles = board.tiles
        self.rightMargin = board.rightMargin
        self.tint = board.tint
        self.backdrop = board.backdrop
        self.wallpaperFile = board.wallpaperFile
        self.twelveHour = board.twelveHour
        self.selected = selected
        
    }

    func restore(into board: inout Board) {
        board.tiles = tiles
        board.rightMargin = rightMargin
        board.tint = tint
        board.backdrop = backdrop
        board.wallpaperFile = wallpaperFile
        board.twelveHour = twelveHour
        
    }
    var caption: String {
        let count = tiles.reduce(0) { $0 + $1.photos.count }
        return "\(title) · \(tiles.count) tiles · \(count) photos"
    }
}

extension Board {
    mutating func preserveUpgrade() {
        guard bookmarks == nil else { return }
        var items = [LayoutSnapshot(self,title:"Before update",selected:nil)]
        for (key, parkedTiles) in saved ?? [:] {
            guard let space = Scene(rawValue:key), space != (scene ?? .study) else { continue }
            var copy = self
            copy.scene = space
            copy.tiles = parkedTiles
            items.append(LayoutSnapshot(copy,title:"Before update",selected:nil))
        }
        bookmarks = items
    }
    var activeHistory: [LayoutSnapshot] {
        recentLayouts?[(scene ?? .study).rawValue] ?? []
    }
    var activeBookmarks: [LayoutSnapshot] {
        (bookmarks ?? []).filter { $0.scene == (scene ?? .study) }
    }
    var allSnapshots: [LayoutSnapshot] {
        let recent = (recentLayouts ?? [:]).values.flatMap { $0 }
        return (bookmarks ?? []) + recent
    }
    mutating func record(_ title: String, selected: UUID?) {
        let snap = LayoutSnapshot(self,title:title,selected:selected)
        var all = recentLayouts ?? [:]
        let prior = all[snap.scene.rawValue] ?? []
        all[snap.scene.rawValue] = Array(prior.suffix(19)) + [snap]
        recentLayouts = all
    }
    mutating func popLastLayout() -> LayoutSnapshot? {
        guard let snap = activeHistory.last else { return nil }
        recentLayouts?[snap.scene.rawValue]?.removeLast()
        snap.restore(into:&self)
        return snap
    }
    // Reset placement without throwing away selected images or local media.
    func presetPositions() -> [Tile] {
        var available = tiles
        return (scene ?? .study).defaults.map { preset in
            guard let i = available.firstIndex(where:{ $0.type == preset.type }) else { return preset }
            var existing = available.remove(at:i)
            existing.box = preset.box
            return existing
        }
    }
}

extension Store {
    var history: [LayoutSnapshot] { board.activeHistory }
    func checkpoint() {
        board.record("Before edit",selected:selectedID)
    }
    private func canLoadLayout() -> Bool {
        if pendingPhotos > 0 {
            warning = "Wait for your pictures to finish importing first."
            return false
        }
        return true
    }
    // Persist the old layout and its replacement in one SQLite transaction.
    // On a failed write the visible layout stays intact.
    @discardableResult
    func commitLayout(_ next: Board, selected: UUID?) -> Bool {
        guard next.valid else { warning = "This layout is invalid. Your desktop was left unchanged."; return false }
        do {
            if persistent { try Database.write(next) }
        } catch {
            warning = "Could not save the layout. " + error.localizedDescription
            return false
        }
        let refreshImage = board.wallpaperFile != next.wallpaperFile
        board = next
        if refreshImage {
            wallpaperImage = next.wallpaperFile.flatMap { NSImage(contentsOf:Storage.images.appendingPathComponent($0)) }
        }
        if let id = selected, next.tiles.contains(where:{ $0.id == id }) { selectedID = id }
        else { selectedID = next.tiles.first?.id }
        return true
    }
    func activate(_ s: Scene) {
        guard s != scene, canLoadLayout() else { return }
        var next = board
        next.switchTo(s)
        commitLayout(next,selected:nil)
    }
    func undo() {
        guard canLoadLayout() else { return }
        var next = board
        guard let old = next.popLastLayout() else { return }
        commitLayout(next,selected:old.selected)
    }
    func replaceLayout(with tiles: [Tile], reason: String) {
        guard canLoadLayout(), tiles != board.tiles else { return }
        var next = board
        next.record(reason,selected:selectedID)
        next.tiles = tiles
        commitLayout(next,selected:nil)
    }
    func resetLayout() { replaceLayout(with:board.presetPositions(),reason:"Before preset") }
    func restoreSnapshot(_ snapshot: LayoutSnapshot) {
        guard canLoadLayout(), snapshot.scene == scene else { return }
        var next = board
        next.record("Before restore",selected:selectedID)
        snapshot.restore(into:&next)
        commitLayout(next,selected:snapshot.selected)
    }
    @discardableResult
    func saveNamed(_ name: String) -> Bool {
        guard canLoadLayout() else { return false }
        let title = String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(60))
        guard !title.isEmpty else { warning = "Enter a layout name."; return false }
        var next = board
        var list = next.bookmarks ?? []
        list.append(LayoutSnapshot(board,title:title,selected:selectedID))
        next.bookmarks = list
        return commitLayout(next,selected:selectedID)
    }
    func recoverPhotos(for tile: Tile) {
        let picker = NSOpenPanel()
        picker.directoryURL = Storage.images
        picker.prompt = "Use pictures"
        picker.allowedContentTypes = [.image]
        picker.allowsMultipleSelection = tile.type == .gallery
        guard picker.runModal() == .OK else { return }
        let urls = picker.urls
        guard urls.count <= (tile.type == .gallery ? 50 : 1),
              urls.allSatisfy({ $0.deletingLastPathComponent().standardizedFileURL.path == Storage.images.standardizedFileURL.path }),
              let index = board.tiles.firstIndex(where:{ $0.id == tile.id && $0.type == tile.type }) else {
            warning = "Choose pictures inside the Fragments Images folder."
            return
        }
        var next = board
        next.record("Before photo recovery",selected:tile.id)
        next.tiles[index].photos = urls.map { $0.lastPathComponent }
        next.tiles[index].index = 0
        commitLayout(next,selected:tile.id)
    }
}

struct MemoryMenu: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Menu {
            Button("Save layout as…") { askForName() }
            Button("Restore previous layout") { store.undo() }.disabled(store.history.isEmpty)
            if !store.board.activeBookmarks.isEmpty {
                Divider()
                Menu("Saved layouts") {
                    ForEach(Array(store.board.activeBookmarks.reversed())) { snap in
                        Button(snap.caption) { store.restoreSnapshot(snap) }
                    }
                }
            }
            if !store.history.isEmpty {
                Menu("Recent layouts") {
                    ForEach(Array(store.history.reversed())) { snap in
                        Button(snap.created.formatted(date:.abbreviated,time:.standard) + " · " + snap.caption) {
                            store.restoreSnapshot(snap)
                        }
                    }
                }
            }
            Divider()
            Button("Load preset positions") { store.resetLayout() }
            if let old = store.board.importedTiles {
                Button("Load imported board") {
                    store.replaceLayout(with:old,reason:"Before imported board")
                }
            }
        } label: { Label("My layouts",systemImage:"rectangle.stack") }
        .controlSize(.large)
        .help("Save or restore this scene with its photos")
    }
    private func askForName() {
        let alert = NSAlert()
        let input = NSTextField(frame:CGRect(x:0,y:0,width:270,height:24))
        input.stringValue = store.scene.rawValue + " " + String(store.board.activeBookmarks.count+1)
        alert.messageText = "Save this layout"
        alert.informativeText = "Keep the positions and selected pictures together in " + store.scene.rawValue + "."
        alert.accessoryView = input
        alert.addButton(withTitle:"Save")
        alert.addButton(withTitle:"Cancel")
        alert.window.initialFirstResponder = input
        input.selectText(nil)
        if alert.runModal() == .alertFirstButtonReturn { store.saveNamed(input.stringValue) }
    }
}
