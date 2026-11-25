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
                        Text("Keep this resolution?").font(.headline)
                        Text("\(pending.displayName) is now \(pending.applied.resolutionLabel). Reverting to \(pending.previous.resolutionLabel) in \(pending.secondsLeft) s.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                ProgressView(value: Double(pending.secondsLeft), total: 15).tint(Brand.amber)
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
