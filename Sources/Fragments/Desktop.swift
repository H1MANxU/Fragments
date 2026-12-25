import SwiftUI
import AppKit
import Darwin
import UserNotifications

final class DesktopHost<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class BoardWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    var editTile: (() -> Void)?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown && event.clickCount == 2, let editTile {
            editTile()
            return
        }
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            if !NSApp.isActive { NSApp.activate() }
            if !isKeyWindow { makeKey() }
        }
        super.sendEvent(event)
    }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) {
        makeFirstResponder(nil)
    }
}

@main
@MainActor
final class Desktop: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var zOrder: [UUID] = []
    private var windows: [UUID:BoardWindow] = [:]
    private var videoWindow: NSWindow?
    private var videoView: MovieView?
    private let automation = Automation()
    private var clock: Timer?
    private var lastMinute = -1
    private var sampleCounter = 0
    private var scheduled = false
    private var settings: NSWindow!
    private var status: NSStatusItem!
    private var focusAlarmItem: NSMenuItem?
    private var store: Store!
    // Optional progress signal for Launch.command. Only a locally generated UUID
    // is accepted, and failure to write the temporary file never blocks startup.
    private static func reportLaunch(_ stage: String) {
        let args = CommandLine.arguments
        guard let pos = args.firstIndex(of:"--launch-check"), pos+1 < args.count,
              let token = UUID(uuidString:args[pos+1]) else { return }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Fragments-" + token.uuidString)
        try? stage.write(to:file,atomically:true,encoding:.utf8)
    }
    static func main() {
        Self.reportLaunch("Starting AppKit")
        let app = NSApplication.shared
        if CommandLine.arguments.dropFirst().contains("--self-test") {
            setbuf(stdout, nil)
            print("Starting AppKit in test mode")
            app.setActivationPolicy(.accessory)
            app.finishLaunching()
            do { try SelfTest.run() }
            catch {
                print("FAIL  \(error)")
                exit(EXIT_FAILURE)
            }
            return
        }
        let desktop = Desktop()
        app.delegate = desktop
        app.setActivationPolicy(.regular)
        withExtendedLifetime(desktop) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.reportLaunch("Reading saved layout")
        do { store = Store(try Storage.load()) }
        catch {
            let alert = NSAlert(error:error)
            alert.informativeText += "\nYour saved board was left unchanged. Check " + Storage.root.path
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        Self.reportLaunch("Preparing menu bar")
        UNUserNotificationCenter.current().delegate = self
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        status.button?.image = NSImage(systemSymbolName:"rectangle.3.group.fill",accessibilityDescription:"Fragments")
        status.button?.title = " F"
        let menu = NSMenu()
        for (title,action) in [("Open Fragments…",#selector(openStudio)),("Show Tiles",#selector(displayTiles)),
                               ("Hide Tiles",#selector(hideTiles)),
                               ("Apply copied update…",#selector(applyUpdate)),("Show Local Files",#selector(files)),("Quit Fragments",#selector(quit))] {
            menu.addItem(withTitle:title,action:action,keyEquivalent:"").target = self
        }
        let profiles = NSMenu()
        for mode in Scene.allCases {
            profiles.addItem(withTitle:mode.rawValue,action:#selector(changeScene(_:)),keyEquivalent:"").target = self
        }
        let entry = NSMenuItem(title:"Layouts",action:nil,keyEquivalent:"")
        entry.submenu = profiles
        menu.insertItem(entry,at:1)
        let alarmItem = NSMenuItem(title:"Dismiss Focus alarm", action:#selector(dismissFocusAlarm), keyEquivalent:"")
        alarmItem.target = self
        alarmItem.isHidden = true
        menu.insertItem(alarmItem,at:1)
        focusAlarmItem = alarmItem
        status.menu = menu
        let editMenu = NSMenu()
        let edit = NSMenuItem(title:"Edit",action:nil,keyEquivalent:"")
        edit.submenu = editMenu
        let bar = NSMenu()
        let appMenu = NSMenu()
        let root = NSMenuItem()
        root.submenu = appMenu
        bar.addItem(root)
        appMenu.addItem(withTitle:"Settings…",action:#selector(openStudio),keyEquivalent:",").target = self
        appMenu.addItem(withTitle:"Close Settings",action:#selector(closeStudio),keyEquivalent:"w").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:"Quit Fragments",action:#selector(quit),keyEquivalent:"q").target = self
        bar.addItem(edit)
        NSApp.mainMenu = bar
        for (title,key,action) in [("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
            editMenu.addItem(withTitle:title,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        store.board.locked = true
        store.save()
        if let file = store.board.wallpaperFile {
            store.wallpaperImage = NSImage(contentsOf:Storage.images.appendingPathComponent(file))
        }
        store.refresh = { [weak self] in self?.queueLayout() }
        store.inspect = { [weak self] id in self?.store.select(id); self?.openStudio() }
        store.conceal = { [weak self] in self?.hideTiles() }
        store.applyDesktop = { [weak self] in self?.applyDesktop() }
        store.restore = { [weak self] in self?.restore() }
        store.showDesktop = { [weak self] in self?.displayTiles(); self?.closeStudio() }
        store.reveal = { [weak self] in self?.openStudio() }
        store.refreshWallpaper = { [weak self] in self?.syncMovie() }
        Self.reportLaunch("Preparing desktop tiles")
        syncTiles()
        syncMovie()
        Self.reportLaunch("Creating Studio")
        settings = NSWindow(contentRect:NSRect(x:0,y:0,width:1150,height:690),
            styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        settings.title = "Fragments"
        settings.isReleasedWhenClosed = false
        settings.contentView = NSHostingView(rootView:Studio().environmentObject(store))
        settings.setContentSize(NSSize(width:1150,height:690))
        settings.contentMinSize = NSSize(width:925,height:540)
        settings.center()
        settings.setFrameAutosaveName("FragmentsStudio")
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(appChanged(_:)),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        let timer = Timer(timeInterval:1,target:self,selector:#selector(onTimer(_:)),userInfo:nil,repeats:true)
        clock = timer
        RunLoop.main.add(timer,forMode:.common)
        tick()
        openStudio()
        DispatchQueue.main.async { [weak self] in
            if self?.settings?.isVisible == true { Desktop.reportLaunch("Studio visible") }
        }
    }
    @objc func changeScene(_ item: NSMenuItem) {
        if let scene = Scene(rawValue:item.title) { store.activate(scene) }
    }
    @objc func appChanged(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier else { return }
        automation.activated(id,store)
    }
    @objc private func onTimer(_ timer: Timer) { tick() }
    private func tick() {
        let now = Date()
        let minute = Int(now.timeIntervalSince1970/60)
        if lastMinute != minute {
            lastMinute = minute
            automation.tick(store,now:now)
            store.weather.refresh(store.board.city)
            store.events.reload(store.board.agenda == true)
        }
        store.completeFocusIfDue(now:now)
        let focus = store.focus
        if store.focusAlarmActive || (focus.end == nil && focus.paused == 0) {
            status.button?.title = " F · Done"
        } else if focus.end != nil {
            let left = focus.remaining(now)
            status.button?.title = String(format:" F · %02d:%02d",left/60,left%60)
        } else {
            status.button?.title = " F"
        }
        focusAlarmItem?.isHidden = !store.focusAlarmActive
        if sampleCounter%3 == 0 && (!store.hidden || settings.isVisible) && store.board.tiles.contains(where:{ $0.type == .status }) {
            store.metrics.sample()
        }
        sampleCounter = (sampleCounter+1)%60
    }
    private func syncMovie() {
        guard let screen = NSScreen.screens.first, store.board.movieActive == true,
              let path = store.board.motionWallpaper, FileManager.default.fileExists(atPath:path) else {
            videoView?.stop()
            videoWindow?.orderOut(nil)
            if store.board.movieActive == true { store.warning = "Wallpaper video missing. Choose another file." }
            return
        }
        if videoWindow == nil {
            let w = NSWindow(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
            w.ignoresMouseEvents = true
            w.isReleasedWhenClosed = false
            w.hasShadow = false
            w.hidesOnDeactivate = false
            w.collectionBehavior = [.stationary,.ignoresCycle,.fullScreenNone,.canJoinAllSpaces]
            w.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopWindow))+1)
            let v = MovieView(frame:CGRect(origin:.zero,size:screen.frame.size))
            w.contentView = v
            videoView = v
            videoWindow = w
        }
        videoWindow?.setFrame(screen.frame,display:true)
        videoView?.load(path,fill:true,play:true)
        videoWindow?.orderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if settings != nil { openStudio() }
        return false
    }
    @objc func openStudio() {
        guard settings != nil else { return }

        NSApp.activate()
        if settings.isMiniaturized { settings.deminiaturize(nil) }
        settings.makeKeyAndOrderFront(nil)
    }
    @objc func closeStudio() {
        store.save()
        settings?.orderOut(nil)
    }
    private func queueLayout() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.async { [weak self] in
            self?.scheduled = false
            self?.syncTiles()
        }
    }
    private func syncTiles() {
        guard let screen = NSScreen.screens.first else { return }
        let frame = screen.visibleFrame
        let margin = CGFloat(store.board.rightMargin ?? 11)/100
        let size = CGSize(width:frame.width*(1-margin),height:frame.height)
        if store.workspaceSize != size { store.workspaceSize = size }
        let ids = Set(store.board.tiles.map(\.id))
        for id in Array(windows.keys) where !ids.contains(id) {
            windows.removeValue(forKey:id)?.orderOut(nil)
        }
        guard !store.hidden else { return }
        let order = store.board.tiles.map(\.id)
        let restack = order != zOrder
        zOrder = order
        for tile in store.board.tiles {
            let r = tile.rect(size)
            let left = (frame.minX+r.minX).rounded()
            let bottom = (frame.maxY-r.maxY).rounded()
            let rect = CGRect(x:left,y:bottom,width:(frame.minX+r.maxX).rounded()-left,
                              height:(frame.maxY-r.minY).rounded()-bottom)
            let panel: BoardWindow
            if let current = windows[tile.id] { panel = current }
            else {
                panel = BoardWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
                if tile.type != .note && tile.type != .assistant {
                    panel.editTile = { [weak self] in self?.store.inspect(tile.id) }
                }
                panel.backgroundColor = .clear
                panel.appearance = NSAppearance(named:.darkAqua)
                panel.isOpaque = false
                panel.hasShadow = false
                panel.isMovable = false
                panel.hidesOnDeactivate = false
                panel.isRestorable = false
                panel.isExcludedFromWindowsMenu = true
                panel.collectionBehavior = [.stationary,.ignoresCycle,.fullScreenNone]
                panel.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
                let host = DesktopHost(rootView:TileSurface(id:tile.id).environmentObject(store))
                host.sizingOptions = []
                panel.contentView = host
                windows[tile.id] = panel
            }
            if panel.collectionBehavior.contains(.canJoinAllSpaces) != (store.board.allSpaces != false) {
                if store.board.allSpaces != false { panel.collectionBehavior.insert(.canJoinAllSpaces) }
                else { panel.collectionBehavior.remove(.canJoinAllSpaces) }
            }
            if panel.frame != rect { panel.setFrame(rect,display:true) }
            if restack || !panel.isVisible { panel.orderFront(nil) }
        }
    }
    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if store != nil { queueLayout(); syncMovie() }
    }
    @objc func displayTiles() { store.hidden = false; syncTiles() }
    @objc func hideTiles() {
        store.hidden = true
        for w in windows.values { w.orderOut(nil) }
    }
    private func applyDesktop() {
        guard let screen = NSScreen.screens.first else { return }
        do {
            try Wallpaper.apply(store.board,to:screen)
            store.board.movieActive = false
            syncMovie()
            displayTiles()
            closeStudio()
        } catch { store.warning = "Wallpaper could not be set. " + error.localizedDescription }
    }
    private func restore() {
        guard let screen = NSScreen.screens.first,
              let url = UserDefaults.standard.url(forKey:"previousDesktopURL") else {
            store.warning = "Previous wallpaper unavailable. Choose it in System Settings → Wallpaper."
            return
        }
        do {
            try NSWorkspace.shared.setDesktopImageURL(url,for:screen,options:[:])
            store.board.movieActive = false
            syncMovie()
            hideTiles()
        } catch { store.warning = error.localizedDescription }
    }
    @objc private func applyUpdate() {
        let tool = Storage.root.appendingPathComponent("Updater/Apply.command")
        guard FileManager.default.isExecutableFile(atPath:tool.path) else {
            store.warning = "Update helper missing. Run UpdateFragments.command to restore it."
            openStudio()
            return
        }
        store.save()
        if !NSWorkspace.shared.open(tool) {
            store.warning = "Open Updater/Apply.command from Show Local Files."
            openStudio()
        }
    }
    @objc func dismissFocusAlarm() { store.dismissFocusAlarm(); focusAlarmItem?.isHidden = true }
    @objc func files() { NSWorkspace.shared.open(Storage.root) }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        clock?.invalidate()
        store?.dismissFocusAlarm()
        videoView?.stop()
        store?.save()
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner,.list])
    }
}
