import AppKit
import DerushCore
import Observation
import os

/// Photo courante, zoom et choix.
@MainActor @Observable
final class Viewer {
    private(set) var photos: [Photo] = []
    private(set) var destination: URL?
    private(set) var decisions: [String: Decision] = [:]
    private(set) var index = 0
    /// Point de l'image (0...1, origine en bas à gauche) centré à 100 %. nil : image ajustée.
    var zoomCenter: CGPoint? {
        didSet {
            if (oldValue == nil) != (zoomCenter == nil) { startTiming() }
        }
    }
    let cache: FrameCache

    /// Dernière photo réellement affichée : on ne choisit pas pour une photo qu'on n'a pas vue.
    @ObservationIgnored private var displayedURL: URL?
    @ObservationIgnored private var urls: [URL] = []

    /// Appelé avec la durée entre une demande (navigation, zoom) et son affichage.
    @ObservationIgnored var onDisplayed: ((Duration) -> Void)?
    @ObservationIgnored private var requestedAt: ContinuousClock.Instant?
    @ObservationIgnored private var signpost: OSSignpostIntervalState?
    @ObservationIgnored private let signposter = OSSignposter(
        subsystem: "local.photoderush.app", category: "affichage")

    init() {
        let size = NSScreen.screens
            .map { max($0.frame.width, $0.frame.height) * $0.backingScaleFactor }
            .max() ?? 3024
        cache = FrameCache(screenPixelSize: Int(size))
    }

    var photo: Photo? { photos.indices.contains(index) ? photos[index] : nil }
    var url: URL? { photo?.jpg.url }

    func open(_ photos: [Photo], destination: URL? = nil) {
        self.photos = photos
        self.destination = destination
        urls = photos.map(\.jpg.url)
        decisions = [:]
        displayedURL = nil
        index = 0
        cache.reset()
        zoomCenter = nil
        startTiming()
        cache.update(urls: urls, current: 0, direction: 1)
    }

    func show(_ newIndex: Int) {
        guard urls.indices.contains(newIndex), newIndex != index else { return }
        let direction = newIndex > index ? 1 : -1
        zoomCenter = nil
        index = newIndex
        startTiming()
        cache.update(urls: urls, current: index, direction: direction)
    }

    /// Enregistre le choix puis passe à la photo suivante.
    func decide(_ decision: Decision) {
        guard let photo, photo.allows(decision), displayedURL == photo.jpg.url else { return }
        decisions[photo.id] = decision
        show(index + 1)
    }

    func toggleZoom() {
        zoomCenter = zoomCenter == nil ? CGPoint(x: 0.5, y: 0.5) : nil
    }

    private func startTiming() {
        requestedAt = .now
        if let signpost { signposter.endInterval("affichage", signpost) }
        signpost = signposter.beginInterval("affichage")
    }

    /// La vue vient de valider à l'écran ce qui était demandé.
    func didDisplay(_ url: URL) {
        displayedURL = url
        guard url == self.url, let requestedAt else { return }
        self.requestedAt = nil
        if let signpost { signposter.endInterval("affichage", signpost) }
        signpost = nil
        onDisplayed?(.now - requestedAt)
    }
}
