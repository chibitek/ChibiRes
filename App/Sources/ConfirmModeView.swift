import ChibiResCore
import SwiftUI

struct ConfirmModeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let pending = model.pendingRevert {
                HStack(spacing: 10) {
                    Image(systemName: "display").font(.title2).foregroundStyle(Brand.brightTeal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pending.kind.title).font(.headline)
                        Text("\(pending.kind.summary(displayName: pending.displayName)) in \(pending.secondsLeft) s.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                ProgressView(value: Double(pending.secondsLeft), total: Double(pending.totalSeconds)).tint(Brand.amber)
                HStack {
                    Spacer()
                    Button("Revert") { model.revertPendingMode() }.keyboardShortcut(.cancelAction)
                    Button("Keep") { model.keepPendingMode() }.keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(16)
        .frame(width: 380)
    }
}
