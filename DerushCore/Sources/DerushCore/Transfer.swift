import CryptoKit
import Foundation

public enum TransferError: LocalizedError, Equatable {
    case destinationOnCard
    case sourceChanged(String)
    case verificationFailed(String)
    case system(String, String)
    case otherCard
    case copyMissing(String)

    public var errorDescription: String? {
        switch self {
        case .destinationOnCard: "Le dossier de destination est sur la carte."
        case .sourceChanged(let name): "\(name) a changé ou a disparu depuis la lecture de la carte."
        case .verificationFailed(let name): "La copie de \(name) diffère de l'original."
        case .system(let name, let reason): "\(name) : \(reason)"
        case .otherCard: "La carte a été retirée ou remplacée."
        case .copyMissing(let name): "La copie \(name) n'est plus dans le dossier de destination."
        }
    }
}

/// Preuve que toutes les copies d'une session ont été vérifiées. Seul `Transfer.copy` la crée,
/// et `Transfer.delete` l'exige : on ne peut rien effacer sans copie réussie.
public struct CopyReceipt: Sendable {
    public let copiedFiles: [URL]
    let sizes: [Int]
    let cardRoot: URL
    let cardVolume: String
    public let deletions: [Photo]
}

public struct DeletionReport: Sendable {
    public var deletedFiles = 0
    /// Photos laissées sur la carte, avec la raison.
    public var skipped: [String] = []
}

public enum Transfer {
    // MARK: - Copie

    /// Copie puis vérifie chaque fichier. S'arrête à la première erreur.
    /// Un fichier existant n'est jamais écrasé.
    public static func copy(
        _ plan: SessionPlan, from cardRoot: URL, to destination: URL,
        progress: (Int) -> Void = { _ in }
    ) throws -> CopyReceipt {
        let root = cardRoot.resolvingSymlinksInPath().path
        let target = destination.resolvingSymlinksInPath().path
        guard target != root, !target.hasPrefix(root + "/") else { throw TransferError.destinationOnCard }
        guard let volume = volumeID(cardRoot) else { throw TransferError.otherCard }

        var copiedFiles: [URL] = []
        var sizes: [Int] = []
        var done = 0
        for item in plan.copies {
            for file in item.files where !isUnchanged(file) {
                throw TransferError.sourceChanged(file.url.lastPathComponent)
            }
            // Retouché, le contenu attendu du JPG est le rendu, pas l'original.
            let converted = try item.adjustments.isNeutral ? nil : convert(item.photo.jpg, item.adjustments)
            let name = try freeName(for: item.photo, converted: converted, in: destination)
            for file in item.files {
                let final = destination.appending(path: "\(name).\(file.url.pathExtension)")
                let data = file.url == item.photo.jpg.url ? converted : nil
                if !FileManager.default.fileExists(atPath: final.path) {
                    try copyVerified(file, data: data, to: final)
                }
                // Sinon `freeName` a déjà établi que le contenu est identique.
                copiedFiles.append(final)
                sizes.append(data?.count ?? file.size)
                done += file.size
                progress(done)
            }
        }
        return CopyReceipt(
            copiedFiles: copiedFiles, sizes: sizes, cardRoot: cardRoot, cardVolume: volume,
            deletions: plan.deletions)
    }

    private static func convert(_ file: FileInfo, _ adjustments: Adjustments) throws -> Data {
        do {
            return try Develop.jpeg(from: Data(contentsOf: file.url), adjustments)
        } catch {
            throw TransferError.system(file.url.lastPathComponent, error.localizedDescription)
        }
    }

    /// Nom commun au JPG et au RAF : celui d'origine, sinon suffixé `_2`, `_3`…
    /// Un nom convient si les fichiers déjà présents sous ce nom sont identiques aux nôtres.
    private static func freeName(for photo: Photo, converted: Data?, in destination: URL) throws -> String {
        let stem = photo.jpg.url.deletingPathExtension().lastPathComponent
        let sources = [photo.jpg.url.pathExtension: photo.jpg, photo.raf?.url.pathExtension ?? "RAF": photo.raf]
        var suffix = 1
        while true {
            let name = suffix == 1 ? stem : "\(stem)_\(suffix)"
            let fits = try sources.allSatisfy { fileExtension, source in
                let existing = destination.appending(path: "\(name).\(fileExtension)")
                guard FileManager.default.fileExists(atPath: existing.path) else { return true }
                guard let source else { return false }
                if let converted, source.url == photo.jpg.url {
                    return try hash(existing) == SHA256.hash(data: converted)
                }
                return try hash(existing) == hash(source.url)
            }
            if fits { return name }
            suffix += 1
        }
    }

