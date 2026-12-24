import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Storage {
    static let root = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        .appendingPathComponent("Fragments")
    static let file = root.appendingPathComponent("native-v1.json")
    static let images = root.appendingPathComponent("Images")

    static func load() throws -> Board {
        try FileManager.default.createDirectory(at:images,withIntermediateDirectories:true)
        if var current = try Database.read() {
            current.preserveUpgrade()
            return current
        }
        if FileManager.default.fileExists(atPath:file.path) {
            let board = try JSONDecoder().decode(Board.self,from:Data(contentsOf:file))
            guard board.tiles.allSatisfy({ $0.box.count == 4 }),
                  Set(board.tiles.map(\.id)).count == board.tiles.count else { throw CocoaError(.fileReadCorruptFile) }
            guard board.valid else { throw CocoaError(.fileReadCorruptFile) }
            return updated(board)
        }
        let old = root.appendingPathComponent("board.json")
        guard FileManager.default.fileExists(atPath:old.path) else { return Board() }
        struct Legacy: Decodable {
            struct Item: Decodable {
                let type: Kind, box: [CGFloat], radius: CGFloat, photos: [String], index: Int, art: Int, seconds: Int
            }
            struct Task: Decodable { let id: String, text: String, at: Double }
            let tiles: [Item], tasks: [Task]
        }
        let prior = try JSONDecoder().decode(Legacy.self,from:Data(contentsOf:old))
        var board = Board()
        board.tiles = try prior.tiles.map { item in
            guard item.box.count == 4 else { throw CocoaError(.fileReadCorruptFile) }
            let files = try item.photos.map { uri -> String in
                guard let comma = uri.firstIndex(of:","),
                      let data = Data(base64Encoded:String(uri[uri.index(after:comma)...])) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                return try savePhoto(data)
            }
            return Tile(type:item.type,box:item.box,radius:item.radius,photos:files,
                        index:item.index,art:item.art,seconds:item.seconds)
        }
        board.reminders = prior.tasks.map { Reminder(id:$0.id,text:$0.text,due:Date(timeIntervalSince1970:$0.at/1000)) }
        return updated(board)
    }
    static func updated(_ legacy: Board) -> Board {
        var copy = legacy
        copy.importedTiles = legacy.tiles
        if copy.tiles.isEmpty { copy.tiles = Tile.initial }
        return copy
    }

    static func savePhoto(_ data: Data) throws -> String {
        let name = UUID().uuidString + ".jpg"
        try data.write(to:images.appendingPathComponent(name),options:.atomic)
        return name
    }

    static func importPhoto(_ url: URL) throws -> String {
        if url.pathExtension.lowercased() == "gif" {
            guard let src = CGImageSourceCreateWithURL(url as CFURL,nil), CGImageSourceGetCount(src) > 0
            else { throw CocoaError(.fileReadCorruptFile) }
            let name = UUID().uuidString + ".gif"
            try FileManager.default.copyItem(at:url,to:images.appendingPathComponent(name))
            return name
        }
        let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceThumbnailMaxPixelSize:2600,kCGImageSourceCreateThumbnailWithTransform:true]
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary),
              let data = NSBitmapImageRep(cgImage:image).representation(using:.jpeg,properties:[.compressionFactor:0.9])
        else { throw CocoaError(.fileReadCorruptFile) }
        return try savePhoto(data)
    }
}
