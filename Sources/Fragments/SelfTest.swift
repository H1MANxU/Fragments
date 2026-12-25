import Foundation
import SwiftUI
import AppKit

// Run the actual executable with --self-test. No external test runtime, preferences,
// calendar access, notifications or changes to the user's desktop are needed.
@MainActor
enum SelfTest {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    private static func check(_ condition: Bool, _ message: String) throws {
        if !condition { throw Failure(message) }
    }

    static func run() throws {
        try geometry()
        print("PASS  Layouts, margins, movement, resize handles and arrangement")
        try timing()
        print("PASS  Reminder parsing and focus timer")
        try persistence()
        print("PASS  JSON, migration, scene switching and temporary SQLite database")
        try layoutHistory()
        print("PASS  Saved layouts, photos, reminders and SQLite recovery")
        try browserMetadata()
        print("PASS  Browser metadata, progress and artwork validation")
        try backgroundPersistence()
        print("PASS  Widget backgrounds, migration, file import and layout persistence")
        try rendering()
        print("PASS  Bundled artwork and all \(Kind.allCases.count) offscreen tiles")
    }

    private static func browserMetadata() throws {
        let fixture = #"{"title":"Test track","artist":"Fixture","position":15,"duration":60,"paused":false,"artwork":"https://i.ytimg.com/fixture.jpg"}"#
        let state = try JSONDecoder().decode(BrowserPlayback.self,from:Data(fixture.utf8))
        try check(state.valid && state.artworkURL != nil,"Browser metadata")
        try check(state.fraction(at:15) == 0.25 && state.fraction(at:90) == 1 && state.fraction(at:-1) == 0,"Playback progress")
        let bad = fixture.replacingOccurrences(of:"i.ytimg.com",with:"ytimg.com.example.org")
        let other = try JSONDecoder().decode(BrowserPlayback.self,from:Data(bad.utf8))
        try check(other.artworkURL == nil,"Reject unrelated cover host")
        let empty = fixture.replacingOccurrences(of:#""https://i.ytimg.com/fixture.jpg""#,with:"null")
        let fallback = try JSONDecoder().decode(BrowserPlayback.self,from:Data(empty.utf8))
        try check(fallback.artworkURL == nil && fallback.valid,"Missing artwork fallback")
    }

    private static func geometry() throws {
        let screen = CGSize(width:1200,height:800)
        let sizes: [(Int,Int)] = [(1024,640),(1152,660),(1280,680),(1280,725),(1280,800),
            (1366,680),(1440,806),(1470,820),(1512,867),(1680,960),(1728,1000),
            (1920,990),(2560,1360),(1000,640),(1200,800),(1570,960)]
        for scene in Scene.allCases {
            let tiles = scene.defaults
            for (w,h) in sizes {
                for margin in 0...45 {
                    let size = CGSize(width:CGFloat(w)*(1-CGFloat(margin)/100),height:CGFloat(h))
                    let bounds = CGRect(origin:.zero,size:size).insetBy(dx:-0.01,dy:-0.01)
                    let boxes = tiles.map { $0.rect(size) }
                    for (i,box) in boxes.enumerated() {
                        try check(bounds.contains(box),"\(scene) tile \(i) out of bounds")
                        let overlap = boxes.prefix(i).contains { $0.integral.intersects(box.integral) }
                        try check(!overlap,"\(scene) overlap at \(w) x \(h), \(margin)% margin")
                    }
                }
            }
        }
        for x in -1...1 {
            for y in -1...1 {
                var tile = Tile(type:.photo,box:[25,25,50,50])
                let old = tile.rect(screen)
                for delta in [-3000,3000] {
                    let offset = CGSize(width:delta,height:delta)
                    let handle = CGSize(width:x,height:y)
                    try check(tile.drag(from:old,by:offset,handle:handle,in:screen),"Drag rejected")
                    let r = tile.rect(screen)
                    let bounds = CGRect(origin:.zero,size:screen).insetBy(dx:-0.01,dy:-0.01)
                    try check(bounds.contains(r) && r.width >= 80 && r.height >= 80,"Resize limits")
                    if x < 0 { try check(abs(r.maxX-old.maxX) < 0.01,"Right edge moved") }
                    if y > 0 { try check(abs(r.minY-old.minY) < 0.01,"Top edge moved") }
                    if x == 0 && y == 0 { try check(r.size == old.size,"Move changed size") }
                }
            }
        }
        guard let tiles = Layout.arranged(Tile.initial,size:screen) else { throw Failure("Arrange failed") }
        for (i,tile) in tiles.enumerated() {
            let overlap = tiles.prefix(i).contains { $0.rect(screen).intersects(tile.rect(screen)) }
            try check(!overlap,"Arrange produced an overlap")
        }
    }

    private static func timing() throws {
        var cal = Calendar(identifier:.gregorian)
        guard let zone = TimeZone(secondsFromGMT:0) else { throw Failure("UTC unavailable") }
        cal.timeZone = zone
        guard let now = cal.date(from:DateComponents(year:2026,month:12,day:31,hour:18))
        else { throw Failure("Calendar fixture") }
        let cases: [(String,TimeInterval)] = [("Remind me to stretch in 20m",1200),
            ("Gym at 6pm",86400),("Gym tomorrow at 12am",21600),
            ("Call home at 18:30",1800),("Lunch tomorrow at 12 pm",64800)]
        for (input,delay) in cases {
            let reminder = Reminder.parse(input,now:now,calendar:cal)
            try check(reminder?.due.timeIntervalSince(now) == delay,"Reminder time for " + input)
        }
        for input in ["Read today at 5pm","Go at 24:00","Gym at 2:65","Go in 0m","Go at 13pm","help"] {
            try check(Reminder.parse(input,now:now,calendar:cal) == nil,"Invalid reminder accepted")
        }
        var focus = FocusSession()
        focus.toggle(now:now)
        focus.toggle(now:now.addingTimeInterval(125))
        try check(focus.remaining(now.addingTimeInterval(900)) == 1375,"Focus pause")
        focus.toggle(now:now.addingTimeInterval(900))
        try check(focus.remaining(now.addingTimeInterval(3000)) == 0,"Focus expiry")
        try check(!focus.finishIfDue(now:now.addingTimeInterval(1000)),"Focus must not finish early")
        try check(focus.finishIfDue(now:now.addingTimeInterval(3000)),"Focus consumed on expiry")
        try check(focus.end == nil && focus.paused == 0,"Focus completion state")
        try check(!focus.finishIfDue(now:now.addingTimeInterval(4000)),"No repeated completion")
        focus.toggle(now:now.addingTimeInterval(4000))
        try check(focus.remaining(now.addingTimeInterval(4000)) == 1500,"Restart after completion")
        focus.toggle(now:now.addingTimeInterval(4100))
        try check(!focus.finishIfDue(now:now.addingTimeInterval(9000)),"Paused timer must not ring")
        let store = Store(Board(),persistent:false)
        store.setFocus(FocusSession(duration:60,paused:60,end:now.addingTimeInterval(60)))
        try check(store.completeFocusIfDue(now:now.addingTimeInterval(60)),"Store detects completion")
        try check(!store.completeFocusIfDue(now:now.addingTimeInterval(61)),"Store completes exactly once")
        try check(!store.focusAlarmActive,"Test mode must not play alarm")
        try check(FocusSession.customDuration(minutes:"17",seconds:"30") == 1050,"Custom duration")
        try check(FocusSession.customDuration(minutes:"",seconds:"15") == 15,"Seconds-only duration")
        try check(FocusSession.customDuration(minutes:"1440",seconds:"0") == 86400,"Maximum duration")
        for (minutes,seconds) in [("0","0"),("1","60"),("-1","5"),("1440","1"),("bad","10"),("99999999999","0")] {
            try check(FocusSession.customDuration(minutes:minutes,seconds:seconds) == nil,"Reject invalid duration")
        }
        guard let index = store.board.tiles.firstIndex(where:{$0.type == .focus}) else { throw Failure("Missing Focus tile") }
        var gif = TileBackground()
        gif.kind = .gif
        gif.file = UUID().uuidString + ".gif"
        gif.opacity = 0.8
        gif.darkness = 0.52
        gif.blur = 3
        gif.text = TileColour(0.9,0.8,0.7)
        store.board.tiles[index].background = gif
        let originalTiles = store.board.tiles
        try check(store.setFocusDuration(1050),"Set custom duration")
        try check(store.focus.duration == 1050 && store.focus.remaining(now) == 1050,"Duration reset")
        try check(store.board.tiles == originalTiles,"Duration changed tile or background")
        try check(!store.setFocusDuration(86401),"Reject excessive store duration")
        var active = store.focus
        active.toggle(now:now)
        store.setFocus(active)
        active.toggle(now:now.addingTimeInterval(5))
        store.setFocus(active)
        active.toggle(now:now.addingTimeInterval(10))
        store.setFocus(active)
        try check(store.completeFocusIfDue(now:now.addingTimeInterval(2000)),"Custom duration completes")
        try check(store.board.tiles == originalTiles,"Start, pause, resume or completion changed GIF")
        store.setFocusDuration(1050)
        try check(store.board.tiles == originalTiles,"Reset changed GIF")
        let savedFocus = try JSONDecoder().decode(Board.self,from:JSONEncoder().encode(store.board))
        try check(savedFocus.focus?.duration == 1050 && savedFocus.tiles == originalTiles,"Duration and GIF persistence")
    }

    private static func persistence() throws {
        let data = try JSONEncoder().encode(Board())
        var board = try JSONDecoder().decode(Board.self,from:data)
        let first = board.tiles
        try check(first.count == 9 && Set(first.map(\.id)).count == 9,"Default tile IDs")
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:tmp) }
        let initial = try Database.read(at:tmp)
        try check(initial == nil,"Temporary database should start empty")
        board.switchTo(.code)
        guard let index = board.tiles.firstIndex(where:{ $0.type == .note }) else { throw Failure("Missing note") }
        board.tiles[index].note = "Retain after relaunch"
        let code = board.tiles
        board.switchTo(.study)
        try check(board.tiles == first,"Lost Study layout")
        try Database.write(board,at:tmp)
        guard var loaded = try Database.read(at:tmp) else { throw Failure("SQLite round trip") }
        loaded.switchTo(.code)
        try check(loaded.tiles == code,"Lost Code layout")
        var invalid = loaded
        invalid.tiles.append(loaded.tiles[0])
        var rejected = false
        do { try Database.write(invalid,at:tmp) } catch { rejected = true }
        let saved = try Database.read(at:tmp)
        try check(rejected && saved?.tiles == first,"Invalid write changed saved data")
        let old = #"{"tiles":[{"id":"61DFE38A-AABF-4C4C-A12A-D34EB5A31C7A","type":"Photo","box":[0,0,25,25],"radius":10,"photos":["file.jpg"],"index":0,"art":0,"seconds":0}],"reminders":[],"locked":true,"twelveHour":false}"#
        let prior = try JSONDecoder().decode(Board.self,from:Data(old.utf8))
        let migrated = Storage.updated(prior)
        try check(migrated.importedTiles == prior.tiles && migrated.valid && migrated.tiles == prior.tiles,"Legacy migration")
    }

    private static func layoutHistory() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:file) }
        var board = Board()
        board.tiles[0].photos = ["alps.jpg","evening.gif"]
        board.tiles[0].index = 1
        board.tiles[0].seconds = 60
        board.tiles[0].box = [6,8,45,32]
        board.tiles[3].photos = ["city.jpg"]
        board.reminders = [Reminder(text:"Lab",due:Date().addingTimeInterval(3600))]
        let starting = board.tiles
        let s = Store(board,persistent:false)
        try check(s.saveNamed("My desktop"),"Save a named desktop")
        s.resetLayout()
        try check(s.board.tiles[0].photos == starting[0].photos && s.board.tiles[0].index == 1,"Preset lost gallery")
        try check(s.board.tiles[3].photos == starting[3].photos,"Preset lost image")
        s.replaceLayout(with:Scene.chill.defaults,reason:"Before imported board")
        s.activate(.code)
        try check(s.history.isEmpty && s.board.activeBookmarks.isEmpty,"History leaked across scenes")
        try Database.write(s.board,at:file)
        guard let saved = try Database.read(at:file) else { throw Failure("Missing saved session") }
        let restarted = Store(saved,persistent:false)
        try check(restarted.scene == .code,"Wrong launch scene")
        restarted.activate(.study)
        try check(restarted.history.count == 2,"Restart lost previous layouts")
        restarted.undo()
        try check(restarted.board.tiles[0].photos == starting[0].photos,"Previous board recovery")
        restarted.undo()
        try check(restarted.board.tiles == starting,"Lost positions, files or timing")
        guard let bookmark = restarted.board.activeBookmarks.first else { throw Failure("No named layout") }
        restarted.board.tiles = []
        restarted.board.reminders = []
        restarted.restoreSnapshot(bookmark)
        try check(restarted.board.tiles == starting && restarted.board.reminders.isEmpty,"Restoring tiles changed reminders")
        for _ in 0..<26 { restarted.checkpoint() }
        try check(restarted.history.count == 20,"History should be bounded")
        restarted.pendingPhotos = 1
        restarted.resetLayout()
        try check(restarted.board.tiles == starting,"Changed layout during import")
        restarted.pendingPhotos = 0
        restarted.schedule(Reminder(text:"Gym",due:Date().addingTimeInterval(1200)))
        if let task = restarted.board.reminders.first { restarted.complete(task) }
        try check(restarted.board.reminders.isEmpty,"Complete a reminder")
        var legacy = board
        legacy.bookmarks = nil
        legacy.preserveUpgrade()
        legacy.preserveUpgrade()
        try check(legacy.activeBookmarks.count == 1 && legacy.activeBookmarks[0].tiles == starting,"Upgrade snapshot")
    }


    private static func backgroundPersistence() throws {
        var board = Board()
        var style = TileBackground()
        style.kind = .gradient
        style.primary = TileColour(0.1,0.4,0.7)
        style.text = TileColour(0.9,0.8,0.7)
        style.opacity = 0.7
        style.blur = 8
        style.darkness = 0.2
        style.fill = false
        style.direction = 180
        board.tiles[0].background = style
        let start = board.tiles
        board.record("Background",selected:start[0].id)
        board.bookmarks = [LayoutSnapshot(board,title:"Custom",selected:start[0].id)]
        board.switchTo(.code)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:tmp,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:tmp) }
        let file = tmp.appendingPathComponent("board.sqlite")
        try Database.write(board,at:file)
        guard var restored = try Database.read(at:file) else { throw Failure("Missing background board") }
        restored.switchTo(.study)
        try check(restored.tiles == start && restored.activeHistory.first?.tiles == start && restored.activeBookmarks.first?.tiles == start,
                  "Background lost after scene switch or snapshot")
        try check(restored.presetPositions().first?.background == style,"Preset lost background")
        var invalid = style
        invalid.opacity = 1.1
        restored.tiles[0].background = invalid
        try check(!restored.valid,"Invalid opacity accepted")
        invalid = style
        invalid.kind = .photo
        invalid.file = "../bad.jpg"
        restored.tiles[0].background = invalid
        try check(!restored.valid,"Invalid background file accepted")
        let gif = tmp.appendingPathComponent("tiny.gif")
        let bytes = Data(base64Encoded:"R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7")!
        try bytes.write(to:gif)
        let imported = tmp.appendingPathComponent("media",isDirectory:true)
        let photoName = try BackgroundFiles.importFile(gif,kind:.photo,into:imported)
        let gifName = try BackgroundFiles.importFile(gif,kind:.gif,into:imported)
        try check(NSImage(contentsOf:imported.appendingPathComponent(photoName)) != nil,"Photo import")
        let copied = try Data(contentsOf:imported.appendingPathComponent(gifName))
        try check(copied == bytes,"GIF changed during import")
        let legacy = try JSONEncoder().encode(Board())
        let old = try JSONDecoder().decode(Board.self,from:legacy)
        try check(old.tiles.allSatisfy { $0.background == nil },"Legacy backgrounds must default to original")
    }

    private static func rendering() throws {
        try check(Resources.scenes.count == 2,"Missing scene images")
        for kind in Kind.allCases {
          for custom in [false,true] {
            print("Checking \(kind.rawValue) background \(custom ? "custom" : "original")")
            try autoreleasepool {
                var b = Board()
                var tile = Tile(type:kind,box:[0,0,100,100])
                if custom {
                    var style = TileBackground()
                    style.kind = .gradient
                    style.text = TileColour(0.8,0.9,0.95)
                    style.opacity = 0.8
                    tile.background = style
                }
                b.tiles = [tile]
                let state = Store(b,persistent:false)
                let view = NSHostingView(rootView:TileSurface(id:tile.id,preview:true).environmentObject(state))
                view.sizingOptions = []
                view.frame = NSRect(x:0,y:0,width:320,height:230)
                let window = BoardWindow(contentRect:view.frame,styleMask:.borderless,backing:.buffered,defer:false)
                window.isReleasedWhenClosed = false
                window.contentView = view
                defer { window.contentView = nil; window.close() }
                view.layoutSubtreeIfNeeded()
                guard let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)
                else { throw Failure("No backing bitmap for " + kind.rawValue) }
                view.cacheDisplay(in:view.bounds,to:bitmap)
                try check(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0,"Empty bitmap for " + kind.rawValue)
            }
        }
          }
    }
}
