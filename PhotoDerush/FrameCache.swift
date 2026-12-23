import DerushCore
import Foundation
import Observation

/// Cache en deux étages rempli en arrière-plan selon `PreloadPlan` :
/// les octets des fichiers d'abord (limité par la carte SD), puis les images décodées.
@MainActor @Observable
final class FrameCache {
    private struct Key: Hashable {
        let url: URL
        let level: PreloadPlan.Level
    }

    private var frames: [Key: Frame] = [:]
    @ObservationIgnored private var files: [URL: Data] = [:]
    @ObservationIgnored private var wantedFiles: [URL] = []
    @ObservationIgnored private var wanted: [Key] = []
    @ObservationIgnored private var reading: Set<URL> = []
    @ObservationIgnored private var decoding: Set<Key> = []
    private var unreadable: Set<URL> = []
    @ObservationIgnored private let screenPixelSize: Int
    private static let concurrentDecodes = 3

    init(screenPixelSize: Int) {
        self.screenPixelSize = screenPixelSize
    }

    func frame(_ url: URL, _ level: PreloadPlan.Level) -> Frame? {
        frames[Key(url: url, level: level)]
    }

    func isUnreadable(_ url: URL) -> Bool {
        unreadable.contains(url)
    }

    /// Oublie tout, avant une nouvelle session.
    func reset() {
        frames = [:]
        files = [:]
        unreadable = []
    }

    func update(urls: [URL], current: Int, direction: Int) {
        wantedFiles = PreloadPlan.reads(current: current, count: urls.count, direction: direction)
            .map { urls[$0] }
        wanted = PreloadPlan.requests(current: current, count: urls.count, direction: direction)
            .map { Key(url: urls[$0.index], level: $0.level) }
        let keptFiles = Set(wantedFiles)
        for url in files.keys where !keptFiles.contains(url) {
            files[url] = nil
        }
        let keptFrames = Set(wanted)
        for key in frames.keys where !keptFrames.contains(key) {
            frames[key] = nil
        }
        pump()
    }

    private func pump() {
        read()
        decode()
    }

    /// Une lecture à la fois : en parallèle, la carte ne va pas plus vite.
    /// Seule la photo courante passe devant une lecture en cours.
    private func read() {
        for (rank, url) in wantedFiles.enumerated() {
            guard reading.isEmpty || rank == 0 else { return }
            guard files[url] == nil, !reading.contains(url), !unreadable.contains(url) else { continue }
            reading.insert(url)
            DispatchQueue.global(qos: rank == 0 ? .userInteractive : .userInitiated).async {
                let data = try? Data(contentsOf: url)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.didRead(url, data) }
                }
            }
        }
    }

    private func didRead(_ url: URL, _ data: Data?) {
        reading.remove(url)
        if let data {
            if wantedFiles.contains(url) { files[url] = data }
        } else {
            unreadable.insert(url)
        }
        pump()
    }

    private func decode() {
        for (rank, key) in wanted.enumerated() {
            // La photo courante (deux premiers rangs) ne fait pas la queue.
            guard decoding.count < Self.concurrentDecodes || rank < 2 else { return }
            guard frames[key] == nil, !decoding.contains(key), let data = files[key.url] else { continue }
            decoding.insert(key)
            let maxPixelSize = key.level == .screen ? screenPixelSize : nil
            DispatchQueue.global(qos: rank < 2 ? .userInteractive : .userInitiated).async {
                let frame = ImageDecoder.decode(data, maxPixelSize: maxPixelSize)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self.didDecode(key, frame) }
                }
            }
        }
    }

    private func didDecode(_ key: Key, _ frame: Frame?) {
        decoding.remove(key)
        if let frame {
            if wanted.contains(key) { frames[key] = frame }
        } else {
            unreadable.insert(key.url)
            files[key.url] = nil
        }
        pump()
    }
}
