import SwiftUI
import DeskCore

enum Backdrop: String, CaseIterable {
    case graphite = "Graphite", ink = "Ink", moss = "Moss", dusk = "Dusk", sand = "Sand"
    var color: Color {
        switch self {
        case .graphite: return Color(red:0.19,green:0.20,blue:0.19)
        case .ink: return Color(red:0.05,green:0.06,blue:0.09)
        case .moss: return Color(red:0.12,green:0.24,blue:0.21)
        case .dusk: return Color(red:0.28,green:0.21,blue:0.33)
        case .sand: return Color(red:0.82,green:0.75,blue:0.64)
        }
    }
}
extension Store {
    var accent: Color { Palette(rawValue:board.tint ?? "")?.color ?? .ember }
    var wallColor: Color { (Backdrop(rawValue:board.backdrop ?? "") ?? .ink).color }
}
enum Palette: String, CaseIterable {
    case tangerine = "Tangerine", sky = "Sky", fern = "Fern", lilac = "Lilac"
    var color: Color {
        switch self {
        case .tangerine: return .ember
        case .sky: return .cyan
        case .fern: return .mint
        case .lilac: return .purple
        }
    }
}
extension Kind {
    var title: String { self == .assistant ? "Reminders" : rawValue }
    var icon: String {
        switch self {
        case .photo: return "photo"
        case .gallery: return "photo.stack"
        case .clock: return "clock"
        case .calendar: return "calendar"
        case .assistant: return "checklist"
        case .focus: return "stopwatch"
        case .note: return "square.and.pencil"
        case .status: return "waveform.path.ecg"
        case .weather: return "cloud.sun"
        case .shortcuts: return "folder"
        case .video: return "film"
        case .music: return "music.note"
        }
    }
}

