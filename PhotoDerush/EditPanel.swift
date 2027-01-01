import DerushCore
import SwiftUI

/// Panneau de droite en mode retouche ou recadrage.
struct EditPanel: View {
    let viewer: Viewer
    let compact: Bool

    private var inset: CGFloat { compact ? 12 : 16 }
    private var cropping: Bool { viewer.cropDraft != nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            DR.separator.frame(height: 1)
            ScrollView {
                VStack(spacing: 0) {
                    if cropping { cropControls } else { toneControls }
                }
            }
            DR.separator.frame(height: 1)
            footer.padding(inset)
        }
        .font(DR.text(13))
        .foregroundStyle(DR.textPrimary)
        .tint(DR.textPrimary)
        .frame(width: compact ? 248 : 304)
        .background(DR.surface)
        .overlay(alignment: .leading) { DR.separator.frame(width: 1) }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(cropping ? "Recadrage" : "Retouche").font(DR.title(17))
            Spacer()
            if !cropping {
                Button {
                    viewer.perform(.crop)
                } label: {
                    Label("Recadrer", systemImage: "crop")
                }
                .buttonStyle(DRButton(radius: 6))
                .fixedSize()
                .help("Recadrer (\(viewer.shortcuts.label(.crop)))")
                Button {
                    viewer.perform(.edit)
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(DRButton(radius: 6))
                .help("Fermer (\(viewer.shortcuts.label(.edit)))")
                .accessibilityLabel("Fermer la retouche")
            }
        }
        .padding(.horizontal, inset)
        .frame(height: 52)
    }

    // MARK: Retouche

    @ViewBuilder private var toneControls: some View {
        section("Lumière") {
            slider("Exposition", \.exposure, -3...3) { String(format: "%+.2f IL", $0) }
            slider("Contraste", \.contrast)
            slider("Hautes lumières", \.highlights)
            slider("Ombres", \.shadows)
            slider("Blancs", \.whites)
            slider("Noirs", \.blacks)
        }
        section("Couleur") {
            slider("Température", \.temperature)
            slider("Teinte", \.tint)
            slider("Vibrance", \.vibrance)
            slider("Saturation", \.saturation)
            toggle("Noir et blanc", .blackAndWhite, viewer.adjustments.blackAndWhite) {
                viewer.perform(.blackAndWhite)
            }
        }
        section("Détail") {
            slider("Netteté", \.sharpness, 0...1)
        }
    }

    @ViewBuilder private var footer: some View {
        if cropping {
            VStack(spacing: 8) {
                button("Valider", "↩", kind: .primary) { viewer.commitCrop() }
                button("Annuler", "Échap") { viewer.cancelCrop() }
            }
        } else {
            HStack(spacing: 8) {
                footerButton("Copier") { viewer.perform(.copySettings) }
                footerButton("Coller") { viewer.perform(.pasteSettings) }
                    .disabled(viewer.clipboard == nil)
                footerButton("Zéro") { viewer.resetAdjustments() }
                    .disabled(viewer.adjustments.isNeutral)
                    .help("Retirer toute la retouche")
            }
        }
    }

    private func footerButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }
            .buttonStyle(DRButton(radius: 6))
    }

    // MARK: Recadrage

    @ViewBuilder private var cropControls: some View {
        section("Proportions") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Framing.Ratio.allCases, id: \.self) { ratio in
                    Button { viewer.setCropRatio(ratio) } label: {
                        Text(ratio.title).frame(maxWidth: .infinity)
                    }
                        .buttonStyle(DRButton(kind: viewer.cropRatio == ratio ? .primary : .regular))
                }
            }
            button("Portrait / paysage", "") { viewer.pivotCrop() }
                .disabled(viewer.cropRatio == .free || viewer.cropRatio == .square)
        }
        section("Redressement") {
            row("Angle", String(format: "%+.1f°", viewer.cropDraft?.straighten ?? 0)) {
                viewer.cropDraft?.straighten = 0
            }
            Slider(value: straighten, in: -15...15)
                .accessibilityLabel("Angle de redressement")
        }
        section("Cadre") {
            button("Pivoter de 90°", "") { viewer.rotateCrop() }
            button("Réinitialiser le cadre", "") { viewer.resetCrop() }
        }
    }

    private var straighten: Binding<Double> {
        Binding(
            get: { viewer.cropDraft?.straighten ?? 0 },
            set: { viewer.cropDraft?.straighten = ($0 * 10).rounded() / 10 })
    }

    // MARK: Éléments

    private func section(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).font(DR.text(11, .bold)).kerning(0.8)
                .foregroundStyle(DR.textTertiary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { DR.separator.frame(height: 1) }
    }

    /// Double-clic sur le nom ou la valeur : retour à zéro.
    private func row(_ title: String, _ value: String, reset: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(DR.textSecondary)
        }
        .contentShape(.rect)
        .onTapGesture(count: 2, perform: reset)
    }

    private func slider(
        _ title: String, _ path: WritableKeyPath<Adjustments, Double>,
        _ range: ClosedRange<Double> = -1...1,
        format: (Double) -> String = { String(format: "%+.0f", $0 * 100) }
    ) -> some View {
        let value = viewer.adjustments[keyPath: path]
        return VStack(spacing: 2) {
            row(title, value == 0 ? "0" : format(value)) { viewer.adjust { $0[keyPath: path] = 0 } }
            Slider(
                value: Binding(
                    get: { viewer.adjustments[keyPath: path] },
                    set: { new in viewer.adjust { $0[keyPath: path] = (new * 100).rounded() / 100 } }),
                in: range
            ) { editing in
                if editing { viewer.beginGesture() } else { viewer.endGesture() }
            }
            .accessibilityLabel(title)
        }
    }

    private func toggle(
        _ title: String, _ action: ShortcutAction, _ isOn: Bool, toggle: @escaping () -> Void
    ) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { _ in toggle() })) {
            HStack {
                Text(title)
                Spacer()
                Text(viewer.shortcuts.label(action)).foregroundStyle(DR.textTertiary)
            }
        }
        .toggleStyle(DRCheckbox())
    }

    private func button(
        _ title: String, _ key: String, kind: DRButton.Kind = .regular, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Text(key).font(DR.title(13))
            }
        }
        .buttonStyle(DRButton(kind: kind))
    }
}

private extension Framing.Ratio {
    var title: String {
        switch self {
        case .free: "Libre"
        case .original: "Original"
        case .square: "1 : 1"
        case .threeTwo: "3 : 2"
        case .fourFive: "4 : 5"
        case .sixteenNine: "16 : 9"
        }
    }
}
