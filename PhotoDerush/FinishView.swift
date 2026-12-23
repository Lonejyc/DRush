import DerushCore
import SwiftUI

/// Fin de session : récapitulatif, copie vérifiée, puis suppression confirmée à part.
struct FinishView: View {
    let viewer: Viewer
    @Environment(\.dismiss) private var dismiss

    private enum Step {
        case summary
        case copying(Int)
        case copied(CopyReceipt)
        case deleting
        case deleted(DeletionReport)
        case failed(String)
    }

    @State private var step = Step.summary
    @State private var confirmingDeletion = false

    private var plan: SessionPlan {
        SessionPlan(
            photos: viewer.photos, decisions: viewer.decisions, blackAndWhite: viewer.blackAndWhite)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch step {
            case .summary: summary
            case .copying(let bytes):
                Text("Copie et vérification…").font(.headline)
                ProgressView(value: Double(bytes), total: Double(max(1, plan.bytesToCopy)))
            case .copied(let receipt): copied(receipt)
            case .deleting: ProgressView("Suppression…")
            case .deleted(let report): deleted(report)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle").font(.headline)
                Text("Rien n'a été effacé de la carte.")
                buttons { Button("Fermer") { dismiss() } }
            }
        }
        .padding(24)
        .frame(width: 460)
        .interactiveDismissDisabled()
    }

    @ViewBuilder private var summary: some View {
        let plan = plan
        let withRAF = plan.copies.count { $0.files.count > 1 }
        let gray = plan.copies.count(where: \.blackAndWhite)
        Text("Récapitulatif").font(.title2)
        Grid(alignment: .leading, verticalSpacing: 6) {
            row("Copier le JPG", "\(plan.copies.count - withRAF) photo(s)")
            row("Copier JPG + RAF", "\(withRAF) photo(s)")
            if gray > 0 { row("Dont JPG en noir et blanc", "\(gray) photo(s)") }
            row("Volume à copier", plan.bytesToCopy.formatted(.byteCount(style: .file)))
            row("Destination", viewer.destination?.path(percentEncoded: false) ?? "")
            row("Effacer de la carte", "\(plan.deletions.count) photo(s), \(plan.filesToDelete) fichier(s)")
            row("Sans choix (non touchées)", "\(plan.undecidedCount) photo(s)")
        }
        buttons {
            Button("Annuler", role: .cancel) { dismiss() }
            Button(plan.copies.isEmpty ? "Continuer" : "Copier et vérifier") { copy() }
                .buttonStyle(.borderedProminent)
                .disabled(plan.copies.isEmpty && plan.deletions.isEmpty)
        }
    }

    @ViewBuilder private func copied(_ receipt: CopyReceipt) -> some View {
        let count = receipt.deletions.reduce(0) { $0 + ($1.raf == nil ? 1 : 2) }
        Label(
            receipt.copiedFiles.isEmpty ? "Rien à copier" : "\(receipt.copiedFiles.count) fichier(s) copié(s) et vérifié(s)",
            systemImage: "checkmark.circle.fill"
        ).font(.headline)
        if count > 0 {
            Text("\(receipt.deletions.count) photo(s) marquée(s) « Supprimer » sont encore sur la carte.")
        }
        buttons {
            Button("Fermer") { dismiss() }
            if count > 0 {
                Button("Effacer \(count) fichier(s)…", role: .destructive) { confirmingDeletion = true }
            }
        }
        .alert("Effacer définitivement \(count) fichier(s) de la carte ?", isPresented: $confirmingDeletion) {
            Button("Annuler", role: .cancel) {}
            Button("Effacer", role: .destructive) { delete(receipt) }
        } message: {
            Text("Ils ne passent pas par la corbeille : cette action est irréversible.")
        }
    }

    @ViewBuilder private func deleted(_ report: DeletionReport) -> some View {
        Label("\(report.deletedFiles) fichier(s) effacé(s)", systemImage: "checkmark.circle.fill").font(.headline)
        if !report.skipped.isEmpty {
            Text("Laissés sur la carte :")
            ScrollView {
                Text(report.skipped.joined(separator: "\n")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 160)
        }
        // La liste des photos n'est plus à jour : retour à l'ouverture, qui relit la carte.
        buttons {
            Button("Terminer la session") {
                dismiss()
                viewer.close()
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).lineLimit(2).truncationMode(.head)
        }
    }

    private func buttons(@ViewBuilder _ content: () -> some View) -> some View {
        HStack {
            Spacer()
            content()
        }
    }

    private func copy() {
        guard let destination = viewer.destination, let root = viewer.cardRoot else { return }
        let plan = plan
        step = .copying(0)
        let (progress, continuation) = AsyncStream.makeStream(of: Int.self)
        let work = Task.detached {
            defer { continuation.finish() }
            return try Transfer.copy(plan, from: root, to: destination) { continuation.yield($0) }
        }
        Task {
            for await bytes in progress { step = .copying(bytes) }
            do {
                step = .copied(try await work.value)
            } catch {
                step = .failed(error.localizedDescription)
            }
        }
    }

    private func delete(_ receipt: CopyReceipt) {
        step = .deleting
        Task {
            do {
                step = .deleted(try await Task.detached { try Transfer.delete(receipt) }.value)
            } catch {
                step = .failed(error.localizedDescription)
            }
        }
    }
}