struct Studio: View {
    @EnvironmentObject var store: Store
    @StateObject private var model = StudioSelection()
    var body: some View {
        HStack(spacing:0) {
            sidebar.frame(width:185)
            Divider()
            VStack(alignment:.leading,spacing:14) {
                HStack {
                    ForEach(Scene.allCases,id:\.self) { mode in
                        Button {
                            store.activate(mode)
                        } label: {
                            HStack(spacing:5) {
                                Text(mode.rawValue).fontWeight(mode == store.scene ? .bold : .regular)
                                if mode == store.scene { Circle().fill(store.accent).frame(width:6,height:6) }
                            }
                        }.buttonStyle(.plain).foregroundStyle(mode == store.scene ? Color.white : Color.secondary)
                    }
                    Spacer()
                    Button("Arrange") { store.arrange() }.help("Redistribute all tiles")
                    Button { store.undo() } label: { Image(systemName:"arrow.uturn.backward") }
                        .disabled(store.history.isEmpty).help("Undo tile change")
                }
                Spacer(minLength:0)
                StudioPreview(model:model)
                    .aspectRatio(store.workspaceSize.width/(1-CGFloat(store.board.rightMargin ?? 11)/100)/store.workspaceSize.height,contentMode:.fit)
                    .clipShape(RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).stroke(.white.opacity(0.14)))
                Text(store.blocked ? "That spot is occupied. Drag to a free area." : "Drag a tile or one of its eight handles. Double-click a desktop tile to personalize it.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                if let message = store.warning {
                    HStack { Text(message).font(.caption); Button("Dismiss") { store.warning = nil } }
                }
                HStack {
                    Text(store.pendingPhotos > 0 ? "Importing pictures…" : "Layouts save automatically").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Show desktop") { store.showDesktop() }.buttonStyle(.borderedProminent)
                }
            }.padding(20).frame(maxWidth:.infinity,maxHeight:.infinity)
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Picker("Settings",selection:$store.tab) {
                        Text("Tile").tag(0)
                        Text("Style").tag(1)
                        Text("Rules").tag(2)
                    }.pickerStyle(.segmented).labelsHidden()
                    if store.tab == 0 {
                        if let id = store.selectedID, let tile = store.board.tiles.first(where:{ $0.id == id }) {
                            TileInspector(tile:tile).id(id)
                        } else { Text("Select a tile in the preview or sidebar.") }
                        Divider()
                        Toggle("Snap to edges",isOn:store.flag(\.snapping))
                        Toggle("Prevent overlap",isOn:store.flag(\.collision))
                    } else if store.tab == 1 {
                        appearance
                        Divider()
                        Connections()
                    } else { Rules() }
                }.padding(18)
            }.frame(width:263).background(.white.opacity(0.035))
        }.frame(minWidth:925,minHeight:540)
            .background(Color(red:0.105,green:0.11,blue:0.12))
            .preferredColorScheme(.dark).tint(store.accent)
            .onAppear { if store.selectedID == nil { store.selectedID = store.board.tiles.first?.id } }
    }
    var sidebar: some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Image(systemName:"asterisk").foregroundStyle(store.accent)
                Text("Fragments").font(.title3.bold())
            }
            Menu {
                ForEach(Kind.allCases,id:\.self) { kind in
                    Button {
                        store.add(kind)
                    } label: { Label(kind.title,systemImage:kind.icon) }
                }
            } label: { Label("Add tile",systemImage:"plus") }
                .controlSize(.large).frame(maxWidth:.infinity)
            Text("TILES   /   \(store.board.tiles.count)").font(.caption.bold()).foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing:4) {
                    ForEach(store.board.tiles) { t in
                        Button {
                            store.select(t.id)
                        } label: {
                            HStack {
                                Image(systemName:t.type.icon).frame(width:20)
                                Text(t.type.title)
                                Spacer()
                                Text(String((store.board.tiles.firstIndex(where:{$0.id == t.id}) ?? 0)+1))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }.padding(9).contentShape(Rectangle())
                                .background(store.selectedID == t.id ? store.accent.opacity(0.22) : Color.clear,in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Divider()
            MemoryMenu()
            Button(store.hidden ? "Show tiles" : "Hide tiles") {
                if store.hidden { store.showDesktop() } else { store.conceal() }
            }
        }.padding(14).background(.white.opacity(0.04))
    }
    var appearance: some View {
        VStack(alignment:.leading,spacing:14) {
            Text("Appearance").font(.headline)
            HStack(spacing:12) {
                ForEach(Palette.allCases,id:\.self) { color in
                    Button { store.board.tint = color.rawValue } label: {
                        Circle().fill(color.color).frame(width:24,height:24)
                            .overlay { if (store.board.tint ?? "Tangerine") == color.rawValue { Image(systemName:"checkmark").foregroundStyle(.black) } }
                    }.buttonStyle(.plain).help(color.rawValue)
                }
            }
            Text("Background").foregroundStyle(.secondary)
            HStack(spacing:9) {
                ForEach(Backdrop.allCases,id:\.self) { item in
                    Button {
                        store.board.wallpaperFile = nil
                        store.wallpaperImage = nil
                        store.board.backdrop = item.rawValue
                    } label: {
                        Circle().fill(item.color).frame(width:29,height:29)
                            .overlay(Circle().stroke((store.board.backdrop ?? "Ink") == item.rawValue ? store.accent : Color.gray,lineWidth:2))
                    }.buttonStyle(.plain).help(item.rawValue).accessibilityLabel(item.rawValue)
                }
            }
            Toggle("12-hour clock",isOn:$store.board.twelveHour)
            Button("Choose wallpaper image…") { store.pickBackground() }
            Button("Apply static wallpaper") { store.applyDesktop() }.buttonStyle(.borderedProminent)
            Button("Play wallpaper video…") { store.pickMovie() }
            if store.board.movieActive == true {
                Button("Stop video wallpaper") { store.board.movieActive = false; store.refreshWallpaper() }
            }
            Toggle("Tiles on all Spaces",isOn:store.flag(\.allSpaces))
            Text("Right margin  \(Int(store.board.rightMargin ?? 11))%")
            Slider(value:Binding(get:{store.board.rightMargin ?? 11},set:{ store.board.rightMargin = $0 }),in:0...45,step:1)
            Text("Leave room for Finder files and Mac widgets.").font(.caption).foregroundStyle(.secondary)
            Button("Restore previous wallpaper") { store.restore() }
            Text("Reopen settings from the Dock or the F menu.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

final class StudioSelection: ObservableObject {
    var initial: CGRect?
}

struct StudioPreview: View {
    @EnvironmentObject var store: Store
    @ObservedObject var model: StudioSelection
    var body: some View {
        GeometryReader { geo in
            let size = store.workspaceSize
            let available = geo.size.width * (1 - CGFloat(store.board.rightMargin ?? 11)/100)
            let scale = max(CGFloat(0.001),min(available/size.width,geo.size.height/size.height))
            ZStack(alignment:.topLeading) {
                if store.board.movieActive == true, let path = store.board.motionWallpaper {
                    Movie(path:path,fill:true,play:false).frame(width:geo.size.width,height:geo.size.height)
                } else if let image = store.wallpaperImage {
                    Image(nsImage:image).resizable().scaledToFit()
                        .frame(width:geo.size.width,height:geo.size.height).background(.black)
                } else { store.wallColor }
                ZStack(alignment:.topLeading) {
                    ForEach(store.board.tiles) { tile in
                        let rect = tile.rect(size)
                        TileSurface(id:tile.id,preview:true)
                            .frame(width:rect.width,height:rect.height)
                            .position(x:rect.midX,y:rect.midY)
                    }
                }.frame(width:size.width,height:size.height)
                    .scaleEffect(scale,anchor:.topLeading)
                    .frame(width:geo.size.width,height:geo.size.height,alignment:.topLeading)
                    .allowsHitTesting(false)
                ForEach(store.board.tiles) { tile in
                    let r = tile.rect(size)
                    let selected = tile.id == store.selectedID
                    Rectangle().fill(Color.clear).contentShape(Rectangle())
                        .onTapGesture { store.select(tile.id) }
                        .gesture(drag(tile,scale:scale,handle:.zero))
                        .overlay {
                            if selected { Rectangle().stroke(store.accent,lineWidth:2).allowsHitTesting(false) }
                        }
                        .overlay {
                            if selected {
                                ForEach(0..<9,id:\.self) { index in
                                    let x = CGFloat(index%3-1), y = CGFloat(index/3-1)
                                    if index != 4 {
                                        Circle().fill(store.accent).frame(width:8,height:8)
                                            .overlay(Circle().stroke(.white,lineWidth:1))
                                            .frame(width:16,height:16).contentShape(Rectangle())
                                            .gesture(drag(tile,scale:scale,handle:CGSize(width:x,height:y)))
                                            .position(x:(x+1)*r.width*scale/2,y:(y+1)*r.height*scale/2)
                                    }
                                }
                            }
                        }
                        .frame(width:r.width*scale,height:r.height*scale)
                        .position(x:r.midX*scale,y:r.midY*scale)
                        .zIndex(selected ? 1 : 0)
                }
            }.coordinateSpace(name:"mini")
        }
    }
    func drag(_ tile: Tile, scale: CGFloat, handle: CGSize) -> some Gesture {
        DragGesture(minimumDistance:2,coordinateSpace:.named("mini")).onChanged { event in
            guard let i = store.board.tiles.firstIndex(where:{ $0.id == tile.id }) else { return }
            if model.initial == nil {
                store.checkpoint()
                store.select(tile.id)
                model.initial = tile.rect(store.workspaceSize)
            }
            let delta = CGSize(width:event.translation.width/scale,height:event.translation.height/scale)
            if let start = model.initial {
                let others = store.board.tiles.filter { $0.id != tile.id }.map { FDRect($0.rect(store.workspaceSize)) }
                var item = store.board.tiles[i]
                let ok = item.drag(from:start,by:delta,handle:handle,in:store.workspaceSize,peers:others,
                                   snap:store.board.snapping != false,protect:store.board.collision != false)
                store.blocked = !ok
                if ok { store.board.tiles[i] = item }
            }
        }.onEnded { _ in model.initial = nil; store.blocked = false }
    }
}

struct TileInspector: View {
    @EnvironmentObject var store: Store
    let tile: Tile
    func update(_ action: (inout Tile) -> Void) {
        if let i = store.board.tiles.firstIndex(where:{ $0.id == tile.id }) {
            action(&store.board.tiles[i])
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label(tile.type.title,systemImage:tile.type.icon).font(.title3.bold())
            if tile.type == .photo || tile.type == .gallery {
                Button(tile.type == .gallery ? "Choose gallery…" : "Choose photo…") { store.choose(tile) }
                if tile.type == .gallery {
                    Picker("Slideshow",selection:Binding(get:{tile.seconds},set:{ next in
                        store.checkpoint()
                        update { $0.seconds = next }
                    })) {
                        ForEach([0,10,60,300],id:\.self) { n in Text(n == 0 ? "Off" : "\(n) s").tag(n) }
                    }
                }
            }
            if tile.type == .photo || tile.type == .gallery {
                Button("Saved pictures…") { store.recoverPhotos(for:tile) }
                    .help("Choose from the pictures already copied into Fragments")
            }
            extras
            TileBackgroundInspector(id:tile.id)
            let r = tile.rect(store.workspaceSize)
            Text("\(Int(r.width)) × \(Int(r.height)) pt").monospacedDigit().foregroundStyle(.secondary)
            Text("Corners  \(Int(tile.radius)) pt")
            Slider(value:Binding(get:{tile.radius},set:{ n in update { $0.radius = n } }),
                   in:0...60,onEditingChanged:{ if $0 { store.checkpoint() } })
            Text("Opacity  \(Int((tile.opacity ?? 1)*100))%")
            Slider(value:Binding(get:{tile.opacity ?? 1},set:{ n in update { $0.opacity = n } }),in:0.25...1,
                   onEditingChanged:{ if $0 { store.checkpoint() } })
            HStack {
                Button("Bring forward") {
                    store.checkpoint()
                    store.board.tiles = store.board.tiles.filter { $0.id != tile.id } + [tile]
                }
                Button(role:.destructive) {
                    store.checkpoint()
                    store.selectedID = nil
                    store.board.tiles.removeAll { $0.id == tile.id }
                } label: { Image(systemName:"trash") }.help("Remove tile")
            }
        }
    }
}

extension TileInspector {
    @ViewBuilder var extras: some View {
        if [.photo,.gallery,.video].contains(tile.type) {
            Toggle("Fill frame",isOn:Binding(get:{tile.fill == true},set:{ value in
                store.checkpoint()
                update { $0.fill = value }
            }))
        }
        if [.shortcuts,.music,.video].contains(tile.type) {
            Button(tile.type == .shortcuts ? "Choose files or apps…" : tile.type == .music ? "Choose audio…" : "Choose video…") { store.choosePaths(tile) }
            if let paths = tile.paths {
                Text("\(paths.count) linked locally").font(.caption).foregroundStyle(.secondary)
            }
        }
        if tile.type == .focus {
            FocusDurationEditor()
        }

        if tile.type == .clock { Toggle("12-hour clock",isOn:$store.board.twelveHour) }
        if [.weather,.clock,.calendar].contains(tile.type) { Button("Connected services…") { store.tab = 1 } }
        if tile.type == .note { Text("Write on the desktop. Your note saves locally.").font(.caption) }
    }
}


private final class FocusDurationDraft: ObservableObject {
    @Published var minutes = ""
    @Published var seconds = ""
    func load(_ duration: Int) {
        minutes = String(max(0,duration)/60)
        seconds = String(max(0,duration)%60)
    }
}

private struct FocusDurationEditor: View {
    @EnvironmentObject var store: Store
    @StateObject private var draft = FocusDurationDraft()
    private var custom: Int? {
        FocusSession.customDuration(minutes:draft.minutes,seconds:draft.seconds)
    }
    private func apply(_ duration: Int) {
        if store.setFocusDuration(duration) { draft.load(duration) }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Text("Session length")
            HStack(spacing:4) {
                ForEach([1,5,15,25,50],id:\.self) { mins in
                    Button("\(mins)m") { apply(mins*60) }
                        .help("Reset to \(mins) minutes")
                }
            }.controlSize(.small)
            HStack(alignment:.bottom,spacing:8) {
                VStack(alignment:.leading,spacing:3) {
                    Text("Minutes").font(.caption)
                    TextField("0",text:$draft.minutes).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Custom focus minutes")
                }
                VStack(alignment:.leading,spacing:3) {
                    Text("Seconds").font(.caption)
                    TextField("0",text:$draft.seconds).textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Custom focus seconds")
                }
                Button("Set") { if let custom { apply(custom) } }
                    .disabled(custom == nil)
                    .help("Set and reset the timer to this duration")
            }
            if custom == nil {
                Text("Enter 1 second–24 hours. Seconds: 0–59.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .onAppear { draft.load(store.focus.duration) }
        .onChange(of:store.focus.duration) { _, duration in draft.load(duration) }
        .onSubmit { if let custom { apply(custom) } }
    }
}
