import CoreGraphics

public enum Snapping {
    public static func snap(_ rect: CGRect, to others: [CGRect]) -> CGRect {
        guard !others.isEmpty else { return rect }
        var best = rect
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for other in others {
            let candidates = [
                CGPoint(x: other.maxX, y: clamp(rect.minY, other.minY - rect.height + 1, other.maxY - 1)),
                CGPoint(x: other.minX - rect.width, y: clamp(rect.minY, other.minY - rect.height + 1, other.maxY - 1)),
                CGPoint(x: clamp(rect.minX, other.minX - rect.width + 1, other.maxX - 1), y: other.maxY),
                CGPoint(x: clamp(rect.minX, other.minX - rect.width + 1, other.maxX - 1), y: other.minY - rect.height)
            ]
            for point in candidates {
                let candidate = CGRect(origin: CGPoint(x: point.x.rounded(), y: point.y.rounded()), size: rect.size)
                guard !others.contains(where: { $0.intersection(candidate).width > 0 && $0.intersection(candidate).height > 0 }) else { continue }
                let distance = hypot(candidate.minX - rect.minX, candidate.minY - rect.minY)
                if distance < bestDistance {
                    bestDistance = distance
                    best = candidate
                }
            }
        }
        return best
    }

    private static func clamp(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat { min(max(value, low), high) }
}
