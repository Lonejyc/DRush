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
                    .font(DR.text(12)).monospacedDigit().foregroundStyle(DR.textSecondary)
                HStack(spacing: 12) {
                    if viewer.comparing {
                        Text("Comparaison").font(DR.text(13, .medium))
                    } else {
                        title(photo)
                    }
                    Spacer()
                    if viewer.comparing {
                        Button("Fermer (\(key(.compare)))") { viewer.toggleCompare() }
                            .buttonStyle(DRButton(radius: 6))
                    } else {
                        Text("\(viewer.index + 1) / \(viewer.photos.count) · \(viewer.decisions.count) triées")
                            .font(DR.text(12)).monospacedDigit().foregroundStyle(DR.textSecondary)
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
        .frame(height: compact ? 40 : 44)
        .background(DR.surface)
        .overlay(alignment: .bottom) { DR.separator.frame(height: 1) }
    }

    private func title(_ photo: Photo) -> some View {
        HStack(spacing: 8) {
            Text(photo.jpg.url.lastPathComponent).font(DR.text(13, .medium)).lineLimit(1)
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
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(active ? DR.textSecondary : DR.separator, lineWidth: 1)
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
            .frame(height: 2)
            .accessibilityElement()
            .accessibilityLabel("\(viewer.decisions.count) photos triées sur \(viewer.photos.count)")
            arrow("arrow.right", "Photo suivante", offset: 1)
        }
    }

    private func arrow(_ symbol: String, _ label: String, offset: Int) -> some View {
        Button {
            viewer.show(viewer.index + offset)
        } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .light))
                .frame(width: 32, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(offset < 0 && viewer.index == 0 || offset > 0 && viewer.index == viewer.photos.count - 1
            ? DR.textDisabled : DR.textPrimary)
        .accessibilityLabel(label)
        .disabled(!viewer.photos.indices.contains(viewer.index + offset))
    }

    // MARK: Décisions

    private func rail(compact: Bool) -> some View {
        VStack(spacing: 0) {
            decisionRow(.keepJPGAndRAF, "Garder JPG + RAF")
            decisionRow(.keepJPG, "Garder JPG")
            decisionRow(.delete, "Supprimer")
            Spacer(minLength: 8)
            DR.separator.frame(height: 1)
            tool("Retoucher", "slider.horizontal.3", .edit)
            tool("Noir et blanc", "circle.lefthalf.filled", .blackAndWhite)
            tool("Comparer", "rectangle.split.2x1", .compare)
                .disabled(viewer.photos.count < 2)
            tool("Zoom", "plus.magnifyingglass", .zoom)
        }
        .padding(.bottom, 8)
        .frame(width: compact ? 196 : 248)
        .background(DR.surface)
        .overlay(alignment: .leading) { DR.separator.frame(width: 1) }
    }

    private func decisionRow(_ decision: Decision, _ title: String) -> some View {
        let photo = viewer.photo
        let chosen = photo.map { viewer.decisions[$0.id] == decision } ?? false
        let allowed = photo?.allows(decision) ?? false
        return Button {
            viewer.decide(decision)
        } label: {
            HStack(spacing: 10) {
                DecisionMark(decision: decision, size: 13, color: allowed ? nil : DR.textDisabled)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(DR.text(13, chosen ? .medium : .regular)).lineLimit(1)
                    if !allowed { Text("Pas de RAF").font(DR.text(11)) }
                }
                Spacer(minLength: 0)
                if chosen {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(decision.color)
                }
                Text(key(decision.action)).font(DR.text(11))
                    .foregroundStyle(allowed ? DR.textTertiary : DR.textDisabled)
                    .frame(minWidth: 14, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .foregroundStyle(allowed ? DR.textPrimary : DR.textDisabled)
            .background(chosen ? decision.fill : .clear)
            .overlay(alignment: .leading) {
                if chosen { decision.color.frame(width: 2) }
            }
            .overlay(alignment: .bottom) { DR.separator.frame(height: 1) }
            .contentShape(.rect)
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
        let shape = RoundedRectangle(cornerRadius: 6)
        let title = switch decision {
        case .delete: "Supprimer"
        case .keepJPG: "JPG"
        case .keepJPGAndRAF: "JPG + RAF"
        }
        return Button {
            viewer.decide(decision, at: index)
        } label: {
            HStack(spacing: 6) {
                DecisionMark(decision: decision, size: 11, color: allowed ? nil : DR.textDisabled)
                Text(title).font(DR.text(12)).lineLimit(1)
                Text(key(decision.action)).font(DR.text(11)).foregroundStyle(DR.textTertiary)
            }
            .frame(maxWidth: .infinity, minHeight: 30)
            .foregroundStyle(allowed ? DR.textPrimary : DR.textDisabled)
            .background(chosen ? decision.fill : .clear, in: shape)
            .overlay {
                shape.strokeBorder(
                    chosen ? decision.color : DR.borderControl,
                    style: StrokeStyle(lineWidth: 1, dash: allowed ? [] : [3, 3]))
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!allowed)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func tool(_ title: String, _ symbol: String, _ action: ShortcutAction) -> some View {
        Button {
            viewer.perform(action)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 13, weight: .light)).frame(width: 13)
                Text(title).font(DR.text(13))
                Spacer()
                Text(key(action)).font(DR.text(11)).foregroundStyle(DR.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(DR.textPrimary)
    }

    private func key(_ action: ShortcutAction) -> String { viewer.shortcuts.label(action) }
}
