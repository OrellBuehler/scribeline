import SwiftUI

struct Rule: Shape {
    var start: CGFloat = 0
    var end: CGFloat = 1

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(start, end) }
        set {
            start = newValue.first
            end = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + rect.width * start, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * end, y: rect.midY))
        }
    }
}

struct VerticalRule: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}

struct Tick: Shape {
    var position: CGFloat

    var animatableData: CGFloat {
        get { position }
        set { position = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let half = rect.height / 2
        let x = min(max(rect.minX + rect.width * position, rect.minX + half), rect.maxX - half)
        return Path { path in
            path.move(to: CGPoint(x: x - half, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + half, y: rect.minY))
        }
    }
}

extension StrokeStyle {
    static func scribe(isSolid: Bool, lineWidth: CGFloat = 2) -> StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: isSolid ? .round : .butt, dash: isSolid ? [] : [5, 4])
    }
}
