import AppKit
import DerushCore
import Observation
import SwiftUI

/// Raccourcis choisis par l'utilisateur, gardés d'un lancement à l'autre.
@MainActor @Observable
final class ShortcutStore {
    private static let key = "shortcuts"
    private(set) var shortcuts = Shortcuts(data: UserDefaults.standard.data(forKey: key) ?? Data())

    func label(_ action: ShortcutAction) -> String { shortcuts.binding(for: action).display }

    @discardableResult
    func set(_ binding: KeyBinding, for action: ShortcutAction) -> ShortcutAction? {
        let other = shortcuts.set(binding, for: action)
        save()
        return other
    }

    func reset() {
        shortcuts = Shortcuts()
        save()
    }

    private func save() {
        UserDefaults.standard.set(shortcuts.data, forKey: Self.key)
    }
}

extension ShortcutAction {
    var title: String {
        switch self {
        case .delete: "Supprimer"
        case .keepJPG: "Garder le JPG"
        case .keepJPGAndRAF: "Garder JPG + RAF"
        case .clearDecision: "Retirer le choix"
        case .previous: "Photo précédente"
        case .next: "Photo suivante"
        case .zoom: "Zoom 100 %"
        case .compare: "Comparer deux photos"
        case .edit: "Retoucher"
        case .crop: "Recadrer"
        case .blackAndWhite: "Noir et blanc"
        case .showOriginal: "Voir l'original (maintenir)"
        case .copySettings: "Copier les réglages"
        case .pasteSettings: "Coller les réglages"
        case .undo: "Annuler"
        case .redo: "Rétablir"
        case .finish: "Terminer la session"
        case .help: "Aide des raccourcis"
        }
    }

    static let groups: [(title: String, actions: [ShortcutAction])] = [
        ("Trier", [.delete, .keepJPG, .keepJPGAndRAF, .clearDecision]),
        ("Voir", [.previous, .next, .zoom, .compare]),
        ("Retoucher", [.edit, .crop, .blackAndWhite, .showOriginal, .copySettings, .pasteSettings]),
        ("Session", [.undo, .redo, .finish, .help]),
    ]
}

extension KeyBinding {
    /// La touche telle que le clavier de l'utilisateur la produit (AZERTY compris).
    init?(event: NSEvent) {
        let key: String
        switch event.keyCode {
        case 36, 76: key = "return"
        case 48: key = "tab"
        case 49: key = "space"
        case 51: key = "delete"
        case 53: key = "escape"
        case 117: key = "forwarddelete"
        case 123: key = "left"
        case 124: key = "right"
        case 125: key = "down"
        case 126: key = "up"
        default:
            guard let character = event.charactersIgnoringModifiers?.lowercased(), character.count == 1
            else { return nil }
            key = character
        }
        let flags = event.modifierFlags
        // Pour un signe comme « ? », Maj fait partie du caractère.
        let shiftCounts = key.count > 1 || key.first?.isLetter == true
        self.init(
            key, command: flags.contains(.command), shift: flags.contains(.shift) && shiftCounts,
            option: flags.contains(.option), control: flags.contains(.control))
    }
}

/// Fenêtre Réglages (⌘,) : une touche par action.
struct ShortcutSettingsView: View {
    let store: ShortcutStore
    @State private var recording: ShortcutAction?
    @State private var message: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                ForEach(ShortcutAction.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.actions, id: \.self) { action in
                            LabeledContent(action.title) {
                                Button(recording == action ? "Appuie sur une touche…" : store.label(action)) {
                                    record(action)
                                }
                                .monospacedDigit()
                                .frame(minWidth: 60, alignment: .trailing)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                Text(message ?? "Clique sur un raccourci pour le changer. Échap annule.")
                    .font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Réinitialiser") {
                    stop()
                    message = nil
                    store.reset()
                }
                .disabled(store.shortcuts.isDefault)
            }
            .padding(16)
        }
        .frame(width: 460, height: 620)
        .onDisappear { stop() }
    }

    private func record(_ action: ShortcutAction) {
        stop()
        message = nil
        recording = action
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { capture(event) }
            return nil
        }
    }

    private func capture(_ event: NSEvent) {
        guard let action = recording, let binding = KeyBinding(event: event) else { return }
        if binding.key != "escape" {
            if binding.isReserved {
                message = "\(binding.display) est réservée."
                return
            }
            if let other = store.set(binding, for: action) {
                message = "« \(other.title) » passe sur \(store.label(other))."
            }
        }
        stop()
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }
}

/// Liste des raccourcis, par-dessus l'écran de tri.
struct ShortcutHelp: View {
    let store: ShortcutStore
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).onTapGesture(perform: close)
            VStack(alignment: .leading, spacing: 16) {
                Text("Raccourcis").font(DR.title(16))
                HStack(alignment: .top, spacing: 32) {
                    column(ShortcutAction.groups.prefix(2))
                    column(ShortcutAction.groups.suffix(2))
                }
                Text("Échap ferme · ⌘, change les raccourcis")
                    .font(DR.text(12)).foregroundStyle(DR.textSecondary)
            }
            .padding(24)
            .background(DR.surface, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(DR.borderControl))
        }
        .foregroundStyle(DR.textPrimary)
    }

    private func column(_ groups: some Sequence<(title: String, actions: [ShortcutAction])>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(groups), id: \.title) { group in
                VStack(alignment: .leading, spacing: 6) {
                    Text(group.title).font(DR.text(12, .semibold)).foregroundStyle(DR.textSecondary)
                    ForEach(group.actions, id: \.self) { action in
                        HStack(spacing: 16) {
                            Text(action.title).font(DR.text(13))
                            Spacer()
                            Tag(text: store.label(action))
                        }
                    }
                }
                .frame(width: 270)
            }
        }
    }
}
