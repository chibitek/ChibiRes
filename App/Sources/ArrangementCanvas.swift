import ChibiResCore
import SwiftUI

struct ArrangementCanvas: View {
    @Environment(AppModel.self) private var model
    @State private var dragging: CGDirectDisplayID?
    @State private var translation: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let active = model.displays.filter { $0.isActive && !$0.isMirrored }
            let layout = Layout(displays: active, size: proxy.size)
            ZStack(alignment: .topLeading) {
                GridBackground().opacity(0.6)
                ForEach(active) { display in
                    let rect = layout.rect(for: display)
                    let isDragging = dragging == display.id
                    DisplayTile(display: display, selected: model.selectedDisplayID == display.id, mirrors: model.displays.filter { $0.mirrorOf == display.id })
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX + (isDragging ? translation.width : 0), y: rect.minY + (isDragging ? translation.height : 0))
                        .zIndex(isDragging ? 1 : 0)
                        .onTapGesture { model.selectedDisplayID = display.id }
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .onChanged { value in
                                    dragging = display.id
                                    translation = value.translation
                                }
                                .onEnded { value in
                                    commit(display: display, translation: value.translation, layout: layout, displays: active)
                                    dragging = nil
                                    translation = .zero
                                }
                        )
                }
            }
        }
        .padding(12)
    }

    private func commit(display: Display, translation: CGSize, layout: Layout, displays: [Display]) {
        let moved = display.bounds.offsetBy(dx: translation.width / layout.scale, dy: translation.height / layout.scale)
        let others = displays.filter { $0.id != display.id }.map(\.bounds)
        let snapped = Snapping.snap(moved, to: others)
        guard snapped.origin != display.bounds.origin else { return }
        var origins = Dictionary(uniqueKeysWithValues: displays.map { ($0.id, $0.bounds.origin) })
        origins[display.id] = snapped.origin
        if display.isMain {
            let shift = snapped.origin
            origins = origins.mapValues { CGPoint(x: $0.x - shift.x, y: $0.y - shift.y) }
        }
        model.arrange(origins)
    }

    struct Layout {
        let scale: CGFloat
        let offset: CGPoint
        let union: CGRect

        init(displays: [Display], size: CGSize) {
            let union = displays.map(\.bounds).reduce(CGRect.null) { $0.union($1) }
            self.union = union.isNull ? CGRect(x: 0, y: 0, width: 1, height: 1) : union
            let padding: CGFloat = 0.72
            scale = min(size.width / self.union.width, size.height / self.union.height) * padding
            offset = CGPoint(x: (size.width - self.union.width * scale) / 2, y: (size.height - self.union.height * scale) / 2)
        }

        func rect(for display: Display) -> CGRect {
            CGRect(x: offset.x + (display.bounds.minX - union.minX) * scale, y: offset.y + (display.bounds.minY - union.minY) * scale, width: display.bounds.width * scale, height: display.bounds.height * scale)
        }
    }
}

private struct DisplayTile: View {
    var display: Display
    var selected: Bool
    var mirrors: [Display]

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? AnyShapeStyle(Brand.accentGradient) : AnyShapeStyle(Brand.card))
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(selected ? Color.white.opacity(0.35) : Brand.cardBorder, lineWidth: 1.5)
            if display.isMain {
                UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
                    .fill(selected ? Color.white.opacity(0.85) : Brand.deepTeal.opacity(0.85))
                    .frame(height: 7)
                    .padding(1.5)
            }
            VStack(spacing: 4) {
                Spacer(minLength: 0)
                Image(systemName: display.isBuiltin ? "laptopcomputer" : "display")
                    .font(.system(size: 18, weight: .medium))
                Text(display.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                if let mode = display.currentMode {
                    Text(mode.resolutionLabel).font(.system(size: 11, weight: .medium)).monospacedDigit()
                    HStack(spacing: 4) {
                        if mode.isHiDPI { Badge(text: "HiDPI", color: selected ? .white : Brand.brightTeal) }
                        Badge(text: mode.refreshLabel, color: selected ? .white : Brand.secondaryText)
                        if display.rotation != 0 { Badge(text: "\(Int(display.rotation))°", color: selected ? .white : Brand.amber) }
                    }
                }
                if !mirrors.isEmpty {
                    Text("Mirrored on \(mirrors.map(\.name).joined(separator: ", "))").font(.system(size: 9)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.white : Brand.deepTeal)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(6)
        }
        .shadow(color: .black.opacity(selected ? 0.22 : 0.08), radius: selected ? 10 : 4, y: 3)
        .contentShape(Rectangle())
    }
}

private struct GridBackground: View {
    var body: some View {
        Canvas { context, size in
            let spacing: CGFloat = 18
            var path = Path()
            stride(from: 0, through: size.width, by: spacing).forEach { x in
                stride(from: 0, through: size.height, by: spacing).forEach { y in
                    path.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                }
            }
            context.fill(path, with: .color(Brand.cardBorder))
        }
    }
}
