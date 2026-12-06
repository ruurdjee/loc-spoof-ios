import SwiftUI
import CoreLocation
import LocSpoofCore

enum AppTab: Hashable {
    case setup, map, favorites
}

struct PresentedAdvice: Identifiable {
    let id = UUID()
    let advice: Advice
}

struct FocusRequest: Equatable {
    let id = UUID()
    let coordinate: Coordinate
}

enum VPNStatus: Equatable {
    case unknown
    case checking
    case active(endpoint: String)
    case activeNoService(endpoint: String)
    case inactive(endpoint: String)
}

/// App state. Used from the main thread only (SwiftUI views and main-queue callbacks).
final class AppModel: ObservableObject {
    @Published private(set) var snapshot = SessionSnapshot()
    @Published private(set) var hasPairingFile = PairingStore.exists
    @Published private(set) var favorites: [Favorite] = []
    @Published private(set) var isBusy = false
    @Published private(set) var vpnStatus = VPNStatus.unknown
    /// Last problem, shown on the Setup screen.
    @Published private(set) var lastAdvice: Advice?

    @Published var selectedTab: AppTab
    @Published var selectedCoordinate: Coordinate?
    @Published var focusRequest: FocusRequest?
    @Published var presentedAdvice: PresentedAdvice?

    @Published var targetIP: String {
        didSet { UserDefaults.standard.set(targetIP, forKey: Keys.targetIP) }
    }
    @Published var portText: String {
        didSet { UserDefaults.standard.set(portText, forKey: Keys.port) }
    }

    private enum Keys {
        static let targetIP = "targetIP"
        static let port = "portOverride"
    }

    private let favoritesStore: FavoritesStore
    private let keepAlive = BackgroundKeepAlive()
    private var session: DeviceSession!

    init() {
        let defaults = UserDefaults.standard
        targetIP = defaults.string(forKey: Keys.targetIP) ?? ConnectionSettings.defaultTargetIP
        portText = defaults.string(forKey: Keys.port) ?? ""
        favoritesStore = FavoritesStore(
            fileURL: URL.applicationSupportDirectory.appendingPathComponent("favorites.json"))
        favorites = favoritesStore.favorites
        selectedTab = PairingStore.exists ? .map : .setup
        session = DeviceSession(pairingFileURL: PairingStore.fileURL) { [weak self] snapshot in
            self?.apply(snapshot)
        }
    }

    // MARK: Settings

    var settingsProblem: String? {
        let ip = targetIP.trimmingCharacters(in: .whitespaces)
        if !ConnectionSettings.isValidIPv4(ip) {
            return "Tunnel-IP is geen geldig IPv4-adres (standaard: \(ConnectionSettings.defaultTargetIP))."
        }
        if case .failure(let error) = ConnectionSettings.parsePort(portText) {
            return error.errorDescription
        }
        return nil
    }

    var settings: ConnectionSettings {
        let ip = targetIP.trimmingCharacters(in: .whitespaces)
        let port = (try? ConnectionSettings.parsePort(portText).get()) ?? nil
        return ConnectionSettings(targetIP: ip, portOverride: port)
    }

    func resetConnectionSettings() {
        targetIP = ConnectionSettings.defaultTargetIP
        portText = ""
    }

    // MARK: Setup

    func importPairingFile(from url: URL) {
        do {
            try PairingStore.importFile(from: url)
            hasPairingFile = true
            lastAdvice = nil
            checkVPN()
        } catch {
            hasPairingFile = PairingStore.exists
            present(Advice(
                title: "Pairing-bestand niet geïmporteerd",
                steps: [
                    error.localizedDescription,
                    "Exporteer op je pc met iloader een nieuw bestand (Manage Pairing File → Export).",
                    "Zet het in iCloud Drive/OneDrive en kies het hier opnieuw.",
                ],
                technical: String(describing: error)))
        }
    }

    func reportImporterFailure(_ error: Error) {
        present(Advice(
            title: "Bestand kiezen mislukt",
            steps: ["Probeer het opnieuw en kies het bestand in de Bestanden-app."],
            technical: error.localizedDescription))
    }

    func checkVPN() {
        if let problem = settingsProblem {
            present(Advice(title: "Instellingen kloppen niet", steps: [problem], technical: ""))
            return
        }
        vpnStatus = .checking
        DeviceSession.checkVPN(settings: settings) { [weak self] result, endpoint in
            guard let self else { return }
            switch result {
            case .reachable: self.vpnStatus = .active(endpoint: endpoint)
            case .refused: self.vpnStatus = .activeNoService(endpoint: endpoint)
            case .unreachable: self.vpnStatus = .inactive(endpoint: endpoint)
            }
        }
    }

