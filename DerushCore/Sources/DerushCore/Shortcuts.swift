import Foundation

/// Action déclenchable au clavier.
public enum ShortcutAction: String, CaseIterable, Codable, Sendable {
    case delete, keepJPG, keepJPGAndRAF, clearDecision
    case previous, next, zoom, compare
    case edit, crop, blackAndWhite, showOriginal, copySettings, pasteSettings
    case undo, redo, finish, help

    public var defaultBinding: KeyBinding {
        switch self {
        case .delete: KeyBinding("x")
        case .keepJPG: KeyBinding("d")
        case .keepJPGAndRAF: KeyBinding("f")
        case .clearDecision: KeyBinding("delete")
        case .previous: KeyBinding("left")
        case .next: KeyBinding("right")
        case .zoom: KeyBinding("space")
        case .compare: KeyBinding("c")
        case .edit: KeyBinding("e")
        case .crop: KeyBinding("r")
        case .blackAndWhite: KeyBinding("b")
        case .showOriginal: KeyBinding("v")
        case .copySettings: KeyBinding("c", command: true)
        case .pasteSettings: KeyBinding("v", command: true)
        case .undo: KeyBinding("z", command: true)
        case .redo: KeyBinding("z", command: true, shift: true)
        case .finish: KeyBinding("return", command: true)
        case .help: KeyBinding("?")
        }
    }
}

/// Une touche, avec ses modificateurs. `key` est un caractère en minuscule, tel que le clavier de
/// l'utilisateur le produit, ou un nom : `left`, `right`, `up`, `down`, `space`, `delete`, `return`.
public struct KeyBinding: Codable, Hashable, Sendable {
    public var key: String
    public var command: Bool
    public var shift: Bool
    public var option: Bool
    public var control: Bool

    public init(_ key: String, command: Bool = false, shift: Bool = false, option: Bool = false, control: Bool = false) {
        self.key = key
        self.command = command
        self.shift = shift
        self.option = option
        self.control = control
    }

    /// Touches gardées par l'application et par macOS.
    public var isReserved: Bool {
        if ["escape", "tab"].contains(key) { return true }
        if key == "return" && !command { return true }
        return command && ["q", "w", "h", "m", ","].contains(key)
    }

    public var display: String {
        let names = ["left": "←", "right": "→", "up": "↑", "down": "↓", "space": "Espace",
            "delete": "⌫", "forwarddelete": "⌦", "return": "↩"]
        return (control ? "⌃" : "") + (option ? "⌥" : "") + (shift ? "⇧" : "") + (command ? "⌘" : "")
            + (names[key] ?? key.uppercased())
    }
}

/// Raccourcis choisis. Seuls ceux qui diffèrent du défaut sont enregistrés.
public struct Shortcuts: Equatable, Sendable {
    private var custom: [ShortcutAction: KeyBinding] = [:]

    public init() {}

    public init(data: Data) {
        let stored = (try? JSONDecoder().decode([String: KeyBinding].self, from: data)) ?? [:]
        for (name, binding) in stored {
            if let action = ShortcutAction(rawValue: name) { custom[action] = binding }
        }
    }

    public var data: Data {
        let stored = Dictionary(uniqueKeysWithValues: custom.map { ($0.key.rawValue, $0.value) })
        return (try? JSONEncoder().encode(stored)) ?? Data()
    }

    public var isDefault: Bool { custom.isEmpty }

    public func binding(for action: ShortcutAction) -> KeyBinding {
        custom[action] ?? action.defaultBinding
    }

    public func action(for binding: KeyBinding) -> ShortcutAction? {
        ShortcutAction.allCases.first { self.binding(for: $0) == binding }
    }

    /// Une touche ne sert qu'à une action : celle qui l'avait reçoit l'ancienne touche de `action`.
    /// Rend cette autre action.
    @discardableResult
    public mutating func set(_ binding: KeyBinding, for action: ShortcutAction) -> ShortcutAction? {
        let previous = self.binding(for: action)
        let other = self.action(for: binding).flatMap { $0 == action ? nil : $0 }
        store(binding, for: action)
        if let other { store(previous, for: other) }
        return other
    }

    private mutating func store(_ binding: KeyBinding, for action: ShortcutAction) {
        custom[action] = binding == action.defaultBinding ? nil : binding
    }
}
