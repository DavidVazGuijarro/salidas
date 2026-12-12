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
                    PaintSection()
                    PlateSection()
                    UpgradeSection()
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
    /// El coche equipado se muestra con su pintura.
    private var shown: CarSpec { selected ? store.selectedCar : car }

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
                    StatBar(label: "Agilidad", value: min(1, car.handling / 1.6))
                    StatBar(label: "Resistencia", value: min(1, Double(car.lives) / 6))
                    StatBar(label: "Combos", value: min(1, car.comboBonus / 1.4))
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
            if let image = TextureFactory.preview(for: shown) {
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


private struct PaintSection: View {
    @EnvironmentObject private var store: GameStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pinturas")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("Valen para cualquier coche.")
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.65))

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 12)], spacing: 12) {
                ForEach(PaintCatalog.all) { paint in
                    swatch(paint)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel.color))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }

    private func swatch(_ paint: Paint) -> some View {
        let owned = store.ownsPaint(paint)
        let selected = (store.data.paint ?? "original") == paint.id
        let affordable = store.data.coins >= paint.price
        return Button {
            if owned {
                store.selectPaint(paint)
            } else {
                store.buyPaint(paint)
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(paint.body?.color ?? Color.gray.opacity(0.35))
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(selected ? Color.white : Color.white.opacity(0.2),
                                                       lineWidth: selected ? 3 : 1))
                    if paint.body == nil {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    if !owned {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 2)
                    }
                }
                Text(owned ? paint.name : "\(paint.price)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(owned || affordable ? 0.9 : 0.4))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .opacity(owned || affordable ? 1 : 0.6)
    }
}

private struct UpgradeSection: View {
    @EnvironmentObject private var store: GameStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mejoras")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)

            ForEach(UpgradeKind.allCases) { kind in
                row(kind)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel.color))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
    }

    private func row(_ kind: UpgradeKind) -> some View {
        let level = store.level(kind)
        let maxed = level >= kind.maxLevel
        let price = kind.price(at: level)
        return HStack(spacing: 12) {
            Image(systemName: kind.symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Theme.amber.color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(kind.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Text(kind.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                HStack(spacing: 4) {
                    ForEach(0..<kind.maxLevel, id: \.self) { index in
                        Capsule()
                            .fill(index < level ? Theme.amber.color : Color.white.opacity(0.15))
                            .frame(width: 22, height: 5)
                    }
                }
            }
            Spacer()
            if maxed {
                Text("Máximo")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                Button {
                    store.buyUpgrade(kind)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "eurosign.circle.fill")
                        Text("\(price)")
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.bg.color)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.amber.color))
                }
                .buttonStyle(.plain)
                .opacity(store.data.coins >= price ? 1 : 0.4)
            }
        }
    }
}


private struct PlateSection: View {
    @EnvironmentObject private var store: GameStore
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Matrícula")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("Aparece en la parte trasera de tu coche en la vista 3D. Hasta 8 caracteres.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.65))
            HStack(spacing: 12) {
                TextField("SALIDA", text: $text)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .heavy, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.black)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(red: 0.1, green: 0.3, blue: 0.7), lineWidth: 2))
                    .frame(maxWidth: 220)
                    #if os(iOS)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    #endif
                    .onChange(of: text) { _, value in
                        store.setPlate(value)
                        let clean = store.data.plate ?? ""
                        if clean != value { text = clean }
                    }
                Spacer()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel.color))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .onAppear { text = store.data.plate ?? "" }
    }
}
