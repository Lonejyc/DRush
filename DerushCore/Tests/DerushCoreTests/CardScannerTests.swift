import Foundation
import Testing

@testable import DerushCore

@Test func pairsJPGAndRAFOfSameFolder() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/DSCF0001.JPG")
    try card.add("DCIM/100_FUJI/DSCF0001.RAF")
    try card.add("DCIM/100_FUJI/DSCF0002.JPG")
    try card.add("DCIM/100_FUJI/DSCF0003.RAF")

    let result = try CardScanner.scan(root: card.root)

    #expect(result.photos.map(\.id) == ["DCIM/100_FUJI/DSCF0001", "DCIM/100_FUJI/DSCF0002"])
    #expect(result.photos[0].raf?.url.lastPathComponent == "DSCF0001.RAF")
    #expect(result.photos[1].raf == nil)
    #expect(result.orphanRAFCount == 1)
}

@Test func sameNameInTwoFoldersStaysSeparate() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/DSCF0001.JPG")
    try card.add("DCIM/101_FUJI/DSCF0001.JPG")
    try card.add("DCIM/101_FUJI/DSCF0001.RAF")

    let photos = try CardScanner.scan(root: card.root).photos

    #expect(photos.count == 2)
    #expect(photos.first { $0.id.contains("100_FUJI") }?.raf == nil)
    #expect(photos.first { $0.id.contains("101_FUJI") }?.raf != nil)
}

@Test func ignoresMacOSMetadataFiles() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/._DSCF0001.JPG")
    try card.add("DCIM/100_FUJI/._DSCF0001.RAF")

    let result = try CardScanner.scan(root: card.root)

    #expect(result.photos.isEmpty)
    #expect(result.orphanRAFCount == 0)
}

@Test func groupsByCaptureDayMostRecentFirst() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG", TemporaryCard.jpg(takenAt: "2026:12:22 23:59:00"))
    try card.add("DCIM/100_FUJI/B.JPG", TemporaryCard.jpg(takenAt: "2026:10:31 10:00:00"))
    try card.add("DCIM/100_FUJI/C.JPG", TemporaryCard.jpg(takenAt: "2026:12:22 08:00:00"))

    let result = try CardScanner.scan(root: card.root)

    #expect(result.days.map(\.day.description) == ["2026-12-22", "2026-10-31"])
    #expect(result.days.map(\.count) == [2, 1])
    let day = Day(year: 2026, month: 12, day: 22)
    #expect(result.photos(on: [day]).map { $0.jpg.url.lastPathComponent } == ["C.JPG", "A.JPG"])
}

@Test func missingCardThrows() {
    #expect(throws: (any Error).self) {
        try CardScanner.scan(root: URL(filePath: "/Volumes/inexistant-derush"))
    }
}

@Test func shotInfoIsReadable() {
    let info = ShotInfo(exposureTime: 1.0 / 250, fNumber: 2.8, iso: 400, focalLength: 23)
    #expect(info.summary == "1/250 s  ·  f/2,8  ·  ISO 400  ·  23 mm")
    #expect(ShotInfo(exposureTime: 2).summary == "2 s")
}

@Test func keepingRAFNeedsARAF() throws {
    let card = try TemporaryCard()
    defer { card.remove() }
    try card.add("DCIM/100_FUJI/A.JPG")

    let photo = try #require(try CardScanner.scan(root: card.root).photos.first)

    #expect(!photo.allows(.keepJPGAndRAF))
    #expect(photo.allows(.keepJPG) && photo.allows(.delete))
}
