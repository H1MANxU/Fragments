import Foundation
import DeskCore

enum Scene: String, Codable, CaseIterable {
    case study = "Study", code = "Code", gaming = "Gaming", chill = "Chill"
    var defaults: [Tile] {
        func t(_ k: Kind, _ box: [CGFloat], _ art: Int = 0) -> Tile {
            Tile(type:k,box:box,radius:16,art:art)
        }
        switch self {
        case .study:
            return [t(.gallery,[1,2,64,44]), t(.clock,[66,2,33,24]), t(.music,[66,27.5,33,18.5]),
                    t(.photo,[1,47.5,31,50.5],1), t(.calendar,[33,47.5,27,28]),
                    t(.focus,[61,47.5,38,28]), t(.assistant,[33,77,30,21]),
                    t(.status,[64,77,17,21]), t(.shortcuts,[82,77,17,21])]
        case .code:
            return [t(.clock,[1,2,29,27]), t(.status,[1,30.5,29,24]), t(.shortcuts,[1,56,29,18]),
                    t(.assistant,[1,75.5,29,22.5]), t(.note,[66,2,33,59]), t(.focus,[66,62.5,33,35.5])]
        case .gaming:
            return [t(.status,[1,2,21,24]), t(.music,[1,27.5,21,22]), t(.shortcuts,[1,51,21,20]),
                    t(.gallery,[23,2,76,69]), t(.clock,[69,72.5,30,25.5])]
        case .chill:
            return [t(.photo,[1,2,98,64]), t(.music,[1,67.5,35,30.5]),
                    t(.clock,[36.99,67.5,31,30.5]), t(.weather,[69,67.5,30,30.5])]
        }
    }
}

struct SceneRule: Identifiable, Codable {
    var id = UUID()
    var scene: Scene
    var minute: Int
    var appID: String?
    var label: String?
    func age(at date: Date, calendar: Calendar = .current) -> Int {
        Int(fd_minutes_since(Int32(calendar.component(.hour,from:date)),Int32(calendar.component(.minute,from:date)),Int32(minute)))
    }
}

extension FDRect {
    init(_ r: CGRect) { self.init(x:r.minX,y:r.minY,w:r.width,h:r.height) }
    var cg: CGRect { CGRect(x:x,y:y,width:w,height:h) }
}
extension Tile {
    mutating func setRect(_ r: CGRect, in size: CGSize) {
        box = [r.minX/size.width*100,r.minY/size.height*100,r.width/size.width*100,r.height/size.height*100]
    }
    func grid(_ size: CGSize, snap: Bool) -> FDGrid {
        fd_grid(size.width,size.height,type.minimum.width,type.minimum.height,snap ? 8 : 0)
    }
    @discardableResult
    mutating func drag(from r: CGRect, by delta: CGSize, handle h: CGSize, in size: CGSize,
                       peers: [FDRect] = [], snap: Bool = false, protect: Bool = false) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let b = fd_drag(grid(size,snap:snap),FDRect(r),Int32(h.width),Int32(h.height),delta.width,delta.height,peers,Int32(peers.count))
        guard !protect || fd_free(b,peers,Int32(peers.count),0) == 1 else { return false }
        setRect(b.cg,in:size)
        return true
    }
}

enum Layout {
    static func place(_ tile: inout Tile, in size: CGSize, around others: [Tile]) -> Bool {
        let neighbors = others.map { FDRect($0.rect(size)) }
        var box = FDRect(tile.rect(size))
        guard fd_place(tile.grid(size,snap:false),&box,neighbors,Int32(neighbors.count)) == 1 else { return false }
        tile.setRect(box.cg,in:size)
        return true
    }
    static func arranged(_ tiles: [Tile], size: CGSize) -> [Tile]? {
        guard !tiles.isEmpty else { return [] }
        let count = tiles.count
        let target = sqrt(Double(count)*1.55)
        let best = (1...count).sorted { abs(Double($0)-target) < abs(Double($1)-target) }
        for cols in best {
            let rows = (count+cols-1)/cols
            let w = (size.width-10)/CGFloat(cols), h = (size.height-10)/CGFloat(rows)
            guard tiles.allSatisfy({ tile in
                let g = tile.grid(size,snap:false)
                return g.minW <= w-10 && g.minH <= h-10
            }) else { continue }
            var result = tiles
            for i in result.indices {
                let r = CGRect(x:10+CGFloat(i%cols)*w,y:10+CGFloat(i/cols)*h,width:w-10,height:h-10)
                result[i].setRect(r,in:size)
            }
            return result
        }
        return nil
    }
}

struct FocusSession: Codable {
    var duration = 1500
    var paused = 1500
    var end: Date?
    static func customDuration(minutes: String, seconds: String) -> Int? {
        func parse(_ text: String) -> Int32? {
            let clean = text.trimmingCharacters(in:.whitespacesAndNewlines)
            return clean.isEmpty ? 0 : Int32(clean)
        }
        guard let m = parse(minutes), let s = parse(seconds) else { return nil }
        let total = Int(fd_focus_duration(m,s))
        return total > 0 ? total : nil
    }
    func remaining(_ date: Date = Date()) -> Int {
        Int(fd_remaining(end?.timeIntervalSince1970 ?? 0,date.timeIntervalSince1970,Int32(clamping:paused)))
    }
    // Consume an expired deadline exactly once, including after sleep or relaunch.
    @discardableResult
    mutating func finishIfDue(now: Date = Date()) -> Bool {
        guard let deadline = end, deadline <= now else { return false }
        end = nil
        paused = 0
        return true
    }
    mutating func toggle(now: Date = Date()) {
        let left = remaining(now)
        if end != nil && left > 0 { paused = left; end = nil }
        else { end = now.addingTimeInterval(Double(left > 0 ? left : duration)) }
    }
}
