import SwiftUI

/// The bead on the lock screen and at the camera: red while the translation
/// runs, grey when it stands still. Drawn without pictures, so that the
/// extension for the lock screen can use this file by itself.
struct InkLockBead: View {
    let running: Bool
    var size: CGFloat = 14

    private static let red = Color(red: 0xD8 / 255, green: 0x47 / 255, blue: 0x5A / 255)
    private static let grey = Color(red: 0x8F / 255, green: 0x88 / 255, blue: 0x82 / 255)

    var body: some View {
        Canvas { g, room in
            let r = min(room.width, room.height) / 2
            let middle = CGPoint(x: room.width / 2, y: room.height / 2)
            // Not quite round: drawn by hand.
            var bead = Path()
            for i in 0..<36 {
                let a = CGFloat(i) / 36 * 2 * .pi
                let e = r * (0.97 + 0.015 * sin(a * 2 + 1) + 0.015 * sin(a * 3 + 2.3))
                let point = CGPoint(x: middle.x + cos(a) * e, y: middle.y + sin(a) * e)
                if i == 0 { bead.move(to: point) } else { bead.addLine(to: point) }
            }
            bead.closeSubpath()
            g.fill(bead, with: .color(running ? Self.red : Self.grey))
            // A small light at the upper left.
            var light = Path()
            light.move(to: CGPoint(x: middle.x - r * 0.58, y: middle.y - r * 0.05))
            light.addQuadCurve(to: CGPoint(x: middle.x - r * 0.12, y: middle.y - r * 0.64),
                               control: CGPoint(x: middle.x - r * 0.56, y: middle.y - r * 0.5))
            g.stroke(light, with: .color(.black.opacity(0.75)), style: StrokeStyle(lineWidth: r * 0.2, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
