import Testing

@testable import DerushCore

@Test func defaultShortcutsNeverCollideNorUseReservedKeys() {
    let bindings = ShortcutAction.allCases.map(\.defaultBinding)
    #expect(Set(bindings).count == bindings.count)
    #expect(bindings.filter(\.isReserved).isEmpty)
}

@Test func takingAUsedKeySwapsTheTwoActions() {
    var shortcuts = Shortcuts()

    let other = shortcuts.set(KeyBinding("x"), for: .keepJPG)

    #expect(other == .delete)
    #expect(shortcuts.action(for: KeyBinding("x")) == .keepJPG)
    #expect(shortcuts.action(for: KeyBinding("d")) == .delete)
    #expect(Shortcuts(data: shortcuts.data) == shortcuts)
}

@Test func goingBackToTheDefaultStoresNothing() {
    var shortcuts = Shortcuts()
    shortcuts.set(KeyBinding("k"), for: .keepJPG)
    shortcuts.set(KeyBinding("d"), for: .keepJPG)

    #expect(shortcuts.isDefault)
    #expect(KeyBinding("z", command: true, shift: true).display == "⇧⌘Z")
}
