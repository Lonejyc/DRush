import DerushCore
import SwiftUI

/// Écran de tri : miniatures à gauche, photo au centre, décisions à droite.
struct CullingView: View {
    let viewer: Viewer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 1100
            VStack(spacing: 0) {
                header(compact: compact)
                if let error = viewer.saveError { errorBanner(error) }
                // `PhotoView` garde la même place dans les deux modes : le volet de
                // gauche n'est pas recréé en entrant ou en sortant de la comparaison.
                HStack(spacing: 0) {
                    if !viewer.comparing { Filmstrip(viewer: viewer, compact: compact) }
                    VStack(spacing: 12) {
                        HStack(spacing: 12) {
                            ForEach(Array(viewer.visibleIndices.enumerated()), id: \.offset) { pane, index in
                                photoPane(index, pane: pane)
                            }
                        }
                        if !viewer.comparing { navigation }
                    }
                    .padding(compact ? 12 : 24)
                    if viewer.editing {
                        EditPanel(viewer: viewer, compact: compact)
                    } else if !viewer.comparing {
                        rail(compact: compact)
                    }
                }
            }
        }
        .overlay {
            if viewer.showingHelp {
                ShortcutHelp(store: viewer.shortcuts) { viewer.showingHelp = false }
            }
        }
        .background(KeyCatcher(viewer: viewer))
        .sheet(isPresented: Bindable(viewer).finishing) { FinishView(viewer: viewer) }
    }

    // MARK: En-tête

    private func header(compact: Bool) -> some View {
        ZStack {
            if let photo = viewer.photo {
                Text(viewer.comparing
                    ? "\(key(.previous)) \(key(.next)) changer la photo active · \(key(.zoom)) zoom synchronisé"
                    : viewer.showingOriginal ? "Original" : photo.info.summary)
                    .font(DR.text(13)).monospacedDigit().foregroundStyle(DR.textSecondary)
                HStack(spacing: 12) {
                    if viewer.comparing {
                        Text("Comparaison").font(DR.text(14, .semibold))
                    } else {
                        title(photo)
                    }
                    Spacer()
                    if viewer.comparing {
                        Button("Fermer (\(key(.compare)))") { viewer.toggleCompare() }
                            .buttonStyle(DRButton(radius: 6))
                    } else {
                        Text("\(viewer.index + 1) / \(viewer.photos.count) · \(viewer.decisions.count) triées")
                            .font(DR.text(13, .semibold)).monospacedDigit()
                        Button("Terminer…") { viewer.perform(.finish) }
                            .buttonStyle(DRButton(kind: .primary, radius: 6))
                            .disabled(viewer.decisions.isEmpty)
                    }
                }
                // Place des boutons de la fenêtre.
                .padding(.leading, 80).padding(.trailing, 16)
            }
        }
        .foregroundStyle(DR.textPrimary)
        .frame(height: compact ? 44 : 52)
        .background(DR.surface)
    }

    private func title(_ photo: Photo) -> some View {
        HStack(spacing: 8) {
            Text(photo.jpg.url.lastPathComponent).font(DR.text(14, .semibold)).lineLimit(1)
            if photo.raf != nil { Tag(text: "RAF") }
            let adjustments = viewer.adjustments(of: photo)
            if adjustments.blackAndWhite { Tag(text: "N&B") }
            if adjustments.isRetouched { Tag(text: "Retouchée") }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(DR.text(13, .semibold)).foregroundStyle(DR.delete)
            .frame(maxWidth: .infinity)
            .padding(8)
            .background(DR.errorFill)
    }

    // MARK: Photo

    private func photoPane(_ index: Int, pane: Int) -> some View {
        let comparing = viewer.comparing
        let active = comparing && index == viewer.index
        let photo = viewer.photos[index]
        return VStack(spacing: 8) {
            if comparing {
                HStack(spacing: 8) {
                    title(photo)
                    Text(photo.info.summary).font(DR.text(12)).monospacedDigit()
                        .foregroundStyle(DR.textSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                    if active { Tag(text: "Active") }
                }
            }
            ZStack {
                PhotoView(viewer: viewer, index: index, pane: pane)
                if index == viewer.index, let size = viewer.cropFrameSize {
                    CropOverlay(viewer: viewer, frame: size)
                }
                if viewer.cache.isUnreadable(photo.jpg.url) {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.badge.exclamationmark").font(.largeTitle)
                        Text("Photo illisible").font(DR.title(22))
                    }
                    .foregroundStyle(DR.textSecondary)
                }
            }
            if comparing {
                HStack(spacing: 6) {
                    ForEach([Decision.delete, .keepJPG, .keepJPGAndRAF], id: \.self) {
                        compactDecision($0, at: index)
                    }
                }
            }
        }
        .padding(comparing ? 10 : 0)
        .overlay {
            if comparing {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(active ? DR.textPrimary : DR.separator, lineWidth: active ? 3 : 2)
                    .allowsHitTesting(false)
            }
        }
    }

    private var navigation: some View {
        HStack(spacing: 16) {
            arrow("arrow.left", "Photo précédente", offset: -1)
            GeometryReader { geometry in
                Capsule().fill(DR.track)
                    .overlay(alignment: .leading) {
                        Capsule().fill(DR.textPrimary).frame(
                            width: geometry.size.width * Double(viewer.decisions.count)
                                / Double(max(1, viewer.photos.count)))
                    }
            }
            .frame(height: 6)
            .accessibilityElement()
            .accessibilityLabel("\(viewer.decisions.count) photos triées sur \(viewer.photos.count)")
            arrow("arrow.right", "Photo suivante", offset: 1)
        }
    }

    private func arrow(_ symbol: String, _ label: String, offset: Int) -> some View {
        Button {
            viewer.show(viewer.index + offset)
        } label: {
            Image(systemName: symbol)
        }
        .buttonStyle(DRButton())
        .accessibilityLabel(label)
        .disabled(!viewer.photos.indices.contains(viewer.index + offset))
    }

    // MARK: Décisions

    private func rail(compact: Bool) -> some View {
        VStack(spacing: compact ? 8 : 12) {
            decisionCard(.keepJPGAndRAF, "Garder JPG + RAF", height: compact ? 96 : 128, compact: compact)
            decisionCard(.keepJPG, "Garder JPG", height: compact ? 76 : 108, compact: compact)
            decisionCard(.delete, "Supprimer", height: compact ? 76 : 108, compact: compact)
                // Un peu à l'écart des deux choix qui gardent.
                .padding(.top, compact ? 0 : 6)
            Spacer(minLength: 8)
            tool("Retoucher", .edit)
            tool("Noir et blanc", .blackAndWhite)
            tool("Comparer", .compare)
                .disabled(viewer.photos.count < 2)
            tool("Zoom", .zoom)
        }
        .padding(compact ? 8 : 16)
        .frame(width: compact ? 196 : 288)
        .background(DR.bg)
    }

    private func decisionCard(
        _ decision: Decision, _ title: String, height: CGFloat, compact: Bool
    ) -> some View {
        let photo = viewer.photo
        let chosen = photo.map { viewer.decisions[$0.id] == decision } ?? false
        let allowed = photo?.allows(decision) ?? false
        let color = allowed ? decision.color : DR.textDisabled
        let shape = RoundedRectangle(cornerRadius: 14)
        return Button {
            viewer.decide(decision)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text(key(decision.action)).font(DR.title(14))
                        .foregroundStyle(chosen ? DR.onAccent : color)
                        .padding(.horizontal, 4)
                        .frame(minWidth: compact ? 22 : 32)
                        .frame(height: compact ? 22 : 32)
                        .background(chosen ? color : .clear, in: .rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(color, lineWidth: 2))
                    Spacer()
                    DecisionMark(decision: decision, size: compact ? 16 : 20, color: color)
                }
                Spacer(minLength: 0)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(DR.title(compact ? 14 : 19)).lineLimit(1)
                        if !allowed { Text("Pas de RAF").font(DR.text(12)) }
                    }
                    Spacer(minLength: 0)
                    if chosen {
                        Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(color)
                    }
                }
            }
            .padding(compact ? 10 : 16)
            .frame(height: height)
            .foregroundStyle(allowed ? DR.textPrimary : DR.textDisabled)
            .background(chosen ? decision.fill : DR.surface, in: shape)
            .overlay {
                shape.strokeBorder(
                    chosen ? decision.color : DR.borderControl,
                    style: StrokeStyle(lineWidth: chosen ? 3 : 2, dash: allowed ? [] : [5, 4]))
            }
            .contentShape(shape)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: chosen)
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityLabel("\(title), touche \(key(decision.action))")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func compactDecision(_ decision: Decision, at index: Int) -> some View {
        let photo = viewer.photos[index]
        let chosen = viewer.decisions[photo.id] == decision
        let allowed = photo.allows(decision)
        let shape = RoundedRectangle(cornerRadius: 10)
        let title = switch decision {
        case .delete: "Supprimer"
        case .keepJPG: "JPG"
        case .keepJPGAndRAF: "JPG + RAF"
        }
        return Button {
            viewer.decide(decision, at: index)
        } label: {
            HStack(spacing: 6) {
                DecisionMark(decision: decision, size: 12, color: allowed ? nil : DR.textDisabled)
                Text(title).font(DR.title(14)).lineLimit(1)
                Text(key(decision.action)).font(DR.text(12, .semibold)).foregroundStyle(DR.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .foregroundStyle(allowed ? DR.textPrimary : DR.textDisabled)
            .background(chosen ? decision.fill : DR.surfaceRaised, in: shape)
            .overlay {
                shape.strokeBorder(
                    chosen ? decision.color : DR.borderControl,
                    style: StrokeStyle(lineWidth: 2, dash: allowed ? [] : [4, 3]))
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func tool(_ title: String, _ action: ShortcutAction) -> some View {
        Button {
            viewer.perform(action)
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(key(action)).font(DR.title(13))
            }
        }
        .buttonStyle(DRButton())
    }

    private func key(_ action: ShortcutAction) -> String { viewer.shortcuts.label(action) }
}
