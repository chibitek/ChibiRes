import ChibiResCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionHeader(title: "History", subtitle: "Every change ChibiRes makes to your displays.")
                Button("Clear") { model.document.history.removeAll(); model.save() }.disabled(model.document.history.isEmpty)
            }
            if model.document.history.isEmpty {
                ContentUnavailableView("Nothing yet", systemImage: "clock", description: Text("Changes you make show up here."))
            } else {
                List(model.document.history) { event in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(event.date.formatted(date: .abbreviated, time: .shortened)).font(.caption.monospacedDigit()).foregroundStyle(Brand.tertiaryText).frame(width: 150, alignment: .leading)
                        Text(event.message).textSelection(.enabled)
                    }
                }
                .scrollContentBackground(.hidden)
                .card()
            }
        }
        .padding(24)
    }
}
