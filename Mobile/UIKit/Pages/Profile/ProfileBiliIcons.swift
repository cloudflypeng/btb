import UIKit

/// 自绘 B 站图标（24×24 viewBox，线宽 1.8，round cap/join），与旧 SwiftUI `BiliIcons.swift`
/// 里的 `BiliTvFace` / `BiliOfflineIcon` / `BiliHistoryIcon` / `BiliWatchLaterIcon` /
/// `BiliHexGearIcon` 保持同一套路径。
final class ProfileIconView: UIView {

    enum Kind {
        case tvFace
        case offline
        case history
        case watchLater
        case hexGear
    }

    private let kind: Kind

    init(kind: Kind) {
        self.kind = kind
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        let side = min(bounds.width, bounds.height)
        guard side > 0, let context = UIGraphicsGetCurrentContext() else { return }
        let s = side / 24
        let ox = (bounds.width - side) / 2
        let oy = (bounds.height - side) / 2

        context.saveGState()
        context.translateBy(x: ox, y: oy)
        context.scaleBy(x: s, y: s)
        tintColor.setStroke()

        func stroke(_ path: UIBezierPath) {
            path.lineWidth = 1.8
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }

        switch kind {
        case .tvFace:
            let body = UIBezierPath(
                roundedRect: CGRect(x: 3.6, y: 6.6, width: 16.8, height: 12.6),
                cornerRadius: 3.6
            )
            stroke(body)
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 8.4, y: 3.4))
            p.addLine(to: CGPoint(x: 10.4, y: 6.6))
            p.move(to: CGPoint(x: 15.6, y: 3.4))
            p.addLine(to: CGPoint(x: 13.6, y: 6.6))
            p.move(to: CGPoint(x: 9.2, y: 11.2))
            p.addLine(to: CGPoint(x: 9.2, y: 13.8))
            p.move(to: CGPoint(x: 14.8, y: 11.2))
            p.addLine(to: CGPoint(x: 14.8, y: 13.8))
            stroke(p)

        case .offline:
            let p = UIBezierPath()
            p.move(to: CGPoint(x: 2.8, y: 17.2))
            p.addLine(to: CGPoint(x: 2.8, y: 8.4))
            p.addQuadCurve(to: CGPoint(x: 5.4, y: 5.8), controlPoint: CGPoint(x: 2.8, y: 5.8))
            p.addLine(to: CGPoint(x: 8.0, y: 5.8))
            p.addQuadCurve(to: CGPoint(x: 9.9, y: 6.8), controlPoint: CGPoint(x: 9.1, y: 5.8))
            p.addLine(to: CGPoint(x: 10.5, y: 7.6))
            p.addQuadCurve(to: CGPoint(x: 12.2, y: 8.5), controlPoint: CGPoint(x: 11.2, y: 8.5))
            p.addLine(to: CGPoint(x: 18.6, y: 8.5))
            p.addQuadCurve(to: CGPoint(x: 21.2, y: 11.1), controlPoint: CGPoint(x: 21.2, y: 8.5))
            p.addLine(to: CGPoint(x: 21.2, y: 17.2))
            p.addQuadCurve(to: CGPoint(x: 18.6, y: 19.8), controlPoint: CGPoint(x: 21.2, y: 19.8))
            p.addLine(to: CGPoint(x: 5.4, y: 19.8))
            p.addQuadCurve(to: CGPoint(x: 2.8, y: 17.2), controlPoint: CGPoint(x: 2.8, y: 19.8))
            p.close()
            p.move(to: CGPoint(x: 12, y: 11.4))
            p.addLine(to: CGPoint(x: 12, y: 16.4))
            p.move(to: CGPoint(x: 9.5, y: 13.9))
            p.addLine(to: CGPoint(x: 12, y: 16.4))
            p.addLine(to: CGPoint(x: 14.5, y: 13.9))
            stroke(p)

        case .history:
            let center = CGPoint(x: 12, y: 12.1)
            let radius: CGFloat = 8.7
            let start: CGFloat = 200
            let end: CGFloat = -125
            let steps = 56
            let p = UIBezierPath()
            for i in 0...steps {
                let deg = start + (end - start) * CGFloat(i) / CGFloat(steps)
                let a = deg * .pi / 180
                let pt = CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            let a0 = start * .pi / 180
            let tip = CGPoint(x: center.x + radius * cos(a0), y: center.y + radius * sin(a0))
            let dir = CGVector(dx: sin(a0), dy: -cos(a0))
            let len: CGFloat = 3.9
            for sign in [-1.0, 1.0] as [CGFloat] {
                let ang = sign * 0.72
                let bx = dir.dx * cos(ang) - dir.dy * sin(ang)
                let by = dir.dx * sin(ang) + dir.dy * cos(ang)
                p.move(to: tip)
                p.addLine(to: CGPoint(x: tip.x - bx * len, y: tip.y - by * len))
            }
            p.move(to: CGPoint(x: center.x, y: center.y - 4.4))
            p.addLine(to: CGPoint(x: center.x, y: center.y))
            p.addLine(to: CGPoint(x: center.x + 3.6, y: center.y))
            stroke(p)

        case .watchLater:
            let center = CGPoint(x: 11.5, y: 12.5)
            let radius: CGFloat = 8.5
            let start: CGFloat = 302
            let end: CGFloat = 625
            let steps = 56
            let p = UIBezierPath()
            for i in 0...steps {
                let deg = start + (end - start) * CGFloat(i) / CGFloat(steps)
                let a = deg * .pi / 180
                let pt = CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            let a0 = start * .pi / 180
            let tip = CGPoint(x: center.x + radius * cos(a0), y: center.y + radius * sin(a0))
            let dir = CGVector(dx: -sin(a0), dy: cos(a0))
            let len: CGFloat = 3.8
            for sign in [-1.0, 1.0] as [CGFloat] {
                let ang = sign * 0.68
                let bx = dir.dx * cos(ang) - dir.dy * sin(ang)
                let by = dir.dx * sin(ang) + dir.dy * cos(ang)
                p.move(to: tip)
                p.addLine(to: CGPoint(x: tip.x - bx * len, y: tip.y - by * len))
            }
            p.move(to: CGPoint(x: 9.9, y: 9.2))
            p.addLine(to: CGPoint(x: 9.9, y: 15.8))
            p.addLine(to: CGPoint(x: 15.2, y: 12.5))
            p.close()
            stroke(p)

        case .hexGear:
            let center = CGPoint(x: 12, y: 12)
            let radius: CGFloat = 10
            let p = UIBezierPath()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                let pt = CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.close()
            stroke(p)
            let innerRadius: CGFloat = 2.7
            let circle = UIBezierPath(
                ovalIn: CGRect(
                    x: center.x - innerRadius,
                    y: center.y - innerRadius,
                    width: innerRadius * 2,
                    height: innerRadius * 2
                )
            )
            stroke(circle)
        }

        context.restoreGState()
    }
}
