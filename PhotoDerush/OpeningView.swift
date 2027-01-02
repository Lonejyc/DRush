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
        HStack(spacing: 0) {
            brand
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if cards.isEmpty {
                        message("sdcard", "Aucune carte", "Insérez une carte SD contenant un dossier DCIM.")
                        Button("Actualiser", action: detectCards).buttonStyle(DRButton())
                    } else {
                        cardPicker
                        dates
                        destinationField
                        startButton
                    }
                }
                .frame(maxWidth: 520)
                .padding(32)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
        }
        .font(DR.text(13))
        .foregroundStyle(DR.textPrimary)
        .onAppear(perform: detectCards)
        .onReceive(volumes(NSWorkspace.didMountNotification)) { _ in detectCards() }
        .onReceive(volumes(NSWorkspace.didUnmountNotification)) { _ in detectCards() }
        .task(id: card) { await scanCard() }
    }

    private var brand: some View {
        VStack(alignment: .leading, spacing: 16) {
            Logo()
            Text("Triez la carte, gardez l'essentiel.").foregroundStyle(DR.textSecondary)
            Spacer()
            Text("Pendant le tri").font(DR.text(12, .semibold)).foregroundStyle(DR.textTertiary)
            shortcut("Garder JPG + RAF", key(.keepJPGAndRAF))
            shortcut("Garder JPG", key(.keepJPG))
            shortcut("Supprimer", key(.delete))
            shortcut("N&B · Comparer · Zoom", "\(key(.blackAndWhite)) · \(key(.compare)) · \(key(.zoom))")
            shortcut("Photo précédente / suivante", "\(key(.previous)) \(key(.next))")
        }
        .padding(32)
        .padding(.top, 24)
        .frame(width: 340)
        .background(DR.surface)
        .overlay(alignment: .trailing) { DR.separator.frame(width: 1) }
    }

    private func key(_ action: ShortcutAction) -> String { viewer.shortcuts.label(action) }

    private func shortcut(_ title: String, _ key: String) -> some View {
        HStack {
            Text(title).font(DR.text(13))
            Spacer()
            Tag(text: key)
        }
    }

    private var cardPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption("Carte")
            HStack(spacing: 8) {
                Menu {
                    Picker("Carte", selection: $card) {
                        ForEach(cards) { Text($0.name).tag(Card?.some($0)) }
                    }
                    .pickerStyle(.inline)
                } label: {
                    HStack {
                        Label(card?.name ?? "", systemImage: "sdcard")
                        Spacer()
                        Image(systemName: "chevron.down")
                    }
                    .field()
                    .contentShape(.rect)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel("Carte")
                Button("Actualiser", action: detectCards).buttonStyle(DRButton())
            }
        }
    }

    @ViewBuilder private var dates: some View {
        if let scan {
            if scan.photos.isEmpty {
                message("photo", "Aucune photo sur cette carte.", "")
            } else {
                HStack {
                    caption("Dates à trier")
                    Spacer()
                    caption("\(scan.photos(on: days).count) photos sélectionnées")
                }
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(scan.days, id: \.day) { item in
                            Toggle(isOn: Binding(
                                get: { days.contains(item.day) },
                                set: { if $0 { days.insert(item.day) } else { days.remove(item.day) } }
                            )) {
                                HStack {
                                    Text(label(item.day)).font(DR.text(13, .medium))
                                    Spacer()
                                    Text("\(item.count) photo\(item.count > 1 ? "s" : "")")
                                        .foregroundStyle(DR.textSecondary)
                                }
                                .contentShape(.rect)
                            }
                            .toggleStyle(DRCheckbox())
                            .padding(12)
                            .overlay(alignment: .bottom) { DR.separator.frame(height: 1) }
                        }
                    }
                }
                // Une ligne fait 44 points ; au-delà de cinq dates, la liste défile.
                .frame(height: CGFloat(min(scan.days.count, 5)) * 44)
                .background(DR.surface, in: .rect(cornerRadius: 6))
            }
            if scan.orphanRAFCount > 0 {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("RAF sans JPG : non affichés, jamais touchés.").font(DR.text(13, .semibold))
                        Text("\(scan.orphanRAFCount) fichier(s) RAF sans JPG sur cette carte.")
                            .font(DR.text(13)).foregroundStyle(DR.textSecondary)
                    }
                }
                .field()
            }
        } else if let scanError {
            message("exclamationmark.triangle", "Lecture impossible", scanError)
        } else {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Lecture de la carte…")
            }
            .frame(maxWidth: .infinity, minHeight: 140)
        }
    }

    private var destinationField: some View {
        VStack(alignment: .leading, spacing: 8) {
            caption("Destination")
            HStack(spacing: 8) {
                Label(destination?.path(percentEncoded: false) ?? "Aucun dossier choisi", systemImage: "folder")
                    .foregroundStyle(destination == nil ? DR.textSecondary : DR.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .field()
                Button("Choisir…", action: chooseDestination)
                    .buttonStyle(DRButton())
                    .accessibilityLabel("Choisir le dossier de destination")
            }
        }
    }

    private var startButton: some View {
        Button(action: start) {
            HStack(spacing: 10) {
                Text("Commencer le tri").font(DR.title(14))
                Text("Entrée").font(DR.text(11))
            }
            .frame(maxWidth: .infinity, minHeight: 24)
        }
        .buttonStyle(DRButton(kind: .primary))
        .keyboardShortcut(.defaultAction)
        .disabled(days.isEmpty || destination == nil)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(DR.text(12, .semibold)).foregroundStyle(DR.textTertiary)
    }

    private func message(_ symbol: String, _ title: String, _ detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(DR.textSecondary)
            Text(title).font(DR.title(17))
            if !detail.isEmpty {
                Text(detail).foregroundStyle(DR.textSecondary).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140)
        .field()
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
        let text = date?.formatted(.dateTime.weekday(.wide).day().month(.wide).year()
            .locale(Locale(identifier: "fr_FR"))) ?? day.description
        return text.prefix(1).uppercased() + text.dropFirst()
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
        viewer.open(scan.photos(on: days), destination: destination, card: card)
    }
}

private extension View {
    /// Cadre des champs et des encarts.
    func field() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(DR.borderControl))
    }
}
