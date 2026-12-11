import SwiftUI

struct AchievementsView: View {
    @EnvironmentObject private var store: GameStore
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: onBack) {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                        Text("Menú").font(.system(size: 16, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.panel.color))
                }
                .buttonStyle(.plain)
                Spacer()
                Text("Logros")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(unlocked)/\(AchievementCatalog.all.count)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.amber.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.panel.color))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(AchievementCatalog.all) { item in
                        row(item)
                    }
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var unlocked: Int {
        AchievementCatalog.all.filter { store.hasAchievement($0) }.count
    }

    private func row(_ item: Achievement) -> some View {
        let done = store.hasAchievement(item)
        return HStack(spacing: 14) {
            Image(systemName: item.symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(done ? Theme.bg.color : Color.white.opacity(0.4))
                .frame(width: 46, height: 46)
                .background(Circle().fill(done ? Theme.amber.color : Theme.panelLight.color))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(done ? 1 : 0.7))
                Text(item.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.sign.shade(1.7).color)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.panel.color))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(done ? Theme.amber.color.opacity(0.5) : Color.white.opacity(0.08), lineWidth: 1))
    }
}
