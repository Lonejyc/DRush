import AppKit
import DerushCore
import SwiftUI

/// Choix de la carte, des dates et du dossier de destination.
struct OpeningView: View {
    let viewer: Viewer

    @State private var cards: [Card] = []
    @State private var card: Card?
    @State private var scan: ScanResult?
    @State private var scanError: String?
    @State private var days: Set<Day> = []
    @State private var destination: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if cards.isEmpty {
                ContentUnavailableView(
                    "Aucune carte", systemImage: "sdcard",
                    description: Text("Insérez une carte SD contenant un dossier DCIM."))
            } else {
                Picker("Carte", selection: $card) {
                    ForEach(cards) { Text($0.name).tag(Card?.some($0)) }
                }
                dates
                HStack {
                    Button("Dossier de destination…", action: chooseDestination)
                    Text(destination?.path(percentEncoded: false) ?? "Aucun dossier choisi")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                Button("Commencer le tri", action: start)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(days.isEmpty || destination == nil)
            }
        }
        .padding(24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: detectCards)
        .onReceive(volumes(NSWorkspace.didMountNotification)) { _ in detectCards() }
        .onReceive(volumes(NSWorkspace.didUnmountNotification)) { _ in detectCards() }
        .task(id: card) { await scanCard() }
    }

    @ViewBuilder private var dates: some View {
        if let scan {
            if scan.photos.isEmpty {
                Text("Aucune photo sur cette carte.")
            } else {
                Text("Dates de prise de vue").font(.headline)
                List(scan.days, id: \.day) { item in
                    Toggle(isOn: Binding(
                        get: { days.contains(item.day) },
                        set: { if $0 { days.insert(item.day) } else { days.remove(item.day) } }
                    )) {
                        Text("\(label(item.day))  —  \(item.count) photo\(item.count > 1 ? "s" : "")")
                    }
                }
                .frame(minHeight: 200)
            }
            if scan.orphanRAFCount > 0 {
                Label(
                    "\(scan.orphanRAFCount) RAF sans JPG : non affichés, jamais touchés.",
                    systemImage: "info.circle")
            }
        } else if let scanError {
            Label(scanError, systemImage: "exclamationmark.triangle")
        } else {
            ProgressView("Lecture de la carte…")
        }
    }

    private func volumes(_ name: Notification.Name) -> NotificationCenter.Publisher {
        NSWorkspace.shared.notificationCenter.publisher(for: name)
    }

    private func detectCards() {
        cards = Card.mounted()
        if card == nil || !cards.contains(card!) { card = cards.first }
        #if DEBUG
        if let name = Self.testCard { card = cards.first { $0.name == name } }
        #endif
    }

    private func scanCard() async {
        scan = nil
        scanError = nil
        days = []
        guard let root = card?.root else { return }
        do {
            let result = try await Task.detached { try CardScanner.scan(root: root) }.value
            guard !Task.isCancelled else { return }
            scan = result
            days = Set(result.days.prefix(1).map(\.day))
            #if DEBUG
            // Essais sans boîtes de dialogue : toutes les dates, puis le tri directement.
            if Self.testCard != nil, let path = ProcessInfo.processInfo.environment["PHOTODERUSH_DEST"] {
                days = Set(result.days.map(\.day))
                destination = URL(filePath: path, directoryHint: .isDirectory)
                start()
            }
            #endif
        } catch {
            scanError = "Lecture impossible : \(error.localizedDescription)"
        }
    }

    #if DEBUG
    private static var testCard: String? { ProcessInfo.processInfo.environment["PHOTODERUSH_CARD"] }
    #endif

    private func label(_ day: Day) -> String {
        let date = Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day))
        return date?.formatted(.dateTime.weekday(.wide).day().month(.wide).year()
            .locale(Locale(identifier: "fr_FR"))) ?? day.description
    }

    private func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choisir"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        // Une destination sur la carte elle-même ne sauvegarderait rien.
        if let root = card?.root, url.path.hasPrefix(root.path + "/") || url.path == root.path {
            let alert = NSAlert()
            alert.messageText = "Choisissez un dossier hors de la carte."
            alert.runModal()
        } else {
            destination = url
        }
    }

    private func start() {
        guard let scan, let destination else { return }
        viewer.open(scan.photos(on: days), destination: destination, cardID: card?.id)
    }
}
