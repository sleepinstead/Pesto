import AppKit

/// The icons down Settings' left side, drawn as Dia's are: 1 pt outlines about 15 pt across.
@MainActor
enum SettingsSectionIcon {
    nonisolated static let side: CGFloat = 22
    private static var made: [SettingsPage: NSImage] = [:]

    /// The icon of the section `page` is in, to be tinted.
    static func image(_ page: SettingsPage) -> NSImage {
        let section = page.section
        if let image = made[section] { return image }
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            NSColor.black.set()
            let art = Art()
            draw(section, art)
            return true
        }
        image.isTemplate = true
        made[section] = image
        return image
    }

    private static func draw(_ page: SettingsPage, _ a: Art) {
        switch page {
        case .tabs:
            a.box(-7.25, -6.65, 14.5, 13.3, 3)
            a.line([(-2.4, -6.65), (-2.4, -2.9), (7.25, -2.9)])
            a.line([(2.5, -6.65), (2.5, -2.9)])
        case .toolbar:
            a.box(-7.25, -6.15, 14.5, 12.3, 3)
            a.line([(-7.25, -1.7), (7.25, -1.7)])
            a.dot(-4.4, -3.9, 0.75)
            a.line([(-1.6, -3.9), (4.4, -3.9)])
        case .sidebar:
            a.box(-7.25, -6.15, 14.5, 12.3, 3)
            a.line([(-2, -6.15), (-2, 6.15)])
            a.line([(-5.1, -3), (-4.1, -3)])
            a.line([(-5.1, -0.6), (-4.1, -0.6)])
        case .privacy:
            let p = NSBezierPath()
            p.move(to: a.at(0, -7.3))
            p.curve(to: a.at(6.6, -5.1), controlPoint1: a.at(2.1, -6.3), controlPoint2: a.at(4.4, -5.5))
            p.line(to: a.at(6.6, 0.9))
            p.curve(to: a.at(0, 7.3), controlPoint1: a.at(6.6, 4.4), controlPoint2: a.at(3.4, 6.2))
            p.curve(to: a.at(-6.6, 0.9), controlPoint1: a.at(-3.4, 6.2), controlPoint2: a.at(-6.6, 4.4))
            p.line(to: a.at(-6.6, -5.1))
            p.curve(to: a.at(0, -7.3), controlPoint1: a.at(-4.4, -5.5), controlPoint2: a.at(-2.1, -6.3))
            p.close()
            a.stroke(p)
            a.line([(0, -7.3), (0, 7.3)])
        case .profiles:
            a.ring(-1.4, -4, 2.35)
            let front = NSBezierPath()
            front.move(to: a.at(-6.6, 4.4))
            front.curve(to: a.at(-1.35, 0.95), controlPoint1: a.at(-6.6, 2.3), controlPoint2: a.at(-4.2, 0.95))
            front.curve(to: a.at(3.9, 4.4), controlPoint1: a.at(1.5, 0.95), controlPoint2: a.at(3.9, 2.3))
            front.curve(to: a.at(-1.35, 6.6), controlPoint1: a.at(3.9, 6), controlPoint2: a.at(2, 6.6))
            front.curve(to: a.at(-6.6, 4.4), controlPoint1: a.at(-4.7, 6.6), controlPoint2: a.at(-6.6, 6))
            a.stroke(front)
            let head = NSBezierPath()
            head.appendArc(withCenter: a.at(2.6, -4), radius: 2.35, startAngle: -75, endAngle: 80)
            a.stroke(head)
            let back = NSBezierPath()
            back.move(to: a.at(4.1, 1.2))
            back.curve(to: a.at(7.7, 4.4), controlPoint1: a.at(6.3, 1.5), controlPoint2: a.at(7.7, 2.8))
            back.curve(to: a.at(5.4, 6.4), controlPoint1: a.at(7.7, 5.6), controlPoint2: a.at(6.8, 6.2))
            a.stroke(back)
        case .extensions:
            let p = NSBezierPath()
            p.move(to: a.at(-1.2, -4.6))
            p.line(to: a.at(-4.9, -4.6))
            p.appendArc(withCenter: a.at(-4.9, -2.6), radius: 2, startAngle: 270, endAngle: 180, clockwise: true)
            p.line(to: a.at(-6.9, 4.9))
            p.appendArc(withCenter: a.at(-4.9, 4.9), radius: 2, startAngle: 180, endAngle: 90, clockwise: true)
            p.line(to: a.at(2.5, 6.9))
            p.appendArc(withCenter: a.at(2.5, 4.9), radius: 2, startAngle: 90, endAngle: 0, clockwise: true)
            p.line(to: a.at(4.5, 1.15))
            p.line(to: a.at(-1.2, 1.15))
            p.close()
            a.stroke(p)
            a.line([(-6.9, 1.15), (-1.2, 1.15), (-1.2, 6.9)])
            let loose = NSBezierPath()
            loose.move(to: a.at(1.9, -7.6))
            loose.line(to: a.at(5.6, -7.6))
            loose.appendArc(withCenter: a.at(5.6, -5.6), radius: 2, startAngle: 270, endAngle: 0)
            loose.line(to: a.at(7.6, -1.9))
            loose.line(to: a.at(1.9, -1.9))
            loose.close()
            a.stroke(loose)
        case .shortcuts:
            a.box(-7.65, -5.5, 15.3, 11, 2.3)
            for x in [-2.8, 0, 2.8] { a.dot(x, -2.3, 0.75) }
            for x in [-4.2, -1.4, 1.4, 4.2] { a.dot(x, -0.2, 0.75) }
            a.line([(-2.4, 2.4), (2.4, 2.4)])
        case .advanced:
            let behind = a.gear(3.9, -3.2, outer: 4.9, inner: 3.7, teeth: 8)
            NSGraphicsContext.saveGraphicsState()
            let clip = NSBezierPath(rect: NSRect(x: 0, y: 0, width: side, height: side))
            clip.append(NSBezierPath(ovalIn: NSRect(x: a.at(-1, 1.6).x - 7.3, y: a.at(-1, 1.6).y - 7.3, width: 14.6, height: 14.6)))
            clip.windingRule = .evenOdd
            clip.addClip()
            a.stroke(behind)
            NSGraphicsContext.restoreGraphicsState()
            a.stroke(a.gear(-1, 1.6, outer: 6.4, inner: 5, teeth: 10))
            a.dot(-1, 1.6, 1.6)
        default:
            a.stroke(a.gear(0, 0, outer: 7.5, inner: 6, teeth: 8))
            a.ring(0, 0, 2.4)
        }
    }

    /// Outlines around the middle of the icon.
    private struct Art {
        func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: SettingsSectionIcon.side / 2 + x, y: SettingsSectionIcon.side / 2 + y) }
        func stroke(_ p: NSBezierPath) {
            p.lineWidth = 1
            p.lineCapStyle = .round
            p.lineJoinStyle = .round
            p.stroke()
        }
        func line(_ points: [(CGFloat, CGFloat)]) {
            let p = NSBezierPath()
            for (i, q) in points.enumerated() { if i == 0 { p.move(to: at(q.0, q.1)) } else { p.line(to: at(q.0, q.1)) } }
            stroke(p)
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            stroke(NSBezierPath(roundedRect: NSRect(origin: at(x, y), size: NSSize(width: w, height: h)), xRadius: r, yRadius: r))
        }
        func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath {
            NSBezierPath(ovalIn: NSRect(x: at(x, y).x - r, y: at(x, y).y - r, width: 2 * r, height: 2 * r))
        }
        func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { stroke(circle(x, y, r)) }
        func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { circle(x, y, r).fill() }
        /// A cog with soft teeth, one of them straight up.
        func gear(_ x: CGFloat, _ y: CGFloat, outer: CGFloat, inner: CGFloat, teeth: Int) -> NSBezierPath {
            let p = NSBezierPath(), c = at(x, y), steps = 360
            for i in 0..<steps {
                let t = 2 * CGFloat.pi * CGFloat(i) / CGFloat(steps)
                let r = (outer + inner) / 2 + (outer - inner) / 2 * tanh(2.6 * cos(CGFloat(teeth) * t)) / tanh(2.6)
                let q = NSPoint(x: c.x + r * sin(t), y: c.y - r * cos(t))
                if i == 0 { p.move(to: q) } else { p.line(to: q) }
            }
            p.close()
            return p
        }
    }
}
