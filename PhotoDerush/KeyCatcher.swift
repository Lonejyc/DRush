import AppKit
import DerushCore
import SwiftUI

/// Reçoit toutes les touches de la fenêtre de tri, quel que soit l'élément qui a le focus.
struct KeyCatcher: NSViewRepresentable {
    let viewer: Viewer

    func makeNSView(context: Context) -> CatcherView { CatcherView(viewer: viewer) }
    func updateNSView(_ view: CatcherView, context: Context) {}

    final class CatcherView: NSView {
        private let viewer: Viewer
        private var monitor: Any?

        init(viewer: Viewer) {
            self.viewer = viewer
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                let handled = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return handled ? nil : event
            }
        }

        /// Rend `true` si la touche a servi : elle ne va alors pas plus loin.
        private func handle(_ event: NSEvent) -> Bool {
            // Ni pendant une feuille ou une saisie, ni dans une autre fenêtre.
            guard let window, event.window === window, window.attachedSheet == nil,
                !(window.firstResponder is NSText), let binding = KeyBinding(event: event)
            else { return false }
            let action = viewer.shortcuts.shortcuts.action(for: binding)
            if event.type == .keyUp {
                // Les modificateurs ont pu être relâchés avant la touche.
                if viewer.showingOriginal, binding.key == viewer.shortcuts.shortcuts.binding(for: .showOriginal).key {
                    viewer.showingOriginal = false
                }
                return false
            }
            switch binding.key {
            case "escape": return viewer.escape()
            case "return" where !binding.command && viewer.cropDraft != nil:
                viewer.commitCrop()
                return true
            default: break
            }
            guard let action else { return false }
            if action == .showOriginal {
                viewer.showingOriginal = viewer.cropDraft == nil
                return true
            }
            // Une touche maintenue ne doit pas enchaîner les choix.
            if !event.isARepeat || [.previous, .next, .undo, .redo].contains(action) {
                viewer.perform(action)
            }
            return true
        }
    }
}
