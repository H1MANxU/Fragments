import Foundation
import DeskCore

enum Kind: String, Codable, CaseIterable {
    case photo = "Photo", gallery = "Gallery", clock = "Clock", calendar = "Calendar", assistant = "Assistant"
    case focus = "Focus", note = "Notes", status = "System", shortcuts = "Shortcuts"
    case music = "Music", video = "Video", weather = "Weather"
    var minimum: CGSize {
        switch self {
        case .calendar: return CGSize(width:192,height:165)
        case .assistant: return CGSize(width:208,height:108)
        case .clock: return CGSize(width:160,height:100)
        case .music: return CGSize(width:182,height:92)
        case .focus,.status,.weather,.shortcuts,.note: return CGSize(width:132,height:102)
        default: return CGSize(width:80,height:80)
        }
    }
}

struct Tile: Identifiable, Codable, Equatable {
    var id = UUID()
    var type: Kind
    var box: [CGFloat]
    var radius: CGFloat = 23
    var photos: [String] = []
    var index = 0
    var art = 0
    var seconds = 0

    var fill: Bool?
    var paths: [String]?
    var note: String?
    var opacity: Double?
    var background: TileBackground?
    static var initial: [Tile] { Scene.study.defaults }
    func rect(_ size: CGSize) -> CGRect {
        guard box.count == 4, size.width > 0, size.height > 0 else { return .zero }
        let pct = FDRect(x:box[0],y:box[1],w:box[2],h:box[3])
        return fd_project(grid(size,snap:false),pct).cg
    }
}

struct Reminder: Identifiable, Codable {
    var id = UUID().uuidString
    let text: String
    let due: Date

    static func parse(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> Reminder? {
        let s = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"^remind me (to )?"#, with: "", options: [.regularExpression,.caseInsensitive])
        func match(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                  let m = regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            return (0..<m.numberOfRanges).map { i in
                Range(m.range(at:i),in:s).map { String(s[$0]) } ?? ""
            }
        }
        if let a = match(#"^(.+?) in ([0-9]{1,5})\s*(seconds?|secs?|s|minutes?|mins?|m|hours?|hrs?|h|days?|d)$"#),
           let n = Int(a[2]), n > 0 {
            let unit: Calendar.Component
            switch a[3].lowercased().first {
            case "s": unit = .second
            case "m": unit = .minute
            case "h": unit = .hour
            default: unit = .day
            }
            guard let date = calendar.date(byAdding: unit,value:n,to:now) else { return nil }
            return Reminder(text:a[1],due:date)
        }
        guard let a = match(#"^(.+?)(?: (today|tomorrow))? at ([0-9]{1,2})(?::([0-9]{2}))?\s*(am|pm)?$"#),
              var h = Int(a[3]), h < 24 else { return nil }
        let minute = Int(a[4]) ?? 0, day = a[2].lowercased()
        guard minute < 60 else { return nil }
        if !a[5].isEmpty {
            guard (1...12).contains(h) else { return nil }
            h = h%12 + (a[5].lowercased() == "pm" ? 12 : 0)
        }
        guard var date = calendar.date(bySettingHour:h,minute:minute,second:0,of:now) else { return nil }
        if day == "today" && date <= now { return nil }
        if day == "tomorrow" || date <= now {
            guard let next = calendar.date(byAdding:.day,value:1,to:date) else { return nil }
            date = next
        }
        return Reminder(text:a[1],due:date)
    }
}

struct Board: Codable {
    var tiles = Tile.initial
    var reminders: [Reminder] = []
    var locked = false
    var twelveHour = false
    var backdrop: String?
    var rightMargin: Double? = 11
    var wallpaperFile: String?
    var scene: Scene?
    var importedTiles: [Tile]?
    var bookmarks: [LayoutSnapshot]? = []
    var recentLayouts: [String:[LayoutSnapshot]]?
    var saved: [String:[Tile]]?
    var snapping: Bool?
    var collision: Bool?
    var companion: Bool?
    var roaming: Bool?
    var remarks: Bool?
    var allSpaces: Bool?
    var tint: String?
    var nickname: String?
    var memory: [String]?
    var focus: FocusSession?
    var rules: [SceneRule]?
    var city: String?
    var agenda: Bool?
    var motionWallpaper: String?
    var movieActive: Bool?

    mutating func switchTo(_ next: Scene) {
        let old = scene ?? .study
        guard old != next else { return }
        var cache = saved ?? [:]
        cache[old.rawValue] = tiles
        tiles = cache.removeValue(forKey:next.rawValue) ?? next.defaults
        saved = cache
        scene = next
    }
    var valid: Bool {
        func safe(_ file: String) -> Bool { !file.isEmpty && file != "." && file != ".." && !file.contains("/") }
        guard (0...45).contains(rightMargin ?? 11), wallpaperFile.map(safe) ?? true else { return false }
        var layouts = [tiles,importedTiles ?? []] + Array((saved ?? [:]).values)
        for snap in allSnapshots {
            guard (0...45).contains(snap.rightMargin ?? 11), snap.wallpaperFile.map(safe) ?? true else { return false }
            
            layouts.append(snap.tiles)
        }
        
        for layout in layouts {
            guard Set(layout.map(\.id)).count == layout.count else { return false }
            for tile in layout {
                guard tile.box.count == 4, tile.box.allSatisfy({ $0.isFinite }),
                      tile.photos.allSatisfy(safe), tile.background?.valid ?? true else { return false }
                
            }
        }
        return true
    }
}
