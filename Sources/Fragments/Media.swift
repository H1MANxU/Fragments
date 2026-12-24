import SwiftUI
import AVFoundation

enum Resources {
    static var bundle: Bundle {
        #if SWIFT_PACKAGE
        return .module
        #else
        return .main
        #endif
    }
    // The original design board acts as an atlas for two photography regions only.
    static let scenes: [NSImage] = {
        guard let url = bundle.url(forResource:"Scenes",withExtension:"png"),
              let image = NSImage(contentsOf:url)?.cgImage(forProposedRect:nil,context:nil,hints:nil) else { return [] }
        let bounds = [CGRect(x:27,y:110,width:1014,height:349),CGRect(x:26,y:485,width:487,height:378)]
        return bounds.compactMap { rect -> NSImage? in
            guard let part = image.cropping(to:rect) else { return nil }
            return NSImage(cgImage:part,size:NSSize(width:part.width,height:part.height))
        }
    }()
}

final class MovieView: NSView {
    let video = AVPlayerLayer()
    private var loop: AVPlayerLooper?
    private var source: String?
    override init(frame: NSRect) {
        super.init(frame:frame)
        layer = video
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("No storyboard") }
    func load(_ path: String?, fill: Bool, play: Bool) {
        video.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        if source != path {
            stop()
            source = path
            guard let path else { return }
            let player = AVQueuePlayer()
            player.isMuted = true
            loop = AVPlayerLooper(player:player,templateItem:AVPlayerItem(url:URL(fileURLWithPath:path)))
            video.player = player
        }
        if play { video.player?.play() } else { video.player?.pause() }
    }
    func stop() {
        video.player?.pause()
        loop?.disableLooping()
        loop = nil
        video.player = nil
        source = nil
    }
}

struct Movie: NSViewRepresentable {
    let path: String
    let fill: Bool
    let play: Bool
    func makeNSView(context: Context) -> MovieView { MovieView(frame:.zero) }
    func updateNSView(_ view: MovieView, context: Context) { view.load(path,fill:fill,play:play) }
    static func dismantleNSView(_ view: MovieView, coordinator: ()) { view.stop() }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MovieView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

struct AnimatedImage: NSViewRepresentable {
    let image: NSImage
    let playing: Bool
    func makeNSView(context: Context) -> NSImageView {
        let v = NSImageView()
        v.imageScaling = .scaleProportionallyUpOrDown
        return v
    }
    func updateNSView(_ view: NSImageView, context: Context) {
        if view.image !== image { view.image = image }
        view.animates = playing && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSImageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }
}

final class AudioDeck: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing = false
    @Published var index = 0
    @Published var error: String?
    private var player: AVAudioPlayer?
    private var paths: [String] = []
    var title: String {
        guard paths.indices.contains(index) else { return "Local music" }
        return URL(fileURLWithPath:paths[index]).deletingPathExtension().lastPathComponent
    }
    func load(_ files: [String]) {
        stop()
        paths = files
        index = 0
        error = nil
        objectWillChange.send()
    }
    func stop() { player?.stop(); player = nil; playing = false }
    func toggle() {
        if playing { player?.pause(); playing = false; return }
        guard paths.indices.contains(index) else { return }
        do {
            if player == nil {
                player = try AVAudioPlayer(contentsOf:URL(fileURLWithPath:paths[index]))
                player?.delegate = self
            }
            playing = player?.play() == true
            error = playing ? nil : "Cannot play this file"
        } catch { self.error = "File missing or unsupported" }
    }
    func step(_ delta: Int) {
        guard !paths.isEmpty else { return }
        stop()
        index = (index+delta+paths.count)%paths.count
        toggle()
    }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if index+1 < paths.count && flag { step(1) } else { stop() }
    }
    var fraction: Double {
        get { guard let player, player.duration > 0 else { return 0 }; return player.currentTime/player.duration }
        set { if let player { player.currentTime = player.duration*newValue } }
    }
}

struct MusicTile: View {
    let tile: Tile
    let preview: Bool
    @StateObject private var deck = AudioDeck()
    @EnvironmentObject var store: Store
    @AppStorage private var youtube: Bool

    init(tile: Tile, preview: Bool) {
        self.tile = tile
        self.preview = preview
        _youtube = AppStorage(wrappedValue:false,"Fragments.YouTubeMusic." + tile.id.uuidString)
    }

    private var sources: some View {
        Menu {
            Button { youtube = false } label: {
                Label("Local music",systemImage:youtube ? "music.note" : "checkmark")
            }
            Button { youtube = true } label: {
                Label("YouTube Music",systemImage:youtube ? "checkmark" : "play.rectangle")
            }
        } label: {
            Image(systemName:"chevron.down.circle").font(.body)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Choose music source").accessibilityLabel("Choose music source")
    }

    var body: some View {
        Group {
            if youtube {
                YouTubeNowPlayingView(preview:preview,sourceMenu:sources).padding(12)
            } else {
                localPlayer
            }
        }
        .onChange(of:tile.paths,initial:true) { _,paths in deck.load(paths ?? []) }
        .onChange(of:youtube) { _,active in
            if active && deck.playing { deck.toggle() }
        }
        .onDisappear { deck.stop() }
        .onChange(of:store.hidden) { _,hidden in if hidden && deck.playing { deck.toggle() } }
    }

    private var localPlayer: some View {
        GeometryReader { g in
            HStack(spacing:14) {
                if g.size.width > 255 {
                    ZStack {
                        Circle().fill(RadialGradient(colors:[.gray,.black,.gray.opacity(0.55),.black],center:.center,startRadius:1,endRadius:g.size.height*0.48))
                        ForEach(1..<6,id:\.self) { i in
                            Circle().stroke(.white.opacity(0.15)).padding(CGFloat(i)*3)
                        }
                        Circle().fill(store.accent).scaleEffect(0.35)
                        Circle().fill(.black).frame(width:5,height:5)
                    }.frame(width:min(g.size.height,g.size.width*0.31)).aspectRatio(1,contentMode:.fit)
                }
                VStack(alignment:.leading,spacing:5) {
                    HStack(spacing:4) {
                        Button { store.choosePaths(tile) } label: {
                                Text(deck.error ?? deck.title).font(.headline).lineLimit(1).truncationMode(.middle)
                            }.buttonStyle(.plain).help("Select local audio")
                        Spacer(minLength:0)
                        sources
                    }
                        if (tile.paths ?? []).isEmpty {
                            Button("Choose tracks…") { store.choosePaths(tile) }.controlSize(.small)
                        } else {
                            TimelineView(.periodic(from:.now,by:deck.playing ? 0.5 : 60)) { _ in
                                Slider(value:Binding(get:{ deck.fraction },set:{ deck.fraction = $0 }),in:0...1).controlSize(.mini)
                            }
                        }
                        HStack {
                            Spacer()
                            Button { deck.step(-1) } label: { Image(systemName:"backward.end.fill") }
                            Spacer()
                            Button {
                                if (tile.paths ?? []).isEmpty { store.choosePaths(tile) } else { deck.toggle() }
                            } label: { Image(systemName:deck.playing ? "pause.fill" : "play.fill") }
                            Spacer()
                            Button { deck.step(1) } label: { Image(systemName:"forward.end.fill") }
                            Spacer()
                        }.buttonStyle(.plain)
                }
            }.frame(width:g.size.width,height:g.size.height)
        }.padding(12)
    }
}
