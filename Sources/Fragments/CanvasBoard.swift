import SwiftUI

extension Color {
    static let coal = Color(red:0.09,green:0.10,blue:0.09)
    static let paper = Color(red:0.94,green:0.92,blue:0.86)
    static let ember = Color(red:1,green:0.41,blue:0.19)
}

struct TileSurface: View {
    @EnvironmentObject var store: Store
    let id: UUID
    var preview = false
    var body: some View {
        if let value = store.board.tiles.first(where:{ $0.id == id }) {
            let binding = Binding<Tile>(get:{
                store.board.tiles.first(where:{ $0.id == id }) ?? value
            },set:{ updated in
                if let i = store.board.tiles.firstIndex(where:{ $0.id == id }) { store.board.tiles[i] = updated }
            })
            GeometryReader { geo in
                let minimum = value.type.minimum
                let scale = max(0.01,min(1,geo.size.width/minimum.width,geo.size.height/minimum.height))
                let style = value.background ?? TileBackground()
                ZStack {
                    if style.custom { WidgetBackgroundLayer(style:style,preview:preview) }
                    content(value,binding)
                        .foregroundStyle(style.textColor ?? Color.primary)
                }
                .environment(\.tileBackground,style)
                .frame(width:geo.size.width/scale,height:geo.size.height/scale)
                .scaleEffect(scale,anchor:.topLeading)
            }
            .background(value.background?.custom == true ? Color.clear : Color.coal)
            .clipShape(RoundedRectangle(cornerRadius:value.radius,style:.circular))
            .overlay(RoundedRectangle(cornerRadius:value.radius).strokeBorder(.white.opacity(0.15)).allowsHitTesting(false))
            .opacity(value.opacity ?? 1)
            .preferredColorScheme(.dark).tint(store.accent)
            .contextMenu {
                Button("Personalize this tile…") { store.inspect(id) }
                Button("Hide tiles") { store.conceal() }
            }
        }
    }
    @ViewBuilder private func content(_ value: Tile, _ binding: Binding<Tile>) -> some View {
            Group {
                switch value.type {
                case .clock: ClockTile()
                case .calendar: MonthTile()
                case .assistant: TasksTile()
                case .focus: FocusTile()
                case .status: SystemTile(stats:store.metrics)
                case .weather: WeatherTile(forecast:store.weather)
                case .note: NotesTile(tile:binding)
                case .shortcuts: ShortcutsTile(tile:value)
                case .music: MusicTile(tile:value,preview:preview)
                case .video:
                    if value.background?.custom == true {
                        Color.clear
                    } else if let path = value.paths?.first, FileManager.default.fileExists(atPath:path) {
                        Movie(path:path,fill:value.fill == true,play:!preview && !store.hidden)
                    } else { Button("Choose video…") { store.choosePaths(value) } }
                case .gallery,.photo: PhotoTile(tile:binding,preview:preview)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}