    /// Écrit dans un fichier temporaire, le relit depuis le disque, puis lui donne son nom.
    private static func copyVerified(_ file: FileInfo, data: Data?, to final: URL) throws {
        let name = file.url.lastPathComponent
        let temporary = final.deletingLastPathComponent().appending(path: ".derush-\(UUID().uuidString).tmp")
        defer { try? FileManager.default.removeItem(at: temporary) }
        do {
            // `data` remplace le contenu de l'original quand il a été converti.
            let source = data == nil ? try FileHandle(forReadingFrom: file.url) : nil
            defer { try? source?.close() }
            guard FileManager.default.createFile(atPath: temporary.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let output = try FileHandle(forWritingTo: temporary)
            defer { try? output.close() }
            _ = fcntl(output.fileDescriptor, F_NOCACHE, 1)

            var hasher = SHA256()
            if let data {
                hasher.update(data: data)
                try output.write(contentsOf: data)
            }
            while let chunk = try source?.read(upToCount: 1 << 20), !chunk.isEmpty {
                hasher.update(data: chunk)
                try output.write(contentsOf: chunk)
            }
            try output.synchronize()
            guard try hash(temporary) == hasher.finalize() else {
                throw TransferError.verificationFailed(name)
            }
            try FileManager.default.setAttributes(
                [.modificationDate: file.modified], ofItemAtPath: temporary.path)
            try rename(temporary, to: final)
        } catch let error as TransferError {
            throw error
        } catch {
            throw TransferError.system(name, error.localizedDescription)
        }
    }

    /// Renomme sans jamais remplacer un fichier.
    private static func rename(_ source: URL, to final: URL) throws {
        if renamex_np(source.path, final.path, UInt32(RENAME_EXCL)) == 0 { return }
        guard errno == ENOTSUP else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        // Certains formats (ExFAT) ne savent pas refuser l'écrasement : on réserve d'abord le nom.
        let reserved = open(final.path, O_CREAT | O_EXCL | O_WRONLY, 0o644)
        guard reserved >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        close(reserved)
        guard Darwin.rename(source.path, final.path) == 0 else {
            let code = errno
            unlink(final.path)
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    /// SHA-256 lu sur le disque, en évitant le cache du système.
    private static func hash(_ url: URL) throws -> SHA256.Digest {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        _ = fcntl(handle.fileDescriptor, F_NOCACHE, 1)
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize()
    }

    // MARK: - Suppression

    /// Efface définitivement les photos marquées. Ne touche à rien si la carte ou une copie manque.
    public static func delete(_ receipt: CopyReceipt) throws -> DeletionReport {
        guard volumeID(receipt.cardRoot) == receipt.cardVolume else { throw TransferError.otherCard }
        for (url, size) in zip(receipt.copiedFiles, receipt.sizes)
        where (try? FileInfo(url: url))?.size != size {
            throw TransferError.copyMissing(url.lastPathComponent)
        }

        var report = DeletionReport()
        for photo in receipt.deletions {
            let name = photo.jpg.url.lastPathComponent
            // Le RAF d'abord : interrompu entre les deux, il reste un JPG visible.
            let files = [photo.raf, photo.jpg].compactMap { $0 }
            guard files.allSatisfy(isUnchanged) else {
                report.skipped.append("\(name) : modifié ou introuvable depuis la lecture de la carte")
                continue
            }
            do {
                for file in files {
                    try FileManager.default.removeItem(at: file.url)
                    report.deletedFiles += 1
                }
            } catch {
                report.skipped.append("\(name) : \(error.localizedDescription)")
            }
        }
        return report
    }

    private static func isUnchanged(_ file: FileInfo) -> Bool {
        guard let now = try? FileInfo(url: file.url) else { return false }
        return now.size == file.size && now.modified == file.modified
    }

    private static func volumeID(_ url: URL) -> String? {
        try? URL(filePath: url.path).resourceValues(forKeys: [.volumeUUIDStringKey]).volumeUUIDString
    }
}