    func connect(silently: Bool = false) {
        guard !isBusy, hasPairingFile else { return }
        if let problem = settingsProblem {
            if !silently { present(Advice(title: "Instellingen kloppen niet", steps: [problem], technical: "")) }
            return
        }
        isBusy = true
        session.connect(settings: settings) { [weak self] error in
            guard let self else { return }
            self.isBusy = false
            self.handle(error, silently: silently)
        }
    }

    // MARK: Location

    func setLocation() {
        guard let coordinate = selectedCoordinate, !isBusy else { return }
        guard hasPairingFile else {
            selectedTab = .setup
            present(ErrorAdvisor.advice(stage: .pairingFile, message: "Geen pairing-bestand"))
            return
        }
        if let problem = settingsProblem {
            present(Advice(title: "Instellingen kloppen niet", steps: [problem], technical: ""))
            return
        }
        // Start the background keep-alive while we are still in the foreground.
        keepAlive.start()
        isBusy = true
        session.setLocation(coordinate, settings: settings) { [weak self] error in
            guard let self else { return }
            self.isBusy = false
            if error != nil && self.snapshot.activeLocation == nil {
                self.keepAlive.stop()
            }
            self.handle(error, silently: false)
            if error == nil && self.keepAlive.authorizationDenied {
                self.present(Advice(
                    title: "Locatie gezet, maar de app blijft niet actief op de achtergrond",
                    steps: [
                        "De nep-locatie werkt alleen zolang deze app draait.",
                        "Geef locatietoegang: Instellingen → Apps → LocSpoof → Locatie → \"Bij gebruik van app\" of \"Altijd\".",
                        "Zet daarna de locatie opnieuw.",
                    ],
                    technical: ""))
            }
        }
    }

    func restoreRealLocation() {
        guard !isBusy else { return }
        isBusy = true
        session.restoreRealLocation(settings: settings) { [weak self] error in
            guard let self else { return }
            self.isBusy = false
            self.keepAlive.stop()
            if let error {
                var steps = [
                    "Als de verbinding al verbroken was, heeft je iPhone de nep-locatie zelf al losgelaten.",
                    "Controleer dit in Apple Kaarten. Staat de nep-locatie er nog: zet LocalDevVPN aan en tik nogmaals op \"Echte locatie herstellen\".",
                    "Lukt dat niet: herstart je iPhone; daarna geldt altijd weer de echte locatie.",
                ]
                steps.append(contentsOf: error.advice.steps)
                self.present(Advice(title: "Herstellen niet bevestigd", steps: steps, technical: error.message))
            }
        }
    }

    // MARK: Favorites

    func addFavorite(named name: String) throws {
        guard let coordinate = selectedCoordinate else { return }
        try favoritesStore.add(name: name, coordinate: coordinate)
        favorites = favoritesStore.favorites
    }

    func deleteFavorites(at offsets: IndexSet) {
        for index in offsets where favorites.indices.contains(index) {
            try? favoritesStore.remove(id: favorites[index].id)
        }
        favorites = favoritesStore.favorites
    }

    func choose(_ favorite: Favorite) {
        selectedCoordinate = favorite.coordinate
        focusRequest = FocusRequest(coordinate: favorite.coordinate)
        selectedTab = .map
    }

    // MARK: Lifecycle

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if hasPairingFile && !snapshot.connected {
                connect(silently: true)
            }
        case .background:
            // Without an active location there is no reason to keep the tunnel open.
            session.disconnectIfIdle()
        default:
            break
        }
    }

    // MARK: Helpers

    private func apply(_ newSnapshot: SessionSnapshot) {
        snapshot = newSnapshot
        if newSnapshot.activeLocation == nil {
            keepAlive.stop()
        }
        if newSnapshot.connected {
            vpnStatus = .active(endpoint: newSnapshot.endpoint ?? targetIP)
        }
    }

    private func handle(_ error: SessionError?, silently: Bool) {
        guard let error else {
            lastAdvice = nil
            return
        }
        let advice = error.advice
        lastAdvice = advice
        if error.stage == .vpn {
            vpnStatus = .inactive(endpoint: snapshot.endpoint ?? targetIP)
        }
        if !silently {
            presentedAdvice = PresentedAdvice(advice: advice)
        }
    }

    private func present(_ advice: Advice) {
        presentedAdvice = PresentedAdvice(advice: advice)
    }
}

extension Coordinate {
    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}
