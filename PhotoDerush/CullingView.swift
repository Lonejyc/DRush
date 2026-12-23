import DerushCore
import SwiftUI

/// Écran de tri : photo, actions et bande de miniatures.
struct CullingView: View {
    let viewer: Viewer
    @State private var finishing = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                HStack(spacing: 2) {
                    ForEach(Array(viewer.visibleIndices.enumerated()), id: \.offset) { pane, index in
                        photoPane(index, pane: pane)
                    }
                }
                HStack {
                    arrow("chevron.left", offset: -1)
                    Spacer()
                    arrow("chevron.right", offset: 1)
                }
                .padding(.horizontal, 12)
            }
            footer
            Filmstrip(viewer: viewer)
        }
        .sheet(isPresented: $finishing) { FinishView(viewer: viewer) }
    }

    private var header: some View {
        HStack {
            if let photo = viewer.photo {
                if !viewer.comparing {
                    title(photo)
                    Spacer()
                    Text(photo.info.summary).monospacedDigit()
                }
                Spacer()
                if let error = viewer.saveError {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                }
                Text("\(viewer.index + 1) / \(viewer.photos.count)  ·  \(viewer.decisions.count) triées")
                    .monospacedDigit()
            }
        }
        .padding(8)
    }

    private func title(_ photo: Photo) -> some View {
        HStack {
            Text(photo.jpg.url.lastPathComponent).fontWeight(.semibold)
            if photo.raf != nil { Text("RAF").font(.caption).padding(.horizontal, 4).border(.secondary) }
            if viewer.blackAndWhite.contains(photo.id) {
                Text("N&B").font(.caption).padding(.horizontal, 4).border(.secondary)
            }
        }
    }

    private func photoPane(_ index: Int, pane: Int) -> some View {
        VStack(spacing: 4) {
            ZStack {
                PhotoView(viewer: viewer, index: index, pane: pane)
                if viewer.cache.isUnreadable(viewer.photos[index].jpg.url) {
                    Label("Lecture impossible", systemImage: "exclamationmark.triangle")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 8))
                }
            }
            .border(viewer.comparing && index == viewer.index ? Color.accentColor : .clear, width: 2)
            if viewer.comparing {
                HStack {
                    title(viewer.photos[index])
                    Text(viewer.photos[index].info.summary).font(.caption).monospacedDigit()
                }
                .lineLimit(1)
                actions(for: index)
            }
        }
    }

    private func arrow(_ symbol: String, offset: Int) -> some View {
        Button {
            viewer.show(viewer.index + offset)
        } label: {
            Image(systemName: symbol).font(.title).padding(8)
        }
        .disabled(!viewer.photos.indices.contains(viewer.index + offset))
    }

    private var footer: some View {
        VStack(spacing: 6) {
            ProgressView(value: Double(viewer.decisions.count), total: Double(max(1, viewer.photos.count)))
            HStack(spacing: 12) {
                if !viewer.comparing { actions(for: viewer.index) }
                Button("N&B  (B)") { viewer.toggleBlackAndWhite() }
                Button(viewer.comparing ? "Quitter la comparaison  (C)" : "Comparer  (C)") {
                    viewer.toggleCompare()
                }
                .disabled(viewer.photos.count < 2)
                Button("Terminer…") { finishing = true }
                    .disabled(viewer.decisions.isEmpty)
            }
        }
        .padding(8)
    }

    /// Les trois choix pour une photo. En comparaison, les touches sont rappelées
    /// sur la seule photo encadrée.
    private func actions(for index: Int) -> some View {
        HStack(spacing: viewer.comparing ? 4 : 12) {
            action("Supprimer", key: "X", .delete, index)
            action("Garder JPG", key: "J", .keepJPG, index)
            action(viewer.comparing ? "JPG + RAF" : "Garder JPG + RAF", key: "R", .keepJPGAndRAF, index)
        }
    }

    private func action(_ title: String, key: String, _ decision: Decision, _ index: Int) -> some View {
        let photo = viewer.photos[index]
        let chosen = viewer.decisions[photo.id] == decision
        let label = index == viewer.index ? "\(title)  (\(key))" : title
        return Button {
            viewer.decide(decision, at: index)
        } label: {
            Label(label, systemImage: chosen ? "checkmark.circle.fill" : decision.symbol)
                .padding(.vertical, 4)
        }
        .tint(chosen ? decision.color : nil)
        .buttonStyle(.bordered)
        .disabled(!photo.allows(decision))
    }
}

extension Decision {
    var symbol: String {
        switch self {
        case .keepJPG: "photo"
        case .keepJPGAndRAF: "photo.stack"
        case .delete: "trash"
        }
    }

    var color: Color {
        switch self {
        case .keepJPG: .green
        case .keepJPGAndRAF: .blue
        case .delete: .red
        }
    }
}
