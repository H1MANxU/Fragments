import SwiftUI
import AVFoundation
import ImageIO
import UniformTypeIdentifiers

enum TileBackgroundKind: String, Codable, CaseIterable {
    case original = "Original", solid = "Solid colour", gradient = "Gradient"
    case photo = "Photo", gif = "Animated GIF", video = "Looping video"
    var isMedia: Bool { self == .photo || self == .gif || self == .video }
}

struct TileColour: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var color: Color { Color(red:red,green:green,blue:blue) }
    var valid: Bool { [red,green,blue].allSatisfy { $0.isFinite && (0...1).contains($0) } }
    init(_ r: Double,_ g: Double,_ b: Double) { red = r; green = g; blue = b }
    init?(color: Color) {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        self.init(Double(rgb.redComponent),Double(rgb.greenComponent),Double(rgb.blueComponent))
        guard valid else { return nil }
    }
}

struct TileBackground: Codable, Equatable {
    var kind: TileBackgroundKind = .original
    var primary = TileColour(0.11,0.12,0.14)
    var secondary = TileColour(0.32,0.23,0.44)
    var text: TileColour?
    var file: String?
    var fill = true
    var opacity = 1.0
    var darkness = 0.0
    var blur = 0.0
    var direction = 45.0

    var custom: Bool { kind != .original }
    var textColor: Color? { text?.color ?? (custom ? Color.white : nil) }
    var valid: Bool {
        guard primary.valid, secondary.valid, text?.valid ?? true,
              (0...1).contains(opacity), (0...1).contains(darkness),
              (0...30).contains(blur), (0...360).contains(direction) else { return false }
        if let file {
            guard UUID(uuidString:URL(fileURLWithPath:file).deletingPathExtension().lastPathComponent) != nil,
                  !file.contains("/"), !file.contains("\\") else { return false }
            if kind == .gif && !file.lowercased().hasSuffix(".gif") { return false }
            if kind == .photo && !file.lowercased().hasSuffix(".jpg") { return false }
        }
        return !kind.isMedia || file != nil
    }
    var start: UnitPoint {
        let angle = direction * .pi / 180
        return UnitPoint(x:0.5-0.5*cos(angle),y:0.5-0.5*sin(angle))
    }
    var end: UnitPoint { UnitPoint(x:1-start.x,y:1-start.y) }
}

private struct TileBackgroundKey: EnvironmentKey {
    static let defaultValue = TileBackground()
}
extension EnvironmentValues {
    var tileBackground: TileBackground {
        get { self[TileBackgroundKey.self] }
        set { self[TileBackgroundKey.self] = newValue }
    }
}

enum BackgroundFiles {
    static var root: URL { Storage.root.appendingPathComponent("Backgrounds",isDirectory:true) }
    static func importFile(_ url: URL,kind: TileBackgroundKind,into folder: URL = root) throws -> String {
        guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let stem = UUID().uuidString
        let name: String
        switch kind {
        case .photo:
            let options: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceThumbnailMaxPixelSize:2600,kCGImageSourceCreateThumbnailWithTransform:true]
            guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary),
                  let data = NSBitmapImageRep(cgImage:image).representation(using:.jpeg,properties:[.compressionFactor:0.9])
            else { throw CocoaError(.fileReadCorruptFile) }
            name = stem + ".jpg"
            try data.write(to:folder.appendingPathComponent(name),options:.atomic)
        case .gif:
            guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
                  CGImageSourceGetCount(source) > 0,
                  let type = CGImageSourceGetType(source), type as String == UTType.gif.identifier
            else { throw CocoaError(.fileReadCorruptFile) }
            name = stem + ".gif"
            try FileManager.default.copyItem(at:url,to:folder.appendingPathComponent(name))
        case .video:
            let asset = AVURLAsset(url:url)
            guard asset.isPlayable, !asset.tracks(withMediaType:.video).isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            let ext = url.pathExtension.lowercased()
            guard !ext.isEmpty, ext.count <= 10, ext.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) })
            else { throw CocoaError(.fileReadCorruptFile) }
            name = stem + "." + ext
            try FileManager.default.copyItem(at:url,to:folder.appendingPathComponent(name))
        default: throw CocoaError(.fileReadUnknown)
        }
        return name
    }
}

