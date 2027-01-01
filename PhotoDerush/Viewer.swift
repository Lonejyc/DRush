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
    /// Retouches, pour les photos qui en ont.
    private(set) var edits: [String: Adjustments] = [:]
    /// Panneau de retouche ouvert.
    private(set) var editing = false
    /// Cadre en cours de réglage, pas encore validé. nil : pas de recadrage.
    var cropDraft: Adjustments?
    private(set) var cropRatio = Framing.Ratio.free
    private(set) var cropPivoted = false
    var showingOriginal = false
    var showingHelp = false
    var finishing = false
    /// Réglages copiés.
    private(set) var clipboard: Adjustments?
    let shortcuts = ShortcutStore()
    @ObservationIgnored private var history = EditHistory()
    @ObservationIgnored private var gesture: Int?
    @ObservationIgnored private var gestureCount = 0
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
        edits = store?.adjustments(for: photos) ?? [:]
        resetModes()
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
        edits = [:]
        resetModes()
        cache.reset()
    }

    func show(_ newIndex: Int) {
        guard urls.indices.contains(newIndex), newIndex != index else { return }
        let direction = newIndex > index ? 1 : -1
        let before = visibleIndices
        index = newIndex
        cropDraft = nil
        showingOriginal = false
        gesture = nil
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
        editing = false
        cropDraft = nil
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
        change(photo, to: PhotoEdit(decision: decision, adjustments: adjustments(of: photo)))
        show(target)
        show(target + 1)
    }

    // MARK: Actions

    /// Même chemin pour le clavier, les menus et les boutons.
    func perform(_ action: ShortcutAction) {
        guard isOpen, !finishing else { return }
        if showingHelp {
            if action == .help { showingHelp = false }
            return
        }
        // Pendant un recadrage, rien d'autre ne bouge.
        if cropDraft != nil {
            if action == .crop { cancelCrop() }
            return
        }
        switch action {
        case .delete: decide(.delete)
        case .keepJPG: decide(.keepJPG)
        case .keepJPGAndRAF: decide(.keepJPGAndRAF)
        case .clearDecision: clearDecision()
        case .previous: show(index - 1)
        case .next: show(index + 1)
        case .zoom: toggleZoom()
        case .compare: toggleCompare()
        case .edit: toggleEdit()
        case .crop: startCrop()
        case .blackAndWhite: adjust { $0.blackAndWhite.toggle() }
        case .showOriginal: showingOriginal.toggle()
        case .copySettings: if photo != nil { clipboard = adjustments }
        case .pasteSettings:
            // Le cadre reste propre à chaque photo.
            if let clipboard { adjust { $0 = $0.withTones(of: clipboard) } }
        case .undo: undo()
        case .redo: redo()
        case .finish: if !decisions.isEmpty { finishing = true }
        case .help: showingHelp = true
        }
    }

    /// Ferme ce qui est ouvert. Rend `false` s'il n'y avait rien à fermer.
    func escape() -> Bool {
        if showingHelp {
            showingHelp = false
        } else if cropDraft != nil {
            cancelCrop()
        } else if editing {
            editing = false
        } else {
            return false
        }
        return true
    }

    private func toggleEdit() {
        if comparing { toggleCompare() }
        editing.toggle()
    }

    private func resetModes() {
        editing = false
        cropDraft = nil
        showingOriginal = false
        showingHelp = false
        finishing = false
        gesture = nil
        history = EditHistory()
    }

    // MARK: Retouche

    /// Retouche de la photo courante.
    var adjustments: Adjustments { photo.map(adjustments(of:)) ?? Adjustments() }

    func adjustments(of photo: Photo) -> Adjustments { edits[photo.id] ?? Adjustments() }

    /// Ce que le volet de la photo `photo` doit montrer.
    func displayedAdjustments(of photo: Photo) -> Adjustments {
        guard photo.id == self.photo?.id else { return adjustments(of: photo) }
        if var draft = cropDraft {
            // Pendant le recadrage on voit la photo entière.
            draft.crop = nil
            return draft
        }
        return showingOriginal ? adjustments(of: photo).geometry : adjustments(of: photo)
    }

    func adjust(_ body: (inout Adjustments) -> Void) {
        guard let photo else { return }
        var edit = PhotoEdit(decision: decisions[photo.id], adjustments: adjustments(of: photo))
        body(&edit.adjustments)
        change(photo, to: edit)
    }

    func resetAdjustments() {
        adjust { $0 = Adjustments() }
    }

    /// Entre les deux, les changements d'un curseur ne font qu'une annulation.
    func beginGesture() {
        gestureCount += 1
        gesture = gestureCount
    }

    func endGesture() {
        gesture = nil
    }

    // MARK: Recadrage

    private func startCrop() {
        guard let photo, cache.frame(photo.jpg.url, .screen) != nil else { return }
        if comparing { toggleCompare() }
        zoomCenter = nil
        showingOriginal = false
        cropRatio = .free
        cropPivoted = false
        editing = true
        cropDraft = adjustments(of: photo)
    }

    /// Taille de la photo courante avant recadrage.
    var cropFrameSize: CGSize? {
        guard let draft = cropDraft, let url, let frame = cache.frame(url, .screen) else { return nil }
        return Framing.frameSize(of: frame.displaySize, draft)
    }

    func setCropRatio(_ ratio: Framing.Ratio) {
        cropRatio = ratio
        cropPivoted = false
        applyCropRatio()
    }

    func pivotCrop() {
        cropPivoted.toggle()
        applyCropRatio()
    }

    private func applyCropRatio() {
        guard let size = cropFrameSize, let ratio = cropRatio.value(for: size, pivoted: cropPivoted)
        else { return }
        cropDraft?.crop = Framing.centered(ratio: ratio, in: size)
    }

    func rotateCrop() {
        guard let draft = cropDraft else { return }
        cropDraft?.rotation = (draft.rotation + 1) % 4
        cropDraft?.crop = draft.crop.map(Framing.rotatedClockwise)
    }

    func resetCrop() {
        cropDraft?.rotation = 0
        cropDraft?.straighten = 0
        cropDraft?.crop = nil
        cropRatio = .free
    }

    func commitCrop() {
        guard var draft = cropDraft else { return }
        cropDraft = nil
        if draft.crop == Framing.full { draft.crop = nil }
        adjust { $0 = draft }
    }

    func cancelCrop() {
        cropDraft = nil
    }

    // MARK: Historique et enregistrement

    private func clearDecision() {
        guard let photo, decisions[photo.id] != nil else { return }
        change(photo, to: PhotoEdit(adjustments: adjustments(of: photo)))
    }

    private func change(_ photo: Photo, to new: PhotoEdit) {
        let old = PhotoEdit(decision: decisions[photo.id], adjustments: adjustments(of: photo))
        guard new != old else { return }
        history.record(id: photo.id, before: old, after: new, gesture: gesture)
        write(new, to: photo)
    }

    private func undo() {
        if let change = history.undo() { restore(change.before, id: change.id) }
    }

    private func redo() {
        if let change = history.redo() { restore(change.after, id: change.id) }
    }

    /// Montre la photo concernée : on voit ce qu'on annule.
    private func restore(_ edit: PhotoEdit, id: String) {
        guard let target = photos.firstIndex(where: { $0.id == id }) else { return }
        write(edit, to: photos[target])
        show(target)
    }

    private func write(_ edit: PhotoEdit, to photo: Photo) {
        decisions[photo.id] = edit.decision
        edits[photo.id] = edit.adjustments.isNeutral ? nil : edit.adjustments
        do {
            try store?.set(edit.decision, adjustments: edit.adjustments, for: photo)
            saveError = nil
        } catch {
            saveError = "Choix non enregistrés : \(error.localizedDescription)"
        }
    }

    func toggleZoom() {
        guard cropDraft == nil else { return }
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
