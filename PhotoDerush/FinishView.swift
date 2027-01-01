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
        case confirming(CopyReceipt)
        case deleting
        case deleted(DeletionReport)
        case failed(String)
    }

    @State private var step = Step.summary
    @State private var understood = false

    private var plan: SessionPlan {
        SessionPlan(photos: viewer.photos, decisions: viewer.decisions, adjustments: viewer.edits)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch step {
            case .summary: summary
            case .copying(let bytes): copying(bytes)
            case .copied(let receipt): copied(receipt)
            case .confirming(let receipt): confirmation(receipt)
            case .deleting:
                heading("Effacement…")
                ProgressView().controlSize(.small)
            case .deleted(let report): deleted(report)
            case .failed(let message):
                heading("Échec")
                VStack(alignment: .leading, spacing: 4) {
                    Label(message, systemImage: "exclamationmark.triangle").font(DR.text(14, .semibold))
                    Text("Rien n'a été effacé de la carte.")
                }
                .alert()
                buttons {
                    Button("Fermer") { dismiss() }
                        .buttonStyle(DRButton(kind: .primary))
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .font(DR.text(14))
        .foregroundStyle(DR.textPrimary)
        .padding(24)
        .frame(width: 560)
        .background(DR.surface)
        .interactiveDismissDisabled()
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(DR.title(26))
    }

    @ViewBuilder private var summary: some View {
        let plan = plan
        let withRAF = plan.copies.count { $0.files.count > 1 }
        let gray = plan.copies.count { $0.adjustments.blackAndWhite }
        let retouched = plan.copies.count { $0.adjustments.isRetouched }
        let files = plan.copies.reduce(0) { $0 + $1.files.count }
        heading("Fin de session")
        VStack(spacing: 0) {
            row("Copier JPG", photos(plan.copies.count - withRAF), mark: .keepJPG)
            row("Copier JPG + RAF", photos(withRAF), mark: .keepJPGAndRAF)
            if gray > 0 { row("     dont noir et blanc", "\(gray)") }
            if retouched > 0 { row("     dont retouchées", "\(retouched)") }
            row("Volume à copier", "\(size(plan.bytesToCopy)) · \(files) fichier(s)")
            row("Destination", destinationPath)
            row("À effacer (après une confirmation séparée)", photos(plan.deletions.count), mark: .delete)
            row("Sans choix, laissées sur la carte", photos(plan.undecidedCount))
        }
        buttons {
            Button("Reprendre le tri (Échap)") { dismiss() }
                .buttonStyle(DRButton())
                .keyboardShortcut(.cancelAction)
            Button(plan.copies.isEmpty ? "Continuer (Entrée)" : "Copier et vérifier (Entrée)") { copy() }
                .buttonStyle(DRButton(kind: .primary))
                .keyboardShortcut(.defaultAction)
                .disabled(plan.copies.isEmpty && plan.deletions.isEmpty)
        }
    }

    @ViewBuilder private func copying(_ bytes: Int) -> some View {
        let total = plan.bytesToCopy
        heading("Copie et vérification…")
        ProgressView(value: Double(bytes), total: Double(max(1, total))).tint(DR.textPrimary)
        Text("\(size(bytes)) sur \(size(total))").monospacedDigit().foregroundStyle(DR.textSecondary)
    }

    @ViewBuilder private func copied(_ receipt: CopyReceipt) -> some View {
        let count = receipt.deletions.count
        heading("Copie terminée")
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle").font(.title)
            VStack(alignment: .leading, spacing: 2) {
                Text(receipt.copiedFiles.isEmpty
                    ? "Rien à copier" : "\(receipt.copiedFiles.count) fichier(s) copié(s) et vérifié(s).")
                    .font(DR.text(14, .semibold))
                Text(destinationPath).foregroundStyle(DR.textSecondary).lineLimit(1).truncationMode(.head)
            }
        }
        if count > 0 {
            Text("\(count) photo(s) marquée(s) à supprimer. Elles sont toujours sur la carte.")
        }
        buttons(spread: true) {
            if count > 0 {
                Button("Effacer de la carte…") {
                    understood = false
                    step = .confirming(receipt)
                }
                .buttonStyle(DRButton(kind: .destructiveOutline))
                Spacer()
            }
            Button(count > 0 ? "Terminer sans effacer (Entrée)" : "Terminer (Entrée)") { endSession() }
                .buttonStyle(DRButton(kind: .primary))
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Entrée et Échap conservent les photos. Le bouton d'effacement n'a pas de raccourci.
    @ViewBuilder private func confirmation(_ receipt: CopyReceipt) -> some View {
        let count = receipt.deletions.count
        heading("Effacer \(count) photo(s) de la carte ?")
        HStack(spacing: 6) {
            ForEach(receipt.deletions.prefix(4)) {
                Thumbnail(url: $0.jpg.url, size: CGSize(width: 84, height: 56))
            }
            if count > 4 { Text("+ \(count - 4) autres").foregroundStyle(DR.textSecondary) }
        }
        Text("**Cette action est irréversible.** Les JPG et les RAF de ces photos seront effacés de la carte. Ils n'ont pas été copiés.")
            .alert()
        Toggle("Je comprends que \(count) photo(s) effacée(s) ne pourront pas être récupérées.", isOn: $understood)
            .toggleStyle(DRCheckbox())
        buttons(spread: true) {
            Button("Effacer \(count) photo(s)") { delete(receipt) }
                .buttonStyle(DRButton(kind: .destructive))
                .disabled(!understood)
            Spacer()
            Button("Conserver sur la carte (Échap)") { step = .copied(receipt) }
                .buttonStyle(DRButton(kind: .primary))
                .keyboardShortcut(.defaultAction)
        }
        .onExitCommand { step = .copied(receipt) }
        // Échap, quel que soit l'élément qui a le focus.
        .background {
            Button("") { step = .copied(receipt) }.keyboardShortcut(.cancelAction).hidden()
        }
    }

    @ViewBuilder private func deleted(_ report: DeletionReport) -> some View {
        heading("Effacement terminé")
        Label("\(report.deletedFiles) fichier(s) effacé(s)", systemImage: "checkmark.circle")
            .font(DR.text(14, .semibold))
        if !report.skipped.isEmpty {
            Text("Laissés sur la carte :")
            ScrollView {
                Text(report.skipped.joined(separator: "\n")).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 160)
        }
        // La liste des photos n'est plus à jour : retour à l'ouverture, qui relit la carte.
        buttons {
            Button("Terminer la session") { endSession() }
                .buttonStyle(DRButton(kind: .primary))
                .keyboardShortcut(.defaultAction)
        }
    }

    private var destinationPath: String {
        viewer.destination?.path(percentEncoded: false) ?? ""
    }

    private func photos(_ count: Int) -> String { "\(count) photo\(count > 1 ? "s" : "")" }

    private func size(_ bytes: Int) -> String { bytes.formatted(.byteCount(style: .file)) }

    private func row(_ label: String, _ value: String, mark: Decision? = nil) -> some View {
        HStack(spacing: 8) {
            if let mark { DecisionMark(decision: mark, size: 11) }
            Text(label)
            Spacer(minLength: 16)
            Text(value).font(DR.text(14, .semibold)).monospacedDigit().lineLimit(1).truncationMode(.head)
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { DR.separator.frame(height: 1) }
    }

    private func buttons(spread: Bool = false, @ViewBuilder _ content: () -> some View) -> some View {
        HStack {
            if !spread { Spacer() }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func endSession() {
        dismiss()
        viewer.close()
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

private extension View {
    /// Encart des messages à ne pas manquer.
    func alert() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(DR.errorFill, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(DR.delete))
    }
}
