import SwiftUI

struct FocusTile: View {
    @EnvironmentObject var store: Store
    @Environment(\.tileBackground) private var background
    var body: some View {
        let session = store.focus
        TimelineView(.periodic(from:.now,by:session.end == nil ? 60 : 1)) { tick in
            let seconds = session.remaining(tick.date)
            GeometryReader { g in
                ZStack {
                    if !background.custom { Sunset() }
                    VStack(spacing:2) {
                        HStack {
                            Label(seconds == 0 ? "Complete" : "Focus",systemImage:"stopwatch")
                            Spacer()
                            Button { store.setFocus(FocusSession(duration:session.duration,paused:session.duration)) } label: {
                                Image(systemName:"arrow.counterclockwise")
                            }.help("Reset focus")
                        }.font(.callout).buttonStyle(.plain)
                        Spacer(minLength:0)
                        Text(String(format:"%02d:%02d",seconds/60,seconds%60))
                            .font(.system(size:min(g.size.height*0.43,g.size.width*0.26),weight:.medium,design:.serif))
                            .lineLimit(1).minimumScaleFactor(0.6).monospacedDigit()
                        Spacer(minLength:0)
                        Button { store.toggleFocus() } label: {
                            Image(systemName:store.focusAlarmActive ? "bell.slash.circle.fill" :
                                (session.end != nil && seconds > 0 ? "pause.circle.fill" : "play.circle.fill"))
                                .font(.system(size:min(34,g.size.height*0.22)))
                        }.buttonStyle(.plain).help(store.focusAlarmActive ? "Dismiss Focus alarm" : "Start or pause")
                    }.padding(.horizontal,14).padding(.vertical,8).foregroundStyle(background.textColor ?? Color.paper)
                }
            }
        }
    }
}

struct Sunset: View {
    var body: some View {
        Canvas { ctx,size in
            let w = Double(size.width), h = Double(size.height)
            let colors = [Color(red:0.76,green:0.23,blue:0.08),Color(red:1,green:0.47,blue:0.12),Color(red:0.85,green:0.29,blue:0.16)]
            ctx.fill(Path(CGRect(origin:.zero,size:size)),with:.linearGradient(Gradient(colors:colors),startPoint:.zero,endPoint:CGPoint(x:w*0.1,y:h)))
            let sun = min(w*0.16,h*0.34)
            ctx.fill(Path(ellipseIn:CGRect(x:w*0.83-sun*0.5,y:h*0.57,width:sun,height:sun)),with:.color(.yellow.opacity(0.62)))
            for i in 0...3 {
                var ridge = Path()
                ridge.move(to:CGPoint(x:0,y:h))
                for n in 0...280 {
                    let x = Double(n)/280
                    let crest = sin(x*5.4-1+Double(i)*0.86)*0.086 + cos(x*26+Double(i))*0.022
                    let grain = sin(Double(n)*34.93+Double(i))*0.007
                    let y = 0.64+Double(i)*0.082+crest+grain
                    ridge.addLine(to:CGPoint(x:x*w,y:y*h))
                }
                ridge.addLine(to:CGPoint(x:w,y:h))
                ridge.closeSubpath()
                ctx.fill(ridge,with:.color(Color(red:0.1,green:0.07,blue:0.09).opacity(0.28+Double(i)*0.16)))
            }
        }
    }
}

struct SystemTile: View {
    @ObservedObject var stats: Metrics
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing:5) {
            chart("CPU",stats.cpu)
            chart("RAM",stats.ram)
            if let percent = stats.battery {
                HStack { Image(systemName:"battery.75percent"); Text("\(percent)%"); Spacer() }.font(.caption2).foregroundStyle(.secondary)
            }
        }.padding(11)
    }
    func chart(_ name: String, _ values: [Double]) -> some View {
        VStack(spacing:2) {
            HStack {
                Text(name)
                Spacer()
                Text(values.last.map { "\(Int($0.rounded()))%" } ?? "—")
            }.font(.system(size:11,weight:.semibold,design:.monospaced))
            Canvas { ctx,size in
                var path = Path()
                guard !values.isEmpty else { return }
                for (i,v) in values.enumerated() {
                    let x = Double(36-values.count+i)*size.width/35
                    let pt = CGPoint(x:x,y:(1-v/100)*size.height)
                    if i == 0 { path.move(to:pt) } else { path.addLine(to:pt) }
                }
                ctx.stroke(path,with:.color(store.accent),lineWidth:1.8)
            }
        }
    }
}

struct WeatherTile: View {
    @ObservedObject var forecast: Forecast
    @EnvironmentObject var store: Store
    var compact = false
    var body: some View {
        if compact {
            if !forecast.temp.isEmpty {
                Image(systemName:forecast.icon).foregroundStyle(store.accent)
                Text(forecast.temp + "  " + forecast.place)
            } else {
                Text(TimeZone.current.identifier.components(separatedBy:"/").last?.replacingOccurrences(of:"_",with:" ") ?? "")
            }
        } else {
            VStack(spacing:5) {
                Image(systemName:forecast.icon).font(.title2).foregroundStyle(store.accent)
                if forecast.temp.isEmpty {
                    Button(forecast.message) { store.tab = 1; store.reveal() }.buttonStyle(.plain)
                } else {
                    Text(forecast.temp + "  " + forecast.place).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
                }
                Link("Open-Meteo",destination:URL(string:"https://open-meteo.com/")!).font(.caption2)
            }.padding(10)
        }
    }
}

struct ShortcutsTile: View {
    let tile: Tile
    @EnvironmentObject var store: Store
    var body: some View {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let files = tile.paths ?? ["Documents","Downloads"].map { home.appendingPathComponent($0).path }
        GeometryReader { g in
            let columns = max(1,min(files.count,Int(g.size.width/66)))
            let rows = max(1,(files.count+columns-1)/columns)
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:columns),spacing:4) {
                    ForEach(files,id:\.self) { path in
                        let url = URL(fileURLWithPath:path)
                        Button {
                            if !NSWorkspace.shared.open(url) { store.warning = "Cannot open " + url.lastPathComponent; store.inspect(tile.id) }
                        } label: {
                            VStack(spacing:3) {
                                Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().scaledToFit()
                                    .frame(width:43,height:43)
                                Text(url.deletingPathExtension().lastPathComponent).lineLimit(1).font(.caption)
                            }.frame(maxWidth:.infinity).frame(height:max(64,g.size.height/CGFloat(rows)-4))
                        }.buttonStyle(.plain).help(path)
                    }
                }
            }
        }.padding(7)
    }
}

struct NotesTile: View {
    @Binding var tile: Tile
    @Environment(\.tileBackground) private var background
    var body: some View {
        VStack(alignment:.leading,spacing:8) {
            Label("Notes",systemImage:"square.and.pencil").font(.headline)
            TextEditor(text:Binding(get:{ tile.note ?? "" },set:{ tile.note = $0 }))
                .scrollContentBackground(.hidden).font(.body)
        }.padding(14).background(background.custom ? Color.clear : Color.paper.opacity(0.10))
    }
}
