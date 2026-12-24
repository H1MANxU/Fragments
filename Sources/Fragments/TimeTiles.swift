import SwiftUI

struct ClockTile: View {
    @EnvironmentObject var store: Store
    @Environment(\.tileBackground) private var background
    var body: some View {
        TimelineView(.everyMinute) { context in
            GeometryReader { g in
                let date = context.date
                let h = Calendar.current.component(.hour,from:date)
                let m = Calendar.current.component(.minute,from:date)
                let twelve = store.board.twelveHour
                let hour = twelve ? ((h+11)%12)+1 : h
                VStack(alignment:.leading,spacing:0) {
                    HStack {
                        Text(date,format:.dateTime.weekday(.abbreviated))
                        Spacer()
                        Text(date,format:.dateTime.day().month())
                    }
                    Spacer(minLength:0)
                    Text(String(format:"%02d:%02d",hour,m))
                        .font(.system(size:min(g.size.width*0.35,g.size.height*0.51),weight:.semibold,design:.serif))
                        .tracking(-g.size.width*0.022).monospacedDigit()
                    Spacer(minLength:0)
                    HStack {
                        WeatherTile(forecast:store.weather,compact:true)
                        Spacer()
                        if twelve { Text(h < 12 ? "AM" : "PM") }
                    }
                }.font(.system(size:min(12,g.size.width*0.038),weight:.bold,design:.monospaced))
                    .textCase(.uppercase).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(background.textColor ?? Color.coal).padding(min(g.size.height,g.size.width)*0.085)
                    .frame(width:g.size.width,height:g.size.height).background(background.custom ? Color.clear : Color.paper)
            }
        }.onTapGesture { store.board.twelveHour.toggle() }.help("Switch 12 / 24 hour time")
    }
}

struct MonthTile: View {
    @Environment(\.tileBackground) private var background
    @StateObject private var ui = TimeTilesModel()
    let cal = Calendar(identifier:.gregorian)
    var body: some View {
        TimelineView(.everyMinute) { context in
            let today = context.date
            let first = cal.dateInterval(of:.month,for:today)!.start
            let month = cal.date(byAdding:.month,value:ui.offset,to:first)!
            let blank = (cal.component(.weekday,from:month)+5)%7
            let count = cal.range(of:.day,in:.month,for:month)!.count
            VStack(spacing:0) {
            GeometryReader { g in
                let row = max(8,(g.size.height-30)/7)
                VStack(spacing:0) {
                    HStack {
                        Text(month,format:.dateTime.month(.wide).year()).bold()
                            .font(.system(size:min(26,g.size.width*0.075))).lineLimit(1).minimumScaleFactor(0.55)
                            .onTapGesture { ui.offset = 0 }.help("Return to this month")
                        Spacer()
                        Button { ui.offset -= 1 } label: { Image(systemName:"chevron.left") }
                        Button { ui.offset += 1 } label: { Image(systemName:"chevron.right") }
                    }.controlSize(.small).frame(height:30)
                    ForEach(0..<7,id:\.self) { y in
                        HStack(spacing:0) {
                            ForEach(0..<7,id:\.self) { x in
                                let n = (y-1)*7+x-blank+1
                                let active = y > 0 && ui.offset == 0 && n == cal.component(.day,from:today)
                                let label = y == 0 ? ["M","T","W","T","F","S","S"][x] : ((1...count).contains(n) ? String(n) : "")
                                Text(label).font(.system(size:min(row*0.53,g.size.width/20)))
                                    .foregroundStyle(active ? Color.coal : (background.textColor ?? Color.white).opacity(y == 0 ? 0.52 : 1))
                                    .frame(maxWidth:.infinity).frame(height:row)
                                    .background { if active { Circle().fill(store.accent) } }
                            }
                        }
                    }
                }
            }.padding(.horizontal,14).padding(.vertical,8)
            if store.board.agenda == true { EventLine(events:store.events) }
            }
        }.onChange(of:locked) { _, value in if value { ui.offset = 0 } }
    }
    @EnvironmentObject var store: Store
    private var locked: Bool { store.board.locked }
}

private final class TimeTilesModel: ObservableObject {
    @Published var offset = 0
}

struct EventLine: View {
    @ObservedObject var events: Agenda
    var body: some View {
        Text(events.next).lineLimit(1).font(.caption2).foregroundStyle(.secondary).padding(.bottom,5)
    }
}
