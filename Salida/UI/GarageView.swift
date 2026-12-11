import SwiftUI

struct GarageView: View {
    @EnvironmentObject private var store: GameStore
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(CarCatalog.all) { car in
                        CarCard(car: car)
                    }
                }
                .padding(16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var header: some View {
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
            Text("Garaje")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Spacer()
            CoinPill(coins: store.data.coins)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct CarCard: View {
    @EnvironmentObject private var store: GameStore
    let car: CarSpec

    private var owned: Bool { store.owns(car) }
    private var selected: Bool { store.data.selected == car.id }

    var body: some View {
        HStack(spacing: 16) {
            preview
            VStack(alignment: .leading, spacing: 8) {
                Text(car.name)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(car.detail)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 5) {
                    StatBar(label: "Agilidad", value: car.handling / 1.5)
                    StatBar(label: "Resistencia", value: Double(car.lives) / 4)
                    StatBar(label: "Combos", value: car.comboBonus / 1.3)
                }

                action
                    .padding(.top, 2)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel.color))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? Theme.sign.shade(1.6).color : Color.white.opacity(0.08),
                              lineWidth: selected ? 2 : 1)
        )
    }

    @ViewBuilder
    private var preview: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.asphalt.color)
            if let image = TextureFactory.preview(for: car) {
                Image(decorative: image, scale: 3)
                    .resizable()
                    .scaledToFit()
                    .padding(10)
            }
        }
        .frame(width: 84, height: 150)
    }

    @ViewBuilder
    private var action: some View {
        if selected {
            PillButton(title: "Equipado", icon: "checkmark", style: .secondary, enabled: false) { }
        } else if owned {
            PillButton(title: "Equipar") { store.select(car) }
        } else {
            PillButton(
                title: "Comprar · \(car.price)",
                icon: "eurosign.circle.fill",
                style: .primary,
                enabled: store.data.coins >= car.price
            ) { store.buy(car) }
        }
    }
}
