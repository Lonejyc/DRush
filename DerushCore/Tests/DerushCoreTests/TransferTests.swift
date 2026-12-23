import Foundation
import Testing

@testable import DerushCore

/// Carte avec trois paires et un JPG seul, plus un dossier de destination vide.
private struct Fixture {
    let card: TemporaryCard
    let destination = URL.temporaryDirectory.appending(path: "derush-dest-\(UUID().uuidString)")

    init(card: TemporaryCard? = nil) throws {
        self.card = try card ?? TemporaryCard()
        for name in ["A", "B", "C"] {
            try self.card.add("DCIM/100_FUJI/\(name).JPG", Data("jpg \(name)".utf8))
            try self.card.add("DCIM/100_FUJI/\(name).RAF", Data("raf \(name)".utf8))
        }
        try self.card.add("DCIM/100_FUJI/D.JPG", Data("jpg D".utf8))
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    }

    /// A : JPG seul. B : JPG + RAF. C : supprimer. D : sans choix.
    func plan() throws -> SessionPlan {
        let photos = try CardScanner.scan(root: card.root).photos
        let choices: [Decision?] = [.keepJPG, .keepJPGAndRAF, .delete, nil]
        var decisions: [String: Decision] = [:]
        for (photo, choice) in zip(photos.sorted { $0.id < $1.id }, choices) {
            decisions[photo.id] = choice
        }
        return SessionPlan(photos: photos, decisions: decisions)
    }

    var onCard: [String] { list(card.root.appending(path: "DCIM/100_FUJI")) }
    var copied: [String] { list(destination) }

    private func list(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { !$0.hasPrefix("._") }.sorted()
    }

    func text(_ name: String) throws -> String {
        try String(contentsOf: destination.appending(path: name), encoding: .utf8)
    }

    func remove() {
        card.remove()
        try? FileManager.default.removeItem(at: destination)
    }
}

private let everything = ["A.JPG", "A.RAF", "B.JPG", "B.RAF", "C.JPG", "C.RAF", "D.JPG"]

@Test func copiesKeptFilesAndDeletesOnlyMarkedPhotos() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }

    let receipt = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)

    #expect(fixture.copied == ["A.JPG", "B.JPG", "B.RAF"])
    #expect(try fixture.text("B.RAF") == "raf B")
    #expect(fixture.onCard == everything)

    let report = try Transfer.delete(receipt)

    #expect(report.deletedFiles == 2)
    #expect(report.skipped.isEmpty)
    #expect(fixture.onCard == ["A.JPG", "A.RAF", "B.JPG", "B.RAF", "D.JPG"])
}

@Test func neverOverwritesAndKeepsPairNamesTogether() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }
    try Data("autre soirée".utf8).write(to: fixture.destination.appending(path: "B.RAF"))

    _ = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)

    #expect(try fixture.text("B.RAF") == "autre soirée")
    #expect(fixture.copied == ["A.JPG", "B.RAF", "B_2.JPG", "B_2.RAF"])
}

@Test func copyingTwiceDoesNotDuplicate() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }

    _ = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)
    _ = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)

    #expect(fixture.copied == ["A.JPG", "B.JPG", "B.RAF"])
}

@Test func failedCopyGivesNoReceipt() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }
    let plan = try fixture.plan()
    try FileManager.default.removeItem(at: fixture.card.root.appending(path: "DCIM/100_FUJI/B.RAF"))

    #expect(throws: TransferError.sourceChanged("B.RAF")) {
        try Transfer.copy(plan, from: fixture.card.root, to: fixture.destination)
    }
}

@Test func unwritableDestinationFails() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }
    let path = fixture.destination.path
    try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: path)
    defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: path) }

    #expect(throws: (any Error).self) {
        try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)
    }
    #expect(fixture.copied.isEmpty)
    #expect(fixture.onCard == everything)
}

@Test func refusesADestinationOnTheCard() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }

    #expect(throws: TransferError.destinationOnCard) {
        try Transfer.copy(
            try fixture.plan(), from: fixture.card.root,
            to: fixture.card.root.appending(path: "DCIM"))
    }
}

