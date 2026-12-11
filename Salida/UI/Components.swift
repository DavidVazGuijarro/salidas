import SwiftUI

// MARK: - Fondo animado de carretera (menús)

struct RoadBackdrop: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let full = CGRect(origin: .zero, size: size)
                ctx.fill(Path(full), with: .color(Theme.grass.color))

                let laneW = min(size.width / 5.4, 96)
                let left = (size.width - laneW * 4) / 2
                ctx.fill(Path(CGRect(x: left, y: 0, width: laneW * 4, height: size.height)),
                         with: .color(Theme.asphalt.color))

                let period = laneW * 1.4
                let dash = laneW * 0.55
                let offset = CGFloat((t * 240).truncatingRemainder(dividingBy: Double(period)))
                for sep in 1...3 {
                    var y = -period + offset
                    while y < size.height {
                        let rect = CGRect(x: left + laneW * CGFloat(sep) - 1.5, y: y, width: 3, height: dash)
                        ctx.fill(Path(rect), with: .color(.white.opacity(0.7)))
                        y += period
                    }
                }
                for x in [left - 2, left + laneW * 4 - 2] {
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 4, height: size.height)),
                             with: .color(.white.opacity(0.85)))
                }

                ctx.fill(Path(full), with: .linearGradient(
                    Gradient(colors: [.black.opacity(0.80), .black.opacity(0.45), .black.opacity(0.82)]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                ))
            }
        }
    }
}

// MARK: - Botones y piezas

struct MenuButton: View {
    let title: String
    let subtitle: String
    let icon: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .bold))
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    Text(subtitle)
                        .font(.system(size: 13, weight: .medium))
                        .opacity(0.72)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .opacity(0.5)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(primary ? Theme.sign.color : Theme.panel.color)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(.white.opacity(primary ? 0.35 : 0.10), lineWidth: primary ? 2 : 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct PillButton: View {
    let title: String
    var icon: String?
    var style: Style = .primary
    var enabled = true
    let action: () -> Void

    enum Style { case primary, secondary, danger }

    private var fill: Color {
        switch style {
        case .primary: return Theme.sign.color
        case .secondary: return Theme.panelLight.color
        case .danger: return Theme.danger.color
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 15, weight: .bold))
                }
                Text(title).font(.system(size: 16, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct IconToggle: View {
    let onIcon: String
    let offIcon: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? onIcon : offIcon)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.45))
                .frame(width: 46, height: 46)
                .background(Circle().fill(Theme.panel.color))
                .overlay(Circle().strokeBorder(.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct StatBar: View {
    let label: String
    let value: Double

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 74, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.10))
                    Capsule()
                        .fill(Theme.sign.shade(1.5).color)
                        .frame(width: geo.size.width * max(0.05, min(1, value)))
                }
            }
            .frame(height: 6)
        }
    }
}

struct CoinPill: View {
    let coins: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "eurosign.circle.fill")
                .foregroundStyle(Theme.amber.color)
            Text("\(coins)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.panel.color))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
    }
}

/// Cartel verde estilo señal de autopista.
struct SignBanner: View {
    let text: String
    let kind: BannerKind

    private var fill: Color {
        switch kind {
        case .info: return Theme.sign.color
        case .good: return Theme.sign.shade(1.15).color
        case .bad: return Theme.danger.color
        }
    }

    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                    .padding(2)
            )
            .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
    }
}
