import AppKit
import DerushCore

/// `PHOTODERUSH_BENCH=liste.txt` (un chemin de JPG par ligne) : mesure les temps d'affichage
/// puis quitte. Pas en argument : AppKit le prendrait pour un document à ouvrir.
@MainActor
enum Benchmark {
    static var files: [URL]? {
        guard let list = ProcessInfo.processInfo.environment["PHOTODERUSH_BENCH"],
            let text = try? String(contentsOfFile: list, encoding: .utf8)
        else { return nil }
        return text.split(separator: "\n").map { URL(filePath: String($0)) }
    }

    static func run(_ viewer: Viewer, files: [URL]) async {
        var last: Duration?
        viewer.onDisplayed = { last = $0 }

        /// Lance une action, attend `pause`, rend le temps d'affichage (attente au-delà si besoin).
        func measure(pause: Duration, _ action: () -> Void) async -> Duration {
            last = nil
            action()
            try? await Task.sleep(for: pause)
            while last == nil { try? await Task.sleep(for: .milliseconds(5)) }
            return last!
        }

        let photos = files.compactMap { url in
            (try? FileInfo(url: url)).map { Photo(id: url.path, jpg: $0, raf: nil, takenAt: "") }
        }
        NSApp.activate()
        try? await Task.sleep(for: .seconds(1))
        report("première photo", [await measure(pause: .seconds(3)) { viewer.open(photos) }])

        for pause in [500, 200] {
            var forward: [Duration] = []
            for index in 1..<files.count {
                forward.append(await measure(pause: .milliseconds(pause)) { viewer.show(index) })
            }
            report("suivante, une toutes les \(pause) ms", forward)
            var backward: [Duration] = []
            for index in stride(from: files.count - 2, through: 0, by: -1) {
                backward.append(await measure(pause: .milliseconds(pause)) { viewer.show(index) })
            }
            report("précédente, une toutes les \(pause) ms", backward)
        }

        var zooms: [Duration] = []
        for index in stride(from: 1, to: files.count, by: 3) {
            viewer.show(index)
            try? await Task.sleep(for: .seconds(1))
            zooms.append(await measure(pause: .milliseconds(300)) { viewer.toggleZoom() })
            _ = await measure(pause: .milliseconds(100)) { viewer.toggleZoom() }
        }
        report("zoom 100 % après 1 s", zooms)

        viewer.show(0)
        _ = await measure(pause: .seconds(1)) { viewer.toggleCompare() }
        var pairs: [Duration] = []
        // La photo 1 est déjà dans la première paire : on avance à partir de la 2.
        for index in 2..<files.count {
            viewer.show(index - 1)
            pairs.append(await measure(pause: .milliseconds(500)) { viewer.show(index) })
        }
        report("comparaison, paire suivante toutes les 500 ms", pairs)
        var pairZooms: [Duration] = []
        for index in stride(from: 1, to: files.count, by: 3) {
            viewer.show(index)
            try? await Task.sleep(for: .seconds(1))
            pairZooms.append(await measure(pause: .milliseconds(300)) { viewer.toggleZoom() })
            _ = await measure(pause: .milliseconds(100)) { viewer.toggleZoom() }
        }
        report("comparaison, zoom après 1 s", pairZooms)
        NSApp.terminate(nil)
    }

    private static func report(_ label: String, _ values: [Duration]) {
        let ms = values.map { $0 / .milliseconds(1) }.sorted()
        guard !ms.isEmpty else { return }
        let p95 = ms[min(ms.count - 1, Int(Double(ms.count) * 0.95))]
        print(String(
            format: "%@ : n=%d, médiane %.1f ms, p95 %.0f ms, max %.0f ms, au-delà de 100 ms : %d",
            label, ms.count, ms[ms.count / 2], p95, ms.last!, ms.count { $0 > 100 }))
        fflush(stdout)
    }
}
