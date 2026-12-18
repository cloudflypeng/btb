import SwiftUI

/// 规格 §1.5 里 SF Symbols 没有的自绘图标。
/// 全部按 24×24 viewBox 画，颜色跟随 `.foregroundStyle`，线宽 1.8（按尺寸等比缩放）。

/// 小电视脸：「我的」底栏图标、未登录头像位、空状态。
struct BiliTvFace: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                RoundedRectangle(cornerRadius: 3.6 * s, style: .continuous)
                    .strokeBorder(lineWidth: 1.8 * s)
                    .frame(width: 16.8 * s, height: 12.6 * s)
                    .offset(y: 0.9 * s)
                Path { p in
                    // 两根天线
                    p.move(to: CGPoint(x: 8.4 * s, y: 3.4 * s))
                    p.addLine(to: CGPoint(x: 10.4 * s, y: 6.6 * s))
                    p.move(to: CGPoint(x: 15.6 * s, y: 3.4 * s))
                    p.addLine(to: CGPoint(x: 13.6 * s, y: 6.6 * s))
                    // 两只竖短线眼睛
                    p.move(to: CGPoint(x: 9.2 * s, y: 11.2 * s))
                    p.addLine(to: CGPoint(x: 9.2 * s, y: 13.8 * s))
                    p.move(to: CGPoint(x: 14.8 * s, y: 11.2 * s))
                    p.addLine(to: CGPoint(x: 14.8 * s, y: 13.8 * s))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 弹幕：带小尾的圆角气泡 + 两横线。
struct BiliDanmakuIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                RoundedRectangle(cornerRadius: 3 * s, style: .continuous)
                    .strokeBorder(lineWidth: 1.8 * s)
                    .frame(width: 18 * s, height: 12.4 * s)
                    .offset(y: -1.1 * s)
                Path { p in
                    // 小尾
                    p.move(to: CGPoint(x: 7.2 * s, y: 16.7 * s))
                    p.addLine(to: CGPoint(x: 7.2 * s, y: 20.4 * s))
                    p.addLine(to: CGPoint(x: 10.6 * s, y: 16.7 * s))
                    // 两横线
                    p.move(to: CGPoint(x: 7.6 * s, y: 10.2 * s))
                    p.addLine(to: CGPoint(x: 16.4 * s, y: 10.2 * s))
                    p.move(to: CGPoint(x: 7.6 * s, y: 13.0 * s))
                    p.addLine(to: CGPoint(x: 13.4 * s, y: 13.0 * s))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 投币：圆 + 「币」字（规格 §1.5；不要用 ¥）。
struct BiliCoinIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                Circle()
                    .strokeBorder(lineWidth: 1.8 * s)
                    .frame(width: 22.8 * s, height: 22.8 * s)
                Path { p in
                    // 币：顶部撇、横、巾
                    p.move(to: CGPoint(x: 13.6 * s, y: 5.4 * s))
                    p.addLine(to: CGPoint(x: 10.6 * s, y: 7.4 * s))
                    p.move(to: CGPoint(x: 7.6 * s, y: 8.6 * s))
                    p.addLine(to: CGPoint(x: 16.4 * s, y: 8.6 * s))
                    p.move(to: CGPoint(x: 8.6 * s, y: 11.2 * s))
                    p.addLine(to: CGPoint(x: 8.6 * s, y: 16.4 * s))
                    p.move(to: CGPoint(x: 8.6 * s, y: 11.2 * s))
                    p.addLine(to: CGPoint(x: 15.4 * s, y: 11.2 * s))
                    p.addLine(to: CGPoint(x: 15.4 * s, y: 16.4 * s))
                    p.move(to: CGPoint(x: 12 * s, y: 8.6 * s))
                    p.addLine(to: CGPoint(x: 12 * s, y: 18.6 * s))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.6 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 离线缓存：圆角文件夹 / 托盘 + ↓（全 App 同一枚，规格 §1.5）。
struct BiliOfflineIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 2.8 * s, y: 17.2 * s))
                    p.addLine(to: CGPoint(x: 2.8 * s, y: 8.4 * s))
                    p.addQuadCurve(to: CGPoint(x: 5.4 * s, y: 5.8 * s), control: CGPoint(x: 2.8 * s, y: 5.8 * s))
                    p.addLine(to: CGPoint(x: 8.0 * s, y: 5.8 * s))
                    p.addQuadCurve(to: CGPoint(x: 9.9 * s, y: 6.8 * s), control: CGPoint(x: 9.1 * s, y: 5.8 * s))
                    p.addLine(to: CGPoint(x: 10.5 * s, y: 7.6 * s))
                    p.addQuadCurve(to: CGPoint(x: 12.2 * s, y: 8.5 * s), control: CGPoint(x: 11.2 * s, y: 8.5 * s))
                    p.addLine(to: CGPoint(x: 18.6 * s, y: 8.5 * s))
                    p.addQuadCurve(to: CGPoint(x: 21.2 * s, y: 11.1 * s), control: CGPoint(x: 21.2 * s, y: 8.5 * s))
                    p.addLine(to: CGPoint(x: 21.2 * s, y: 17.2 * s))
                    p.addQuadCurve(to: CGPoint(x: 18.6 * s, y: 19.8 * s), control: CGPoint(x: 21.2 * s, y: 19.8 * s))
                    p.addLine(to: CGPoint(x: 5.4 * s, y: 19.8 * s))
                    p.addQuadCurve(to: CGPoint(x: 2.8 * s, y: 17.2 * s), control: CGPoint(x: 2.8 * s, y: 19.8 * s))
                    p.closeSubpath()
                    p.move(to: CGPoint(x: 12 * s, y: 11.4 * s))
                    p.addLine(to: CGPoint(x: 12 * s, y: 16.4 * s))
                    p.move(to: CGPoint(x: 9.5 * s, y: 13.9 * s))
                    p.addLine(to: CGPoint(x: 12 * s, y: 16.4 * s))
                    p.addLine(to: CGPoint(x: 14.5 * s, y: 13.9 * s))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 历史记录：逆时针圆弧 + 箭头 + 时针。
struct BiliHistoryIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            let c = CGPoint(x: 12 * s, y: 12.1 * s)
            let r = 8.7 * s
            ZStack {
                Path { p in
                    let start = 200.0
                    let end = -125.0
                    let steps = 56
                    for i in 0...steps {
                        let deg = start + (end - start) * Double(i) / Double(steps)
                        let a = deg * .pi / 180
                        let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    let a0 = start * .pi / 180
                    let tip = CGPoint(x: c.x + r * cos(a0), y: c.y + r * sin(a0))
                    let dir = CGVector(dx: sin(a0), dy: -cos(a0))
                    let len = 3.9 * s
                    for sign in [-1.0, 1.0] {
                        let ang = sign * 0.72
                        let bx = dir.dx * cos(ang) - dir.dy * sin(ang)
                        let by = dir.dx * sin(ang) + dir.dy * cos(ang)
                        p.move(to: tip)
                        p.addLine(to: CGPoint(x: tip.x - bx * len, y: tip.y - by * len))
                    }
                    p.move(to: CGPoint(x: c.x, y: c.y - 4.4 * s))
                    p.addLine(to: CGPoint(x: c.x, y: c.y))
                    p.addLine(to: CGPoint(x: c.x + 3.6 * s, y: c.y))
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 稍后再看：圆 + ▶ + 右上弧线箭头（「我的」四宫格用）。
struct BiliWatchLaterIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            let c = CGPoint(x: 11.5 * s, y: 12.5 * s)
            let r = 8.5 * s
            ZStack {
                Path { p in
                    let start = 302.0
                    let end = 625.0
                    let steps = 56
                    for i in 0...steps {
                        let deg = start + (end - start) * Double(i) / Double(steps)
                        let a = deg * .pi / 180
                        let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    let a0 = start * .pi / 180
                    let tip = CGPoint(x: c.x + r * cos(a0), y: c.y + r * sin(a0))
                    let dir = CGVector(dx: -sin(a0), dy: cos(a0))
                    let len = 3.8 * s
                    for sign in [-1.0, 1.0] {
                        let ang = sign * 0.68
                        let bx = dir.dx * cos(ang) - dir.dy * sin(ang)
                        let by = dir.dx * sin(ang) + dir.dy * cos(ang)
                        p.move(to: tip)
                        p.addLine(to: CGPoint(x: tip.x - bx * len, y: tip.y - by * len))
                    }
                    p.move(to: CGPoint(x: 9.9 * s, y: 9.2 * s))
                    p.addLine(to: CGPoint(x: 9.9 * s, y: 15.8 * s))
                    p.addLine(to: CGPoint(x: 15.2 * s, y: 12.5 * s))
                    p.closeSubpath()
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 分享：弯箭头，线重与赞 / 藏一致（规格 §1.5）。
struct BiliShareIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: 2.2 * s, y: 21.6 * s))
                    p.addCurve(to: CGPoint(x: 13.4 * s, y: 8.6 * s),
                               control1: CGPoint(x: 2.2 * s, y: 13.4 * s),
                               control2: CGPoint(x: 6.4 * s, y: 8.6 * s))
                    p.addLine(to: CGPoint(x: 13.4 * s, y: 3.2 * s))
                    p.addLine(to: CGPoint(x: 22.4 * s, y: 11.8 * s))
                    p.addLine(to: CGPoint(x: 13.4 * s, y: 20.4 * s))
                    p.addLine(to: CGPoint(x: 13.4 * s, y: 15.2 * s))
                    p.addCurve(to: CGPoint(x: 2.2 * s, y: 21.6 * s),
                               control1: CGPoint(x: 8.8 * s, y: 15.2 * s),
                               control2: CGPoint(x: 4.8 * s, y: 17.2 * s))
                    p.closeSubpath()
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 设置：六边形 + 内圆。
struct BiliHexGearIcon: View {
    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 24
            ZStack {
                Path { p in
                    let c = CGPoint(x: 12 * s, y: 12 * s)
                    let r = 10 * s
                    for i in 0..<6 {
                        let a = Double(i) * .pi / 3
                        let pt = CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
                        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                    }
                    p.closeSubpath()
                }
                .stroke(style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
                Circle()
                    .strokeBorder(lineWidth: 1.8 * s)
                    .frame(width: 7.2 * s, height: 7.2 * s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// 竖排 3 点（07 页头、卡片头 ⋮）：点径 3.3、总高 15（墨迹与原图 3.3×15.0 一致）。
struct BiliVerticalDots: View {
    var body: some View {
        VStack(spacing: 2.55) {
            Circle().frame(width: 3.3, height: 3.3)
            Circle().frame(width: 3.3, height: 3.3)
            Circle().frame(width: 3.3, height: 3.3)
        }
    }
}

/// 播放进度条头部的小电视抓手：14×10，白底粉边圆角 3。
struct BiliTvHandle: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(Color.white)
            .frame(width: 14, height: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(Bili.pink, lineWidth: 1.5)
            )
    }
}
