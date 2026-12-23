import AppKit
import DerushCore
import Observation
import os

/// Photo courante, zoom et choix.
@MainActor @Observable
final class Viewer {
    private(set) var photos: [Photo] = []
    private(set) var isOpen = false
    private(set) var destination: URL?
    private(set) var cardRoot: URL?
    private(set) var decisions: [String: Decision] = [:]
    /// Photos à voir et à copier en noir et blanc.
    private(set) var blackAndWhite: Set<String> = []
    /// Renseigné si un choix n'a pas pu être écrit sur le disque.
    private(set) var saveError: String?
    @ObservationIgnored private var store: DecisionStore?
    private(set) var index = 0
    private(set) var comparing = false
    /// Première photo de la paire comparée.
    private(set) var pairStart = 0
    /// Point de l'image (0...1, origine en bas à gauche) centré à 100 %. nil : image ajustée.
    var zoomCenter: CGPoint? {
        didSet {
            if (oldValue == nil) != (zoomCenter == nil) { startTiming() }
        }
    }
    let cache: FrameCache

    /// Photo réellement affichée par chaque volet : on ne choisit pas pour une photo qu'on n'a pas vue.
    @ObservationIgnored private var displayed: [Int: URL] = [:]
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
    /// Une photo, ou deux en comparaison.
    var visibleIndices: [Int] { comparing ? [pairStart, pairStart + 1] : [index] }

    func open(_ photos: [Photo], destination: URL? = nil, card: Card? = nil) {
        self.photos = photos
        isOpen = !photos.isEmpty
        self.destination = destination
        urls = photos.map(\.jpg.url)
        cardRoot = card?.root
        store = card.map { DecisionStore(cardID: $0.id) }
        decisions = store?.decisions(for: photos) ?? [:]
        blackAndWhite = store?.blackAndWhite(for: photos) ?? []
        saveError = nil
        displayed = [:]
        comparing = false
        // On reprend à la première photo sans choix.
        index = photos.firstIndex { decisions[$0.id] == nil } ?? 0
        cache.reset()
        zoomCenter = nil
        startTiming()
        cache.update(urls: urls, current: index, direction: 1)
    }

    /// Revient à l'écran d'ouverture. La liste reste en mémoire : l'écran de tri
    /// peut encore la lire pendant qu'il disparaît.
    func close() {
        isOpen = false
        decisions = [:]
        cache.reset()
    }

    func show(_ newIndex: Int) {
        guard urls.indices.contains(newIndex), newIndex != index else { return }
        let direction = newIndex > index ? 1 : -1
        let before = visibleIndices
        index = newIndex
        // La paire glisse pour toujours contenir la photo courante.
        if comparing { pairStart = min(max(pairStart, newIndex - 1), newIndex) }
        // Changer de volet dans la même paire ne recharge rien et garde le zoom.
        if visibleIndices != before {
            zoomCenter = nil
            startTiming()
        }
        cache.update(urls: urls, current: index, direction: direction)
    }

    func toggleCompare() {
        guard photos.count > 1 else { return }
        comparing.toggle()
        pairStart = min(index, photos.count - 2)
        // Seul le volet de droite est recréé. Celui de gauche garde son image et ne
        // la signale pas de nouveau : l'oublier ferait ignorer les choix.
        displayed[1] = nil
        zoomCenter = nil
        startTiming()
    }

    /// Enregistre le choix pour la photo `target` (la courante par défaut) puis passe à la suivante.
    func decide(_ decision: Decision, at target: Int? = nil) {
        let target = target ?? index
        guard photos.indices.contains(target) else { return }
        let photo = photos[target]
        guard photo.allows(decision), displayed.values.contains(photo.jpg.url) else { return }
        decisions[photo.id] = decision
        save(photo)
        show(target)
        show(target + 1)
    }

    /// Bascule la photo courante entre couleur et noir et blanc, sans rien décider.
    func toggleBlackAndWhite() {
        guard let photo else { return }
        blackAndWhite.formSymmetricDifference([photo.id])
        save(photo)
    }

    private func save(_ photo: Photo) {
        do {
            try store?.set(decisions[photo.id], blackAndWhite: blackAndWhite.contains(photo.id), for: photo)
            saveError = nil
        } catch {
            saveError = "Choix non enregistrés : \(error.localizedDescription)"
        }
    }

    func toggleZoom() {
        zoomCenter = zoomCenter == nil ? CGPoint(x: 0.5, y: 0.5) : nil
    }

    private func startTiming() {
        requestedAt = .now
        if let signpost { signposter.endInterval("affichage", signpost) }
        signpost = signposter.beginInterval("affichage")
    }

    /// Un volet vient de valider une photo à l'écran.
    func didDisplay(_ url: URL, pane: Int) {
        displayed[pane] = url
        // La demande est satisfaite quand tous les volets montrent la bonne photo.
        guard visibleIndices.enumerated().allSatisfy({ displayed[$0.offset] == urls[$0.element] }), let requestedAt else { return }
        self.requestedAt = nil
        if let signpost { signposter.endInterval("affichage", signpost) }
        signpost = nil
        onDisplayed?(.now - requestedAt)
    }
}
