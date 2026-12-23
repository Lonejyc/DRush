import DerushCore
import SwiftUI

/// Écran de tri : photo, actions et bande de miniatures.
struct CullingView: View {
    let viewer: Viewer

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                PhotoView(viewer: viewer)
                if let url = viewer.url, viewer.cache.isUnreadable(url) {
                    Label("Lecture impossible", systemImage: "exclamationmark.triangle")
                        .padding()
                        .background(.regularMaterial, in: .rect(cornerRadius: 8))
                }
                HStack {
                    arrow("chevron.left", offset: -1)
                    Spacer()
                    arrow("chevron.right", offset: 1)
                }
                .padding(.horizontal, 12)
            }
            actions
            Filmstrip(viewer: viewer)
        }
    }

    private var header: some View {
        HStack {
            if let photo = viewer.photo {
                Text(photo.jpg.url.lastPathComponent).fontWeight(.semibold)
                if photo.raf != nil { Text("RAF").font(.caption).padding(.horizontal, 4).border(.secondary) }
                Spacer()
                Text(photo.info.summary).monospacedDigit()
                Spacer()
                Text("\(viewer.index + 1) / \(viewer.photos.count)  ·  \(viewer.decisions.count) triées")
                    .monospacedDigit()
            }
        }
        .padding(8)
    }

    private func arrow(_ symbol: String, offset: Int) -> some View {
        Button {
            viewer.show(viewer.index + offset)
        } label: {
            Image(systemName: symbol).font(.title).padding(8)
        }
        .disabled(!viewer.photos.indices.contains(viewer.index + offset))
    }

    private var actions: some View {
        VStack(spacing: 6) {
            ProgressView(value: Double(viewer.decisions.count), total: Double(max(1, viewer.photos.count)))
            HStack(spacing: 12) {
                action("Supprimer", key: "X", .delete)
                action("Garder JPG", key: "J", .keepJPG)
                action("Garder JPG + RAF", key: "R", .keepJPGAndRAF)
            }
        }
        .padding(8)
    }

    private func action(_ title: String, key: String, _ decision: Decision) -> some View {
        let chosen = viewer.photo.map { viewer.decisions[$0.id] == decision } ?? false
        return Button {
            viewer.decide(decision)
        } label: {
            Label("\(title)  (\(key))", systemImage: chosen ? "checkmark.circle.fill" : decision.symbol)
                .padding(.vertical, 4)
        }
        .tint(chosen ? decision.color : nil)
        .buttonStyle(.bordered)
        .disabled(!(viewer.photo?.allows(decision) ?? false))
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
