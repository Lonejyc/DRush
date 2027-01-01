import Foundation
import Testing

@testable import DerushCore

private func scan(_ card: TemporaryCard) throws -> [Photo] {
    try CardScanner.scan(root: card.root).photos
}

@Test func decisionsAreFoundAgain() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")
    try card.add("DCIM/100_FUJI/A.RAF")
    try card.add("DCIM/100_FUJI/B.JPG")
    let photos = try scan(card)
    let directory = card.root.appending(path: "sessions")

    var store = DecisionStore(cardID: "carte-1", directory: directory)
    try store.set(.keepJPGAndRAF, for: photos[0])
    try store.set(.delete, for: photos[1])

    let reopened = DecisionStore(cardID: "carte-1", directory: directory)
    #expect(reopened.decisions(for: photos) == [photos[0].id: .keepJPGAndRAF, photos[1].id: .delete])
    // Une carte reformatée a un autre UUID.
    #expect(DecisionStore(cardID: "carte-2", directory: directory).decisions(for: photos).isEmpty)
}

@Test func changedFileLosesItsDecision() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")
    let directory = card.root.appending(path: "sessions")
    var store = DecisionStore(cardID: "carte", directory: directory)
    try store.set(.delete, for: try scan(card)[0])

    try card.add("DCIM/100_FUJI/A.JPG", Data("une autre photo".utf8))

    #expect(store.decisions(for: try scan(card)).isEmpty)
}

@Test func otherDaysAreKeptWhenSavingASubset() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")
    try card.add("DCIM/100_FUJI/B.JPG")
    let photos = try scan(card)
    let directory = card.root.appending(path: "sessions")

    var first = DecisionStore(cardID: "carte", directory: directory)
    try first.set(.keepJPG, for: photos[0])
    var second = DecisionStore(cardID: "carte", directory: directory)
    try second.set(.delete, for: photos[1])

    let all = DecisionStore(cardID: "carte", directory: directory).decisions(for: photos)
    #expect(all == [photos[0].id: .keepJPG, photos[1].id: .delete])
}

@Test func adjustmentsAreSavedWithOrWithoutDecision() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")
    try card.add("DCIM/100_FUJI/B.JPG")
    let photos = try scan(card)
    let directory = card.root.appending(path: "sessions")
    var edit = Adjustments()
    edit.exposure = 0.7
    edit.crop = CGRect(x: 0.1, y: 0.2, width: 0.5, height: 0.5)

    var store = DecisionStore(cardID: "carte", directory: directory)
    try store.set(nil, adjustments: edit, for: photos[0])
    try store.set(.keepJPG, adjustments: edit, for: photos[1])

    let reopened = DecisionStore(cardID: "carte", directory: directory)
    #expect(reopened.adjustments(for: photos) == [photos[0].id: edit, photos[1].id: edit])
    #expect(reopened.decisions(for: photos) == [photos[1].id: .keepJPG])
}

/// Format écrit par la version 1.1.0.
@Test func blackAndWhiteFromTheOldFormatIsStillRead() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")
    let photo = try scan(card)[0]
    let directory = card.root.appending(path: "sessions")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let modified = photo.jpg.modified.timeIntervalSinceReferenceDate
    let json = """
    {"\(photo.id)":{"decision":"keepJPG","blackAndWhite":true,"jpgSize":\(photo.jpg.size),"jpgModified":\(modified)}}
    """
    try Data(json.utf8).write(to: directory.appending(path: "carte.json"))

    let store = DecisionStore(cardID: "carte", directory: directory)
    #expect(store.decisions(for: [photo]) == [photo.id: .keepJPG])
    #expect(store.adjustments(for: [photo])[photo.id]?.blackAndWhite == true)
}
