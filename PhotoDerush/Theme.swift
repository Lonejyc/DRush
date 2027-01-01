import DerushCore
import SwiftUI

/// Tokens de la maquette DRush.
enum DR {
    static let bg = Color(hex: 0x121212)
    static let surface = Color(hex: 0x1B1B1B)
    static let surfaceRaised = Color(hex: 0x242424)
    static let track = Color(hex: 0x2E2E2E)
    static let separator = Color(hex: 0x333333)
    static let borderControl = Color(hex: 0x3D3D3D)
    static let borderStrong = Color(hex: 0x6E6E6E)
    static let textPrimary = Color(hex: 0xF2F2F2)
    static let textSecondary = Color(hex: 0xB8B8B8)
    static let textTertiary = Color(hex: 0xA3A3A3)
    static let textDisabled = Color(hex: 0x8F8F8F)
    static let onAccent = Color(hex: 0x141414)
    static let delete = Color(hex: 0xFF6A55)
    static let errorFill = Color(hex: 0x2E1915)

    static func title(_ size: CGFloat) -> Font { .custom("Space Grotesk", size: size).weight(.bold) }
    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Inter", size: size).weight(weight)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

extension Decision {
    var color: Color {
        switch self {
        case .keepJPG: Color(hex: 0x6CC4FF)
        case .keepJPGAndRAF: Color(hex: 0xFFB52E)
        case .delete: DR.delete
        }
    }

    var fill: Color {
        switch self {
        case .keepJPG: Color(hex: 0x1B3040)
        case .keepJPGAndRAF: Color(hex: 0x3A2D17)
        case .delete: Color(hex: 0x3A1F1B)
        }
    }

    var action: ShortcutAction {
        switch self {
        case .keepJPG: .keepJPG
        case .keepJPGAndRAF: .keepJPGAndRAF
        case .delete: .delete
        }
    }
}

extension Adjustments {
    /// Retouchée au-delà du seul noir et blanc.
    var isRetouched: Bool {
        var other = self
        other.blackAndWhite = false
        return !other.isNeutral
    }
}

/// Marques de décision : un carré (un fichier), deux carrés empilés, ou une croix.
struct DecisionMark: View {
    let decision: Decision
    var size: CGFloat = 14
    var color: Color?

    var body: some View {
        let color = color ?? decision.color
        ZStack(alignment: .topLeading) {
            switch decision {
            case .keepJPG:
                RoundedRectangle(cornerRadius: size * 0.2).fill(color)
            case .keepJPGAndRAF:
                RoundedRectangle(cornerRadius: size * 0.16).stroke(color, lineWidth: size * 0.14)
                    .frame(width: size * 0.66, height: size * 0.66)
                    .offset(x: size * 0.31, y: size * 0.03)
                RoundedRectangle(cornerRadius: size * 0.16).fill(color)
                    .frame(width: size * 0.72, height: size * 0.72)
                    .offset(y: size * 0.28)
            case .delete:
                Image(systemName: "xmark").font(.system(size: size, weight: .heavy))
                    .foregroundStyle(color)
                    .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
    }
}

/// La touche « avance rapide » et le nom.
struct Logo: View {
    var height: CGFloat = 46

    var body: some View {
        HStack(spacing: height * 0.28) {
            ZStack {
                RoundedRectangle(cornerRadius: height * 0.24).fill(DR.borderStrong)
                    .offset(y: height * 0.1)
                RoundedRectangle(cornerRadius: height * 0.24).fill(DR.textPrimary)
                Chevrons().stroke(DR.onAccent, style: StrokeStyle(lineWidth: height * 0.12))
                    .frame(width: height * 0.54, height: height * 0.42)
            }
            .frame(width: height, height: height)
            Text("DRush").font(DR.title(height * 0.92)).foregroundStyle(DR.textPrimary)
        }
        .accessibilityElement()
        .accessibilityLabel("DRush")
    }

    private struct Chevrons: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            for x in [rect.minX, rect.midX] {
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x + rect.width * 0.42, y: rect.midY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            return path
        }
    }
}

struct Tag: View {
    let text: String

    var body: some View {
        Text(text).font(DR.text(11, .bold)).foregroundStyle(DR.textPrimary)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(DR.track, in: .rect(cornerRadius: 4))
    }
}

/// Bouton de la maquette : au repos, principal (clair) ou destructif.
struct DRButton: ButtonStyle {
    enum Kind { case regular, primary, destructiveOutline, destructive }
    var kind = Kind.regular
    var radius: CGFloat = 10

    func makeBody(configuration: Configuration) -> some View {
        Content(configuration: configuration, kind: kind, radius: radius)
    }

    private struct Content: View {
        let configuration: Configuration
        let kind: Kind
        let radius: CGFloat
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius)
            configuration.label
                .font(DR.text(13, .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .foregroundStyle(foreground)
                .background(background, in: shape)
                .overlay {
                    shape.strokeBorder(
                        border, style: StrokeStyle(lineWidth: 2, dash: isEnabled ? [] : [4, 3]))
                }
                .contentShape(shape)
                .opacity(configuration.isPressed ? 0.7 : 1)
        }

        private var foreground: Color {
            if !isEnabled { return DR.textDisabled }
            return switch kind {
            case .regular: DR.textPrimary
            case .primary, .destructive: DR.onAccent
            case .destructiveOutline: DR.delete
            }
        }

        private var background: Color {
            if !isEnabled { return .clear }
            return switch kind {
            case .regular: DR.surfaceRaised
            case .primary: DR.textPrimary
            case .destructive: DR.delete
            case .destructiveOutline: .clear
            }
        }

        private var border: Color {
            if !isEnabled { return DR.borderStrong }
            return switch kind {
            case .regular: DR.borderControl
            case .destructiveOutline: DR.delete
            case .primary, .destructive: .clear
            }
        }
    }
}

/// Case à cocher de la maquette, à la place de la couleur d'accent du système.
struct DRCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(configuration.isOn ? DR.textPrimary : .clear)
                    .strokeBorder(configuration.isOn ? .clear : DR.borderStrong, lineWidth: 2)
                    .frame(width: 16, height: 16)
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy))
                                .foregroundStyle(DR.onAccent)
                        }
                    }
                configuration.label
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "coché" : "non coché")
    }
}
