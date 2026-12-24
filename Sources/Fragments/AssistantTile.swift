import SwiftUI

private final class ReminderDraft: ObservableObject {
    @Published var text = ""
    @Published var hint: String?
}

struct TasksTile: View {
    @EnvironmentObject var store: Store
    @Environment(\.tileBackground) private var background
    @StateObject private var draft = ReminderDraft()
    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Label("Today",systemImage:"checklist").font(.headline)
                Spacer()
                Text(String(store.board.reminders.count)).monospacedDigit().foregroundStyle(.secondary)
            }
            TimelineView(.periodic(from:.now,by:10)) { tick in
                ScrollView {
                    if store.board.reminders.isEmpty {
                        Text("No upcoming reminders").font(.callout).foregroundStyle(.secondary)
                            .frame(maxWidth:.infinity,alignment:.leading)
                    }
                    ForEach(store.board.reminders) { task in
                        HStack {
                            Button { store.complete(task) } label: { Image(systemName:"circle") }
                                .buttonStyle(.plain).help("Complete reminder")
                            Text(task.text).lineLimit(1)
                            Spacer()
                            Text(task.due.formatted(date:Calendar.current.isDateInToday(task.due) ? .omitted : .abbreviated,time:.shortened)).font(.caption)
                        }.foregroundStyle(task.due <= tick.date ? store.accent : (background.textColor ?? Color.paper))
                    }
                }
            }
            if let hint = draft.hint { Text(hint).font(.caption2).foregroundStyle(store.accent) }
            HStack {
                TextField("Gym in 20m",text:$draft.text).textFieldStyle(.plain).onSubmit(submit)
                Button(action:submit) { Image(systemName:"arrow.up.circle.fill").font(.title3) }
                    .buttonStyle(.plain).foregroundStyle(store.accent)
            }.padding(.horizontal,9).padding(.vertical,5).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
        }.padding(11).preferredColorScheme(.dark).tint(store.accent)
    }
    private func submit() {
        guard let item = Reminder.parse(draft.text) else {
            draft.hint = "Include a time, e.g. Gym at 6pm"
            return
        }
        store.schedule(item)
        draft.hint = nil
        draft.text = ""
    }
}
