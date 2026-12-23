import SwiftUI

/// Arco de 270° que se vacía según gastas. El punto marca los días que faltan para cobrar.
struct MoneyArc: View {
    let money: Double
    let time: Double

    private let radius: CGFloat = 126
    private let line: CGFloat = 20

    var body: some View {
        ZStack {
            arc(1).stroke(Theme.heroTrack, style: StrokeStyle(lineWidth: line, lineCap: .round))
            if money > 0 {
                arc(money).stroke(Theme.mint, style: StrokeStyle(lineWidth: line, lineCap: .round))
            }
            Circle().fill(Theme.sun).stroke(Theme.hero, lineWidth: 4)
                .frame(width: 15, height: 15)
                .offset(offset(radius))
            Text("Hoy").font(.footnote.weight(.semibold)).foregroundStyle(Theme.sun)
                .offset(offset(radius + 30))
        }
        .frame(width: 2 * radius + line, height: 2 * radius + line)
        .animation(.smooth, value: money)
        .accessibilityHidden(true)
    }

    private func arc(_ end: Double) -> some Shape {
        Circle().trim(from: 0, to: 0.75 * end).rotation(.degrees(135)).size(width: 2 * radius, height: 2 * radius)
            .offset(x: line / 2, y: line / 2)
    }

    private func offset(_ distance: CGFloat) -> CGSize {
        let angle = Angle.degrees(135 + 270 * time).radians
        return CGSize(width: distance * cos(angle), height: distance * sin(angle))
    }
}
