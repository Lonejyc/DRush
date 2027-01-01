import Testing

@testable import DerushCore

@Test func undoAndRedoADecision() {
    var history = EditHistory()
    history.record(id: "A", before: PhotoEdit(), after: PhotoEdit(decision: .delete))

    #expect(history.undo()?.before == PhotoEdit())
    #expect(history.undo() == nil)
    #expect(history.redo()?.after == PhotoEdit(decision: .delete))
}

@Test func oneSliderDragIsUndoneAtOnce() {
    var history = EditHistory()
    var previous = PhotoEdit()
    for value in [0.1, 0.5, 0.9] {
        var next = previous
        next.adjustments.exposure = value
        history.record(id: "A", before: previous, after: next, gesture: 1)
        previous = next
    }

    let change = history.undo()
    #expect(change?.before == PhotoEdit())
    #expect(change?.after.adjustments.exposure == 0.9)
    #expect(history.undo() == nil)
}

@Test func aNewChangeForgetsWhatWasUndone() {
    var history = EditHistory()
    history.record(id: "A", before: PhotoEdit(), after: PhotoEdit(decision: .delete))
    _ = history.undo()
    history.record(id: "B", before: PhotoEdit(), after: PhotoEdit(decision: .keepJPG))

    #expect(history.redo() == nil)
}
