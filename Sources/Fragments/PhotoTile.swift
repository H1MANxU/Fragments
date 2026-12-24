import SwiftUI

struct PhotoTile: View {
    @EnvironmentObject var store: Store
    @Binding var tile: Tile
    var preview = false
    @StateObject private var ui = PhotoTileModel()
    private var gallery: Bool { tile.type == .gallery }
    private var filename: String? { tile.photos.indices.contains(tile.index) ? tile.photos[tile.index] : nil }

    // Keep even the four image corners inside the tile's rounded mask.
    private func safeInset(_ image: NSImage, in size: CGSize) -> CGFloat {
        guard image.size.width > 0, image.size.height > 0 else { return 0 }
        let radius = min(tile.radius, min(size.width,size.height)/2)
        let scale = min(size.width/image.size.width,size.height/image.size.height)
        let gap = max(size.width-image.size.width*scale,size.height-image.size.height*scale)/2
        return gap >= radius ? 0 : ceil(radius * 0.30)
    }
    var body: some View {
        GeometryReader { g in
            ZStack(alignment:.bottom) {
                if tile.background?.custom == true {
                    Color.clear
                } else if let image = ui.picture {
                    if filename?.lowercased().hasSuffix(".gif") == true {
                        AnimatedImage(image:image,playing:!preview && !store.hidden).frame(width:g.size.width,height:g.size.height)
                    } else {
                        Image(nsImage:image).resizable().aspectRatio(contentMode:tile.fill == true ? .fill : .fit)
                            .padding(tile.fill == true ? 0 : safeInset(image,in:g.size))
                            .frame(width:g.size.width,height:g.size.height).clipped()
                    }
                } else if Resources.scenes.indices.contains((tile.art+tile.index)%4) {
                    Image(nsImage:Resources.scenes[(tile.art+tile.index)%4]).resizable().scaledToFill()
                        .frame(width:g.size.width,height:g.size.height).clipped()
                } else if (tile.art+tile.index)%4 == 3 {
                    Sunset()
                } else {
                    Artwork(style:2)
                }
                if !preview {
                    Color.clear.frame(width:g.size.width,height:g.size.height).contentShape(Rectangle())
                        .onTapGesture(count:2) { store.inspect(tile.id) }
                }
                if ui.hovering {
                    HStack(spacing:5) {
                        if g.size.width > 235 {
                            Button(gallery ? "Set gallery…" : "Replace photo…") { store.choose(tile) }
                        }
                        if gallery && g.size.width > 185 {
                            Button { step(-1) } label: { Image(systemName:"chevron.left") }
                            Button { step(1) } label: { Image(systemName:"chevron.right") }
                        }
                        Menu {
                            Button(gallery ? "Set gallery…" : "Replace photo…") { store.choose(tile) }
                            if gallery {
                                Button("Previous") { step(-1) }
                                Button("Next") { step(1) }
                                Picker("Slideshow",selection:$tile.seconds) {
                                    ForEach([0,10,60,300],id:\.self) { s in Text(s == 0 ? "Off" : "\(s) seconds").tag(s) }
                                }
                            }
                            Button("Use artwork") {
                                store.checkpoint()
                                tile.photos = []
                                tile.index = 0
                                tile.art = (tile.art+1)%4
                            }
                        } label: { Image(systemName:"photo.on.rectangle") }
                        .fixedSize()
                    }.controlSize(.small).padding(7).background(.black.opacity(0.65),in:Capsule()).padding(8)
                }
            }.frame(width:g.size.width,height:g.size.height).contentShape(Rectangle())
                .onHover { ui.hovering = $0 }
                .contextMenu {
                    Button("Personalize…") { store.inspect(tile.id) }
                    Button(gallery ? "Set gallery…" : "Replace photo…") { store.choose(tile) }
                    if let name = filename {
                        Button("Open image") { NSWorkspace.shared.open(Storage.images.appendingPathComponent(name)) }
                    }
                }
                .overlay { if ui.targeted { Color.ember.opacity(0.3) } }
                .dropDestination(for:URL.self) { urls,_ in
                    guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL }) else { return false }
                    store.importFiles(urls,for:tile)
                    return true
                } isTargeted: { ui.targeted = $0 }
        }
        .task(id:filename) {
            guard let name = filename else { ui.picture = nil; return }
            let url = Storage.images.appendingPathComponent(name)
            let data = await Task.detached(priority:.utility) { try? Data(contentsOf:url) }.value
            guard !Task.isCancelled else { return }
            ui.picture = data.flatMap { NSImage(data:$0) }
            if ui.picture == nil { store.warning = "A photo is missing. Replace it from the photo menu." }
        }
        .task(id:tile.seconds) {
            let seconds = tile.seconds
            guard !preview, gallery, seconds > 0 else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(seconds)) } catch { return }
                if !store.hidden { step(1) }
            }
        }
    }
    func step(_ direction: Int) {
        let count = tile.photos.isEmpty ? 4 : tile.photos.count
        tile.index = (tile.index+direction+count)%count
    }
}

struct Artwork: View {
    let style: Int
    var body: some View {
        Canvas { c, size in
            let w = size.width, h = size.height
            let night = style == 2
            let field = CGRect(origin:.zero,size:size)
            if style == 1 {
                c.fill(Path(field),with:.color(.ember))
                c.translateBy(x:w/2,y:h/2)
                for i in 0..<52 {
                    c.rotate(by:.degrees(3.46))
                    let a = CGFloat(i)/52
                    let x = w*(0.10+0.37*a), y = h*(0.08+0.12*a)
                    c.stroke(Path(ellipseIn:CGRect(x:-x,y:-y,width:2*x,height:2*y)),
                             with:.color(.coal),lineWidth:max(1,w/165))
                }
                return
            }
            c.fill(Path(field),with:.color(night ? Color(red:0.11,green:0.24,blue:0.28) :
                Color(red:0.91,green:0.78,blue:0.63)))
            if night {
                for i in 1...95 {
                    let x = CGFloat((i*139)%211)/211*w, y = CGFloat((i*i*31)%229)/229*h
                    c.fill(Path(ellipseIn:CGRect(x:x,y:y,width:1.5,height:1.5)),with:.color(.paper))
                }
            }
            let d = min(w,h)*(night ? 0.49 : 0.37)
            c.fill(Path(ellipseIn:CGRect(x:w*(style == 0 ? 0.66 : 0.50)-d/2,y:h*0.33-d/2,width:d,height:d)),
                   with:.color(night ? .paper : .ember))
            let ridges: [[CGFloat]] = [[0.52,0.36,0.44,0.31,0.48,0.4,0.55],[0.57,0.48,0.61,0.53,0.64,0.5,0.44],
                                      [0.59,0.62,0.68,0.76,0.69,0.63,0.57],[0.92,0.85,0.78,0.73,0.68,0.61,0.58]]
            for (i,points) in ridges.enumerated() {
                var path = Path()
                path.move(to:CGPoint(x:0,y:h))
                for (j,y) in points.enumerated() {
                    path.addLine(to:CGPoint(x:CGFloat(j)*w/6,y:(night ? 0.46+y*0.48 : y)*h))
                }
                path.addLine(to:CGPoint(x:w,y:h))
                path.closeSubpath()
                let colors = [Color(red:0.68,green:0.45,blue:0.36),Color.brown,Color.coal,Color(red:0.06,green:0.12,blue:0.12)]
                c.fill(path,with:.color(night ? Color.black.opacity(0.24) : colors[i]))
            }
        }
    }
}

private final class PhotoTileModel: ObservableObject {
    @Published var hovering = false
    @Published var targeted = false
    @Published var picture: NSImage?
}