@Test func changedFileIsNotDeleted() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }
    let receipt = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)
    try fixture.card.add("DCIM/100_FUJI/C.RAF", Data("réécrit depuis".utf8))

    let report = try Transfer.delete(receipt)

    #expect(report.deletedFiles == 0)
    #expect(report.skipped.count == 1)
    #expect(fixture.onCard == everything)
}

@Test func missingCopyBlocksEveryDeletion() throws {
    let fixture = try Fixture()
    defer { fixture.remove() }
    let receipt = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: fixture.destination)
    try FileManager.default.removeItem(at: fixture.destination.appending(path: "B.RAF"))

    #expect(throws: TransferError.copyMissing("B.RAF")) { try Transfer.delete(receipt) }
    #expect(fixture.onCard == everything)
}

// MARK: - Images disque

/// Petit volume monté le temps d'un test.
private struct DiskImage {
    let image = URL.temporaryDirectory.appending(path: "derush-\(UUID().uuidString).dmg")
    let mount = URL.temporaryDirectory.appending(path: "derush-mount-\(UUID().uuidString)")

    init(megabytes: Int) throws {
        try Self.hdiutil("create", "-quiet", "-size", "\(megabytes)m", "-fs", "ExFAT", "-volname", "DERUSHUNIT", image.path)
        try Self.hdiutil("attach", "-quiet", "-nobrowse", "-mountpoint", mount.path, image.path)
    }

    func detach() throws {
        try Self.hdiutil("detach", "-quiet", "-force", mount.path)
    }

    func remove() {
        try? detach()
        try? FileManager.default.removeItem(at: image)
    }

    private static func hdiutil(_ arguments: String...) throws {
        let process = try Process.run(URL(filePath: "/usr/bin/hdiutil"), arguments: arguments)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.featureUnsupported) }
    }
}

@Suite(.serialized) struct DiskImageTests {
    @Test func fullDestinationFails() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.card.add("DCIM/100_FUJI/B.RAF", Data(count: 20_000_000))
        let disk = try DiskImage(megabytes: 8)
        defer { disk.remove() }

        #expect(throws: (any Error).self) {
            try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: disk.mount)
        }
        // Aucun fichier partiel ne reste sous son nom définitif ni temporaire.
        let left = try FileManager.default.contentsOfDirectory(atPath: disk.mount.path)
        #expect(!left.contains("B.RAF"))
        #expect(!left.contains { $0.hasSuffix(".tmp") })
    }

    @Test func copiesToAndDeletesFromExFAT() throws {
        let disk = try DiskImage(megabytes: 8)
        defer { disk.remove() }
        let fixture = try Fixture(card: try TemporaryCard(root: disk.mount))
        defer { try? FileManager.default.removeItem(at: fixture.destination) }

        let receipt = try Transfer.copy(try fixture.plan(), from: disk.mount, to: fixture.destination)
        let report = try Transfer.delete(receipt)

        #expect(report.deletedFiles == 2)
        #expect(fixture.copied == ["A.JPG", "B.JPG", "B.RAF"])
        #expect(fixture.onCard == ["A.JPG", "A.RAF", "B.JPG", "B.RAF", "D.JPG"])
    }

    @Test func exFATDestinationNeverOverwrites() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let disk = try DiskImage(megabytes: 8)
        defer { disk.remove() }
        let existing = disk.mount.appending(path: "A.JPG")
        try Data("déjà là".utf8).write(to: existing)

        _ = try Transfer.copy(try fixture.plan(), from: fixture.card.root, to: disk.mount)

        #expect(try String(contentsOf: existing, encoding: .utf8) == "déjà là")
        #expect(FileManager.default.fileExists(atPath: disk.mount.appending(path: "A_2.JPG").path))
    }

    @Test func removedCardDeletesNothing() throws {
        let disk = try DiskImage(megabytes: 8)
        defer { disk.remove() }
        let fixture = try Fixture(card: try TemporaryCard(root: disk.mount))
        defer { try? FileManager.default.removeItem(at: fixture.destination) }
        let receipt = try Transfer.copy(try fixture.plan(), from: disk.mount, to: fixture.destination)

        try disk.detach()

        #expect(throws: TransferError.otherCard) { try Transfer.delete(receipt) }
    }
}
