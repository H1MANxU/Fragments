import SwiftUI
import UniformTypeIdentifiers

extension Store {
    func flag(_ key: WritableKeyPath<Board,Bool?>) -> Binding<Bool> {
        Binding(get:{ self.board[keyPath:key] != false },set:{ self.board[keyPath:key] = $0 })
    }
}

private final class PreferenceDraft: ObservableObject {
    @Published var city = ""
    @Published var scene = Scene.study
    @Published var time = Date()
}

struct Connections: View {
    @EnvironmentObject var store: Store
    @StateObject private var draft = PreferenceDraft()
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Connected services").font(.headline)
            Toggle("Next calendar event",isOn:Binding(get:{store.board.agenda == true},set:{ on in
                if on {
                    store.events.enable { allowed in
                        store.board.agenda = allowed
                        if !allowed { store.warning = "Calendar access is off. Check System Settings → Privacy & Security." }
                    }
                } else { store.board.agenda = false; store.events.reload(false) }
            }))
            Text("Shows the next timed event in 24 hours. Fragments only reads events.").font(.caption).foregroundStyle(.secondary)
            TextField("City for weather",text:$draft.city)
            HStack {
                Button("Connect") {
                    store.board.city = draft.city.trimmingCharacters(in:.whitespacesAndNewlines)
                    store.weather.refresh(store.board.city,force:true)
                }.disabled(draft.city.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                Button("Disconnect") {
                    draft.city = ""; store.board.city = nil; store.weather.refresh(nil,force:true)
                }
            }
            Text("Sends the city to Open-Meteo for a forecast every 30 minutes.").font(.caption).foregroundStyle(.secondary)
            Link("Weather data by Open-Meteo",destination:URL(string:"https://open-meteo.com/")!).font(.caption)
        }.onAppear { draft.city = store.board.city ?? "" }
    }
}

struct Rules: View {
    @EnvironmentObject var store: Store
    @StateObject private var draft = PreferenceDraft()
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Layout rules",systemImage:"bolt").font(.headline)
            Picker("Layout",selection:$draft.scene) {
                ForEach(Scene.allCases,id:\.self) { mode in Text(mode.rawValue).tag(mode) }
            }
            DatePicker("Daily",selection:$draft.time,displayedComponents:.hourAndMinute)
            Button("Add daily rule") {
                let cal = Calendar.current
                let minute = cal.component(.hour,from:draft.time)*60 + cal.component(.minute,from:draft.time)
                add(SceneRule(scene:draft.scene,minute:minute))
            }
            Button("When an app opens…") {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.applicationBundle]
                panel.directoryURL = URL(fileURLWithPath:"/Applications")
                guard panel.runModal() == .OK, let url = panel.url,
                      let id = Bundle(url:url)?.bundleIdentifier else { return }
                add(SceneRule(scene:draft.scene,minute:0,appID:id,label:url.deletingPathExtension().lastPathComponent))
            }
            ForEach(store.board.rules ?? []) { rule in
                HStack {
                    VStack(alignment:.leading) {
                        Text(rule.label ?? String(format:"Daily %02d:%02d",rule.minute/60,rule.minute%60))
                        Text(rule.scene.rawValue).font(.caption).foregroundStyle(store.accent)
                    }
                    Spacer()
                    Button { store.board.rules?.removeAll { $0.id == rule.id } } label: { Image(systemName:"minus.circle") }
                }
            }
            Text("One rule per app or time. App rules also run when you switch back to that app.").font(.caption).foregroundStyle(.secondary)
        }
    }
    func add(_ rule: SceneRule) {
        var rules = store.board.rules ?? []
        rules.removeAll { $0.appID == rule.appID && (rule.appID != nil || $0.minute == rule.minute) }
        rules.append(rule)
        store.board.rules = rules
    }
}