extension Store {
    func editTileBackground(_ id: UUID,checkpoint record: Bool = false,_ change: (inout TileBackground) -> Void) {
        guard let i = board.tiles.firstIndex(where:{ $0.id == id }) else { return }
        var style = board.tiles[i].background ?? TileBackground()
        change(&style)
        guard style.valid, style != (board.tiles[i].background ?? TileBackground()) else { return }
        if record { checkpoint() }
        board.tiles[i].background = style
    }
    func resetTileBackground(_ id: UUID) {
        guard let i = board.tiles.firstIndex(where:{ $0.id == id }), board.tiles[i].background != nil else { return }
        checkpoint()
        board.tiles[i].background = nil
    }
    func chooseTileBackground(_ id: UUID,kind: TileBackgroundKind) {
        guard kind.isMedia, let tile = board.tiles.first(where:{ $0.id == id }) else { return }
        let panel = NSOpenPanel()
        panel.message = kind == .video ? "Select a video. It will loop silently." : "Select a background image."
        panel.allowedContentTypes = kind == .video ? [.movie] : kind == .gif ? [.gif] : [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingPhotos += 1
        DispatchQueue.global(qos:.userInitiated).async {
            do {
                let name = try autoreleasepool { try BackgroundFiles.importFile(url,kind:kind) }
                DispatchQueue.main.async {
                    defer { self.pendingPhotos -= 1; self.save() }
                    guard let current = self.board.tiles.first(where:{ $0.id == id }),
                          current.background?.file == tile.background?.file,
                          current.background?.kind == tile.background?.kind else {
                        self.warning = "The tile changed during import. Its background was left unchanged."
                        return
                    }
                    self.editTileBackground(id,checkpoint:true) {
                        $0.kind = kind
                        $0.file = name
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.pendingPhotos -= 1
                    self.warning = "Background import failed. " + error.localizedDescription
                }
            }
        }
    }
}

struct TileBackgroundInspector: View {
    @EnvironmentObject var store: Store
    let id: UUID
    var style: TileBackground { store.board.tiles.first(where:{ $0.id == id })?.background ?? TileBackground() }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Divider()
            Text("Widget background").font(.headline)
            Picker("Source",selection:Binding(get:{ style.kind },set:{ next in
                if next.isMedia { store.chooseTileBackground(id,kind:next) }
                else { store.editTileBackground(id,checkpoint:true) { $0.kind = next; $0.file = nil } }
            })) {
                ForEach(TileBackgroundKind.allCases,id:\.self) { kind in Text(kind.rawValue).tag(kind) }
            }
            if style.kind == .solid || style.kind == .gradient {
                ColorPicker(style.kind == .gradient ? "Start colour" : "Colour",selection:color(\.primary),supportsOpacity:false)
                if style.kind == .gradient {
                    ColorPicker("End colour",selection:color(\.secondary),supportsOpacity:false)
                    slider("Direction",\.direction,range:0...360,step:1,suffix:"°")
                }
            }
            if style.kind.isMedia {
                Button("Change background media…") { store.chooseTileBackground(id,kind:style.kind) }
                Picker("Crop",selection:Binding(get:{ style.fill },set:{ value in
                    store.editTileBackground(id,checkpoint:true) { $0.fill = value }
                })) { Text("Fill").tag(true); Text("Fit").tag(false) }.pickerStyle(.segmented)
                if style.kind == .video { Text("Looping, muted").font(.caption2).foregroundStyle(.secondary) }
            }
            if style.custom {
                slider("Background opacity",\.opacity,range:0...1,step:0.01,percent:true)
                slider("Darkness",\.darkness,range:0...1,step:0.01,percent:true)
                slider("Blur",\.blur,range:0...30,step:1,suffix:" pt")
            }
            ColorPicker("Text colour",selection:Binding(get:{ style.text?.color ?? defaultText },set:{ color in
                guard let value = TileColour(color:color) else { return }
                store.editTileBackground(id) { $0.text = value }
            }),supportsOpacity:false)
            if style.text != nil {
                Button("Automatic text colour") { store.editTileBackground(id,checkpoint:true) { $0.text = nil } }
            }
            Button("Reset background and text") { store.resetTileBackground(id) }
                .disabled(store.board.tiles.first(where:{ $0.id == id })?.background == nil)
            if style.custom && [.photo,.gallery,.video].contains(store.board.tiles.first(where:{ $0.id == id })?.type ?? .clock) {
                Text("Original media is kept. Select Original to show it again.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
    private var defaultText: Color {
        if let text = style.textColor { return text }
        return store.board.tiles.first(where:{ $0.id == id })?.type == .clock ? .coal : .paper
    }
    private func color(_ path: WritableKeyPath<TileBackground,TileColour>) -> Binding<Color> {
        Binding(get:{ style[keyPath:path].color },set:{ value in
            if let rgb = TileColour(color:value) { store.editTileBackground(id) { $0[keyPath:path] = rgb } }
        })
    }
    private func slider(_ label: String,_ path: WritableKeyPath<TileBackground,Double>,
                        range: ClosedRange<Double>,step: Double,suffix: String = "",percent: Bool = false) -> some View {
        let value = style[keyPath:path]
        return VStack(alignment:.leading,spacing:3) {
            Text(label + "  " + String(Int((value*(percent ? 100 : 1)).rounded())) + (percent ? "%" : suffix))
                .font(.caption)
            Slider(value:Binding(get:{ style[keyPath:path] },set:{ next in
                store.editTileBackground(id) { $0[keyPath:path] = next }
            }),in:range,step:step,onEditingChanged:{ if $0 { store.checkpoint() } })
        }
    }
}

private final class BackgroundPicture: ObservableObject {
    @Published var image: NSImage?
}

struct WidgetBackgroundLayer: View {
    let style: TileBackground
    let preview: Bool
    @EnvironmentObject var store: Store
    @StateObject private var picture = BackgroundPicture()
    var playing: Bool { !preview && !store.hidden && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color.coal
                ZStack {
                    switch style.kind {
                    case .original: Color.clear
                    case .solid: style.primary.color
                    case .gradient: LinearGradient(colors:[style.primary.color,style.secondary.color],startPoint:style.start,endPoint:style.end)
                    case .video:
                        if let file = style.file {
                            let url = BackgroundFiles.root.appendingPathComponent(file)
                            if FileManager.default.fileExists(atPath:url.path) {
                                Movie(path:url.path,fill:style.fill,play:playing)
                            }
                        }
                    case .photo,.gif:
                        if let image = picture.image {
                            if style.kind == .gif {
                                let w = max(1,image.size.width), h = max(1,image.size.height)
                                let scale = style.fill ? max(g.size.width/w,g.size.height/h) : min(g.size.width/w,g.size.height/h)
                                AnimatedImage(image:image,playing:playing).frame(width:w*scale,height:h*scale)
                            } else {
                                Image(nsImage:image).resizable().aspectRatio(contentMode:style.fill ? .fill : .fit)
                            }
                        }
                    }
                }.frame(width:g.size.width,height:g.size.height).clipped()
                    .blur(radius:style.blur)
                Color.black.opacity(style.darkness)
            }.frame(width:g.size.width,height:g.size.height).clipped().opacity(style.opacity)
        }
        .allowsHitTesting(false)
        .task(id:style.file) {
            picture.image = nil
            guard (style.kind == .photo || style.kind == .gif), let file = style.file else { return }
            let url = BackgroundFiles.root.appendingPathComponent(file)
            let data = await Task.detached(priority:.utility) { try? Data(contentsOf:url) }.value
            guard !Task.isCancelled else { return }
            picture.image = data.flatMap { NSImage(data:$0) }
        }
    }
}
