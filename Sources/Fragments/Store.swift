import SwiftUI
import AppKit
import UserNotifications
import UniformTypeIdentifiers

final class Store: ObservableObject {
    @Published var board: Board { didSet { queueSave(); refresh() } }
    @Published var blocked = false
    @Published var tab = 0
    @Published var hidden = false
    let weather = Forecast()
    let metrics = Metrics()
    let events = Agenda()
    var reveal: () -> Void = {}
    var showDesktop: () -> Void = {}
    var refreshWallpaper: () -> Void = {}
    var focus: FocusSession { board.focus ?? FocusSession() }
    var scene: Scene { board.scene ?? .study }
    func select(_ id: UUID) { selectedID = id; tab = 0 }
    func choosePaths(_ tile: Tile) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = tile.type == .shortcuts
        panel.allowsMultipleSelection = tile.type != .video
        if tile.type == .music { panel.allowedContentTypes = [.audio] }
        if tile.type == .video { panel.allowedContentTypes = [.movie] }
        guard panel.runModal() == .OK, let i = board.tiles.firstIndex(where:{ $0.id == tile.id }) else { return }
        checkpoint()
        board.tiles[i].paths = Array(panel.urls.prefix(tile.type == .shortcuts ? 6 : 100)).map { $0.path }
        board.tiles[i].index = 0
    }
    func pickMovie() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        guard panel.runModal() == .OK, let path = panel.url?.path else { return }
        board.motionWallpaper = path
        board.movieActive = true
        refreshWallpaper()
    }
    @Published var warning: String?
    @Published var workspaceSize = CGSize(width:1440,height:900)
    var refresh: () -> Void = {}
    var inspect: (UUID) -> Void = { _ in }
    var conceal: () -> Void = {}
    var applyDesktop: () -> Void = {}
    var restore: () -> Void = {}
    @Published var selectedID: UUID?
    @Published var wallpaperImage: NSImage?
    func pickBackground() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let name = try Storage.importPhoto(url)
            wallpaperImage = NSImage(contentsOf:Storage.images.appendingPathComponent(name))
            board.wallpaperFile = name
        } catch { warning = error.localizedDescription }
    }
    private var pending: DispatchWorkItem?
    private lazy var center = UNUserNotificationCenter.current()
    @Published private(set) var focusAlarmActive = false
    private var focusAlarmTimer: Timer?
    private var focusAlarmSound: NSSound?
    private var focusAlarmDeadline: Date?
    private func ringFocusAlarm() {
        guard persistent else { return }
        dismissFocusAlarm()
        focusAlarmActive = true
        focusAlarmDeadline = Date().addingTimeInterval(20)
        focusAlarmSound = NSSound(named:"Glass")
        playFocusSound()
        let timer = Timer(timeInterval:2, repeats:true) { [weak self] _ in
            guard let self = self else { return }
            if let limit = self.focusAlarmDeadline, Date() < limit {
                self.playFocusSound()
            } else {
                self.dismissFocusAlarm()
            }
        }
        focusAlarmTimer = timer
        RunLoop.main.add(timer, forMode:.common)
    }
    private func playFocusSound() {
        if let sound = focusAlarmSound {
            sound.stop()
            if sound.play() { return }
        }
        NSSound.beep()
    }
    func dismissFocusAlarm() {
        focusAlarmTimer?.invalidate()
        focusAlarmTimer = nil
        focusAlarmSound?.stop()
        focusAlarmSound = nil
        focusAlarmDeadline = nil
        if focusAlarmActive { focusAlarmActive = false }
    }

    @discardableResult
    func completeFocusIfDue(now: Date = Date()) -> Bool {
        var done = focus
        guard done.finishIfDue(now:now) else { return false }
        board.focus = done
        save()
        ringFocusAlarm()
        return true
    }

    let persistent: Bool
    @Published var pendingPhotos = 0
    init(_ board: Board, persistent: Bool = true) {
        self.board = board
        self.persistent = persistent
    }
    private func queueSave() {
        guard persistent else { return }
        pending?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.save() }
        pending = job
        DispatchQueue.main.asyncAfter(deadline:.now()+0.35,execute:job)
    }
    func save() {
        guard persistent else { return }
        do { try Database.write(board) }
        catch { warning = "Could not save changes. " + error.localizedDescription }
    }
    func add(_ kind: Kind) {
        var tile = Tile(type:kind,box:[25,25,24,26],radius:16)
        var updated = board.tiles
        if Layout.place(&tile,in:workspaceSize,around:updated) || board.collision == false {
            updated.append(tile)
        } else if let arranged = Layout.arranged(updated+[tile],size:workspaceSize) {
            updated = arranged
            warning = "Made room with Arrange. Undo restores the last layout."
        } else {
            warning = "No free space. Remove a tile or turn off Prevent overlap."
            return
        }
        checkpoint()
        board.tiles = updated
        select(tile.id)
    }
    func arrange() {
        guard let next = Layout.arranged(board.tiles,size:workspaceSize) else {
            warning = "Too many tiles to fit. Try a smaller Finder margin."
            return
        }
        checkpoint()
        board.tiles = next
    }
    func choose(_ tile: Tile) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = tile.type == .gallery
        if panel.runModal() == .OK { importFiles(panel.urls,for:tile) }
    }
    func importFiles(_ urls: [URL], for tile: Tile) {
        guard !urls.isEmpty else { return }
        let limit = tile.type == .gallery ? 50 : 1
        guard urls.count <= limit else { warning = "Choose up to \(limit) images."; return }
        pendingPhotos += 1
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let names = try urls.map { url in try autoreleasepool { try Storage.importPhoto(url) } }
                DispatchQueue.main.async {
                    defer { self.pendingPhotos -= 1; self.save() }
                    guard let i = self.board.tiles.firstIndex(where: { $0.id == tile.id && $0.photos == tile.photos }) else {
                        self.warning = "The tile changed. You can recover the new images from Saved pictures."
                        return
                    }
                    self.checkpoint()
                    self.board.tiles[i].photos = names
                    self.board.tiles[i].index = 0
                }
            } catch { DispatchQueue.main.async { self.pendingPhotos -= 1; self.warning = "Image import failed. " + error.localizedDescription } }
        }
    }
    func complete(_ task: Reminder) {
        board.reminders.removeAll { $0.id == task.id }
        guard persistent else { return }
        center.removePendingNotificationRequests(withIdentifiers:[task.id])
        center.removeDeliveredNotifications(withIdentifiers:[task.id])
    }
    func schedule(_ task: Reminder) {
        board.reminders.append(task)
        board.reminders.sort { $0.due < $1.due }
        save()
        notify(task)
    }
    private func notify(_ task: Reminder) {
        guard persistent else { return }
        let options: UNAuthorizationOptions = task.id == "fragments.focus" ? [.alert,.sound] : [.alert]
        center.requestAuthorization(options:options) { granted, _ in
            DispatchQueue.main.async {
                if task.id == "fragments.focus" {
                    guard self.focus.end == task.due else { return }
                } else if !self.board.reminders.contains(where: { $0.id == task.id }) { return }
                guard granted else {
                    self.warning = task.id == "fragments.focus"
                        ? "Focus will ring while Fragments is running. Enable Notifications for Fragments for completion alerts."
                        : "Reminder saved here. Enable Fragments in System Settings → Notifications for banners."
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Fragments"
                content.body = task.text
                if task.id == "fragments.focus" { content.sound = .default }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,task.due.timeIntervalSinceNow),repeats:false)
                self.center.add(UNNotificationRequest(identifier:task.id,content:content,trigger:trigger)) { error in
                    if let error { DispatchQueue.main.async { self.warning = error.localizedDescription } }
                }
            }
        }
    }
    func setFocus(_ value: FocusSession) {
        let key = "fragments.focus"
        dismissFocusAlarm()
        if persistent {
            center.removePendingNotificationRequests(withIdentifiers:[key])
            center.removeDeliveredNotifications(withIdentifiers:[key])
        }
        board.focus = value
        if let due = value.end { notify(Reminder(id:key,text:"Focus complete. Take a break.",due:due)) }
        save()
    }
    @discardableResult
    func setFocusDuration(_ seconds: Int) -> Bool {
        guard (1...86400).contains(seconds) else { return false }
        setFocus(FocusSession(duration:seconds,paused:seconds))
        return true
    }
    func toggleFocus() {
        if focusAlarmActive { dismissFocusAlarm(); return }
        if completeFocusIfDue() { return }
        var value = focus
        value.toggle()
        setFocus(value)
    }
}
