import AppKit
import SwiftUI
import CoreGraphics

struct BrowserPlayback: Decodable {
    let title: String
    let artist: String
    let position: Double
    let duration: Double
    let paused: Bool
    let artwork: String?
    var artworkURL: URL? {
        guard let artwork, let url = URL(string:artwork), url.scheme == "https",
              let host = url.host?.lowercased(), url.user == nil, url.password == nil,
              ["ytimg.com","googleusercontent.com","ggpht.com"].contains(where: {
                  host == $0 || host.hasSuffix("." + $0)
              }) else { return nil }
        return url
    }
    func fraction(at time: Double) -> Double {
        guard duration > 0, time.isFinite else { return 0 }
        return min(1,max(0,time/duration))
    }
    var valid: Bool { !title.isEmpty && position.isFinite && duration.isFinite && position >= 0 && duration >= 0 }
}

// Reads the metadata and clock of the official player already open by the user.
// No media requests, lyrics scraping, account credentials or streaming inside Fragments.
enum MusicBrowser: String, CaseIterable {
    case brave = "com.brave.Browser"
    case chrome = "com.google.Chrome"
    var title: String { self == .brave ? "Brave" : "Chrome" }
    static let javascript = """
    (() => {
      const v = document.querySelector('video');
      const m = navigator.mediaSession && navigator.mediaSession.metadata;
      if (!v || !m || !m.title || !Number.isFinite(v.currentTime)) return '';
      // Select only cover image metadata, never a media stream.
      const images = Array.from(m.artwork || []).filter(a => a && typeof a.src === 'string');
      const size = a => Math.max(...String(a.sizes || '').split(' ').map(s => Number(s.split('x')[0]) || 0),0);
      images.sort((a,b) => size(b)-size(a));
      return JSON.stringify({title:m.title,artist:m.artist||'',position:Math.max(0,v.currentTime),
        duration:Number.isFinite(v.duration)?Math.max(0,v.duration):0,paused:v.paused||v.ended,
        artwork:images.length ? images[0].src : null});
    })()
    """
    func read() -> BrowserPlayback? {
        let script = #"""
        on run argv
            set payload to item 1 of argv
            set fallback to ""
            with timeout of 3 seconds
                tell application id "\#(rawValue)"
                    repeat with w in windows
                        repeat with t in tabs of w
                            if (URL of t starts with "https://music.youtube.com/") then
                                set info to execute t javascript payload
                                if info is not missing value and info is not "" then
                                    if info contains "\"paused\":false" then return info
                                    set fallback to info
                                end if
                            end if
                        end repeat
                    end repeat
                end tell
            end timeout
            return fallback
        end run
        """#
        let proc = Process(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath:"/usr/bin/osascript")
        proc.arguments = ["-e",script,Self.javascript]
        proc.standardOutput = output
        proc.standardError = FileHandle.nullDevice
        do { try proc.run() } catch { return nil }
        // Read before waiting so a full pipe cannot deadlock the subprocess.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0, let value = try? JSONDecoder().decode(BrowserPlayback.self,from:data),
              value.valid else { return nil }
        return value
    }
}

// Generic macOS multimedia key input. Playback is handled by the user's active player.
enum SystemMediaKeys {
    static func send(_ key: Int) -> Bool {
        guard CGPreflightPostEventAccess() || CGRequestPostEventAccess() else { return false }
        for state in [0xA,0xB] {
            guard let event = NSEvent.otherEvent(with:.systemDefined,location:.zero,
                modifierFlags:[],timestamp:0,windowNumber:0,context:nil,subtype:8,
                data1:(key << 16) | (state << 8),data2:-1)?.cgEvent else { return false }
            event.post(tap:.cghidEventTap)
        }
        return true
    }
}

@MainActor
final class NowPlayingModel: ObservableObject {
    @Published private(set) var playback: BrowserPlayback?
    @Published var status = "Connect your player"
    @Published var controlNote = ""
    private var received = ProcessInfo.processInfo.systemUptime
    private var session = UUID()
    private var inFlight = false
    var position: Double {
        guard let player = playback else { return 0 }
        let delta = player.paused ? 0 : min(2,max(0,ProcessInfo.processInfo.systemUptime-received))
        return min(player.duration > 0 ? player.duration : Double.greatestFiniteMagnitude,player.position+delta)
    }
    func reset() {
        session = UUID()
        playback = nil
        controlNote = ""
        status = "Connect your player"
    }
    func poll(_ browser: MusicBrowser) async {
        guard !inFlight else { return }
        guard NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == browser.rawValue }) else {
            reset()
            status = "Open YouTube Music in \(browser.title)"
            return
        }
        inFlight = true
        let token = session
        let value: BrowserPlayback? = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos:.utility).async {
                continuation.resume(returning:browser.read())
            }
        }
        inFlight = false
        guard token == session, !Task.isCancelled else { return }
        guard let value else {
            playback = nil
            controlNote = ""
            status = "Open a song • enable JavaScript from Apple Events in \(browser.title)"
            return
        }
        received = ProcessInfo.processInfo.systemUptime
        playback = value
        status = ""
    }
}

@MainActor
struct YouTubeNowPlayingView<SourceMenu: View>: View {
    let preview: Bool
    let sourceMenu: SourceMenu
    @StateObject private var player = NowPlayingModel()
    // Preserve the existing user's browser selection.
    @AppStorage("Fragments.LyricsBrowser") private var connection = ""
    @EnvironmentObject var store: Store
    private var browser: MusicBrowser? { MusicBrowser(rawValue:connection) }

    var body: some View {
        GeometryReader { g in
            HStack(spacing:10) {
                if g.size.width >= 190 {
                    cover
                        .frame(width:min(128,g.size.height,g.size.width*0.32),
                               height:min(128,g.size.height,g.size.width*0.32))
                        .clipShape(RoundedRectangle(cornerRadius:8))
                }
                VStack(alignment:.leading,spacing:5) {
                    HStack(spacing:4) {
                        VStack(alignment:.leading,spacing:2) {
                            Text(player.playback?.title ?? "YouTube Music")
                                .font(.system(size:g.size.height > 85 ? 16 : 12,weight:.semibold))
                                .lineLimit(1).minimumScaleFactor(0.75)
                            if let artist = player.playback?.artist, !artist.isEmpty {
                                Text(artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength:0)
                        Menu {
                            ForEach(MusicBrowser.allCases,id:\.self) { option in
                                Button("Connect \(option.title)") {
                                    connection = option.rawValue
                                    player.reset()
                                }
                            }
                            Button("Disconnect") { connection = ""; player.reset() }
                            Link("Open YouTube Music",destination:URL(string:"https://music.youtube.com/")!)
                            Button("Media key permissions…") {
                                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        } label: { Image(systemName:"ellipsis.circle") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help("Player connection")
                        sourceMenu
                    }
                    if let state = player.playback {
                        TimelineView(.periodic(from:.now,by:0.5)) { _ in
                            let time = player.position
                            VStack(spacing:4) {
                                ProgressView(value:state.fraction(at:time)).progressViewStyle(.linear)
                                    .tint(store.accent)
                                if g.size.height >= 82 {
                                    HStack {
                                        Text(clock(time))
                                        Spacer()
                                        Text(clock(state.duration))
                                    }.font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                                }
                                HStack {
                                    Spacer(minLength:0)
                                    control(18,"backward.end.fill","Previous")
                                    Spacer(minLength:0)
                                    control(16,state.paused ? "play.fill" : "pause.fill","Play / pause")
                                    Spacer(minLength:0)
                                    control(17,"forward.end.fill","Next")
                                    Spacer(minLength:0)
                                }.buttonStyle(.plain)
                            }
                        }
                        if !player.controlNote.isEmpty && g.size.height > 100 {
                            Text(player.controlNote).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                    } else {
                        Text(browser == nil ? "Connect Brave or Chrome from the menu." : player.status)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(3)
                        Link("Open YouTube Music",destination:URL(string:"https://music.youtube.com/")!)
                            .font(.caption)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
            }.frame(width:g.size.width,height:g.size.height)
        }
        .task(id:connection) {
            guard !preview, let browser else { return }
            while !Task.isCancelled {
                await player.poll(browser)
                try? await Task.sleep(nanoseconds:900_000_000)
            }
        }
    }
    @ViewBuilder private var cover: some View {
        if let url = player.playback?.artworkURL {
            AsyncImage(url:url) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else { placeholder }
            }.id(url).clipped()
        } else { placeholder }
    }
    private var placeholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius:8).fill(.white.opacity(0.07))
            Image(systemName:"music.note").font(.system(size:26,weight:.medium))
                .foregroundStyle(store.accent)
        }
    }
    private func clock(_ value: Double) -> String {
        let s = Int(min(359_999,max(0,value)))
        return String(format:"%d:%02d",s/60,s%60)
    }
    private func control(_ key: Int,_ symbol: String,_ name: String) -> some View {
        Button {
            if SystemMediaKeys.send(key) {
                player.controlNote = ""
            } else {
                player.controlNote = "Enable media key permissions…"
                if let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
        } label: {
            Image(systemName:symbol).font(.system(size:15,weight:.semibold))
                .frame(minWidth:22,minHeight:22)
        }
        .help(name + " using macOS media keys")
        .accessibilityLabel(name)
    }
}
