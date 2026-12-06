import Foundation
import IDevice
import LocSpoofCore

/// What the UI shows about the connection.
struct SessionSnapshot: Equatable {
    var connected = false
    /// nil = not known yet.
    var ddiMounted: Bool?
    var activeLocation: Coordinate?
    /// Short text while something is in progress ("Verbinden…").
    var activity: String?
    /// "10.7.0.1:49152 (Bonjour)".
    var endpoint: String?
    /// Problem while keeping the location alive in the background.
    var warning: String?
}

/// One long-running connection to the iPhone's own developer services:
/// RPPairing tunnel → (DDI mount if needed) → DVT remote server → LocationSimulation.
///
/// The simulated location only lasts while this connection stays open, so the
/// session keeps the handles alive and re-sends the location every few seconds.
/// All idevice calls run on one serial queue.
final class DeviceSession {
    private let queue = DispatchQueue(label: "locspoof.session", qos: .userInitiated)
    private let pairingFileURL: URL
    private let onSnapshot: (SessionSnapshot) -> Void

    // idevice handles (only touched on `queue`).
    private var adapter: OpaquePointer?
    private var handshake: OpaquePointer?
    private var remoteServer: OpaquePointer?
    private var locationSimulation: OpaquePointer?

    private var settings = ConnectionSettings()
    private var resolvedPort: UInt16?
    private var pinned: Coordinate?
    private var resendTimer: DispatchSourceTimer?
    private var lastReconnectAttempt = Date.distantPast
    private var snapshot = SessionSnapshot()

    private static let resendInterval: TimeInterval = 4
    private static let reconnectBackoff: TimeInterval = 8
    private static let tunnelHostname = "LocSpoof"

    /// `onSnapshot` is always called on the main thread.
    init(pairingFileURL: URL, onSnapshot: @escaping (SessionSnapshot) -> Void) {
        self.pairingFileURL = pairingFileURL
        self.onSnapshot = onSnapshot
    }

    deinit {
        resendTimer?.cancel()
        closeHandles()
    }

    // MARK: Public API (completions run on the main thread)

    func connect(settings: ConnectionSettings, completion: @escaping (SessionError?) -> Void) {
        queue.async {
            self.settings = settings
            let error = self.capture { try self.establish() }
            self.finish(error, completion)
        }
    }

    func setLocation(_ coordinate: Coordinate, settings: ConnectionSettings, completion: @escaping (SessionError?) -> Void) {
        queue.async {
            self.settings = settings
            let error = self.capture {
                if self.locationSimulation == nil {
                    try self.establish()
                }
                do {
                    try self.send(coordinate)
                } catch {
                    // The connection may have gone stale (app was in the background, VPN reconnected…).
                    try self.establish()
                    try self.send(coordinate)
                }
                self.pinned = coordinate
                self.startResendTimer()
                self.publish {
                    $0.activeLocation = coordinate
                    $0.warning = nil
                }
            }
            self.finish(error, completion)
        }
    }

    func restoreRealLocation(settings: ConnectionSettings, completion: @escaping (SessionError?) -> Void) {
        queue.async {
            self.settings = settings
            self.stopResendTimer()
            self.pinned = nil
            let error = self.capture {
                if let simulation = self.locationSimulation,
                   FFI.take(location_simulation_clear(simulation), context: "Locatie wissen") == nil {
                    return
                }
                // No (working) connection: reconnect and clear explicitly.
                try self.establish()
                guard let simulation = self.locationSimulation else {
                    throw SessionError(stage: .location, message: "Geen locatiedienst beschikbaar")
                }
                try FFI.check(location_simulation_clear(simulation), stage: .location, context: "Locatie wissen")
            }
            self.publish {
                $0.activeLocation = nil
                $0.warning = nil
            }
            self.finish(error, completion)
        }
    }

    /// Closes the connection when no location is active (e.g. when the app goes to the background).
    func disconnectIfIdle() {
        queue.async {
            guard self.pinned == nil else { return }
            self.closeHandles()
            self.publish { $0.connected = false }
        }
    }

    /// Checks whether LocalDevVPN routes the tunnel IP. Runs independently of the session queue.
    static func checkVPN(settings: ConnectionSettings, completion: @escaping (TunnelProbe.Result, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let (port, source) = Self.resolvePort(settings: settings)
            let result = TunnelProbe.check(ip: settings.targetIP, port: port)
            let endpoint = "\(settings.targetIP):\(port) (\(source))"
            DispatchQueue.main.async { completion(result, endpoint) }
        }
    }

    // MARK: Connection setup (on queue)

    private func establish() throws {
        closeHandles()
        publish {
            $0.connected = false
            $0.activity = "Verbinden…"
        }

        guard FileManager.default.fileExists(atPath: pairingFileURL.path) else {
            throw SessionError(stage: .pairingFile, message: "Er is nog geen pairing-bestand geïmporteerd.")
        }
        guard ConnectionSettings.isValidIPv4(settings.targetIP) else {
            throw SessionError(stage: .vpn, message: "Ongeldig tunnel-IP: \(settings.targetIP)")
        }

        let (port, source) = Self.resolvePort(settings: settings)
        resolvedPort = port
        publish { $0.endpoint = "\(self.settings.targetIP):\(port) (\(source))" }

        try openTunnel()

        publish { $0.activity = "Developer Disk Image controleren…" }
        if ddiIsMounted() != true {
            do {
                try mountDDI()
                try openTunnel() // new RSD handshake so the freshly mounted services are listed
            } catch let mountError as SessionError {
                // Maybe it was mounted after all (status query failed); try the service before giving up.
                if (try? openTunnel()) != nil, (try? openLocationService()) != nil {
                    publish {
                        $0.ddiMounted = true
                        $0.connected = true
                        $0.activity = nil
                    }
                    return
                }
                publish { $0.ddiMounted = false }
                throw mountError
            }
        }
        publish { $0.ddiMounted = true }

        publish { $0.activity = "Locatiedienst openen…" }
        try openLocationService()
        publish {
            $0.connected = true
            $0.activity = nil
        }
    }

    private static func resolvePort(settings: ConnectionSettings) -> (UInt16, String) {
        if let manual = settings.portOverride {
            return (manual, "handmatig")
        }
        if let found = RemotePairingPortFinder.find() {
            return (found, "Bonjour")
        }
        return (ConnectionSettings.fallbackPort, "standaardpoort")
    }

    private func openTunnel() throws {
        closeHandles()
        let port = resolvedPort ?? ConnectionSettings.fallbackPort

        var pairing: OpaquePointer?
        try FFI.check(
            pairingFileURL.path.withCString { rp_pairing_file_read($0, &pairing) },
            stage: .pairingFile, context: "Pairing-bestand lezen")
        guard let pairing else {
            throw SessionError(stage: .pairingFile, message: "Pairing-bestand kon niet gelezen worden")
        }
        defer { rp_pairing_file_free(pairing) }

        guard var address = FFI.socketAddress(ip: settings.targetIP, port: port) else {
            throw SessionError(stage: .vpn, message: "Ongeldig tunnel-IP: \(settings.targetIP)")
        }

        var newAdapter: OpaquePointer?
        var newHandshake: OpaquePointer?
        let error = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                tunnel_create_rppairing(
                    socketAddress,
                    socklen_t(MemoryLayout<sockaddr_in>.size),
                    Self.tunnelHostname,
                    pairing,
                    nil,
                    nil,
                    &newAdapter,
                    &newHandshake)
            }
        }

        if let message = FFI.take(error, context: "Tunnel naar \(settings.targetIP):\(port)") {
            if let newHandshake { rsd_handshake_free(newHandshake) }
            if let newAdapter { adapter_free(newAdapter) }
            // Tell "VPN off" apart from other tunnel problems.
            let stage: FailureStage = TunnelProbe.check(ip: settings.targetIP, port: port) == .unreachable ? .vpn : .tunnel
            throw SessionError(stage: stage, message: message)
        }
        guard let newAdapter, let newHandshake else {
            if let newHandshake { rsd_handshake_free(newHandshake) }
            if let newAdapter { adapter_free(newAdapter) }
            throw SessionError(stage: .tunnel, message: "Tunnel gaf geen geldige verbinding terug")
        }
        adapter = newAdapter
        handshake = newHandshake
    }

    // MARK: Developer Disk Image

    /// true = mounted, false = not mounted, nil = could not be determined.
    private func ddiIsMounted() -> Bool? {
        guard let adapter, let handshake else { return nil }
        var anyQuerySucceeded = false

        var installed: UnsafeMutablePointer<InstalledCryptexC>?
        if FFI.take(cryptexd_installed_ddi(adapter, handshake, &installed), context: "cryptexd") == nil {
            anyQuerySucceeded = true
            if let installed {
                cryptexd_free_installed_cryptex(installed)
                return true
            }
        }

        var mounter: OpaquePointer?
        if FFI.take(image_mounter_connect_rsd(adapter, handshake, &mounter), context: "image mounter") == nil,
           let mounter {
            defer { image_mounter_free(mounter) }
            var devices: UnsafeMutablePointer<plist_t?>?
            var count = 0
            if FFI.take(image_mounter_copy_devices(mounter, &devices, &count), context: "mounted images") == nil {
                anyQuerySucceeded = true
                if let devices {
                    for index in 0..<count {
                        if let node = devices[index] { plist_free(node) }
                    }
                    // The small pointer array itself has no matching free function in the FFI; it is left alone.
                }
                if count > 0 { return true }
            }
        }

        return anyQuerySucceeded ? false : nil
    }

    private func mountDDI() throws {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let order = DDIMountMethod.attemptOrder(majorVersion: version.majorVersion, minorVersion: version.minorVersion)
        var problems: [String] = []
        var onlyDownloadFailures = true

        for method in order {
            do {
                try DDIFiles.ensureDownloaded(for: method) { text in
                    self.publish { $0.activity = text }
                }
            } catch {
                problems.append("\(method.displayName) downloaden: \(error.localizedDescription)")
                continue
            }

            onlyDownloadFailures = false
            publish { $0.activity = "\(method.displayName) mounten…" }
            do {
                if adapter == nil || handshake == nil { try openTunnel() }
                try mount(method)
                return
            } catch {
                problems.append("\(method.displayName): \(error.localizedDescription)")
                // A failed attempt can leave the tunnel unusable; start fresh for the next method.
                try? openTunnel()
            }
        }

        throw SessionError(stage: onlyDownloadFailures ? .ddiDownload : .ddiMount,
                           message: problems.joined(separator: "\n"))
    }

    private func mount(_ method: DDIMountMethod) throws {
        guard let adapter, let handshake else {
            throw SessionError(stage: .ddiMount, message: "Geen tunnel")
        }

        switch method {
        case .cryptex:
            var assets: OpaquePointer?
            try FFI.check(
                DDIFiles.directory(for: .cryptex).path.withCString { cryptex1_assets_load($0, &assets) },
                stage: .ddiMount, context: "Cryptex-bestanden laden")
            guard let assets else {
                throw SessionError(stage: .ddiMount, message: "Cryptex-bestanden niet geladen")
            }
            defer { cryptex1_assets_free(assets) }
            try FFI.check(cryptexd_install_ddi(adapter, handshake, assets, nil),
                          stage: .ddiMount, context: "Cryptex DDI installeren")

        case .personalized:
            let image = try Data(contentsOf: DDIFiles.fileURL("Image.dmg", method: .personalized), options: .alwaysMapped)
            let trustCache = try Data(contentsOf: DDIFiles.fileURL("Image.dmg.trustcache", method: .personalized))
            let manifest = try Data(contentsOf: DDIFiles.fileURL("BuildManifest.plist", method: .personalized))
            let chipID = try uniqueChipID(adapter: adapter, handshake: handshake)

            var mounter: OpaquePointer?
            try FFI.check(image_mounter_connect_rsd(adapter, handshake, &mounter),
                          stage: .ddiMount, context: "Image mounter verbinden")
            guard let mounter else {
                throw SessionError(stage: .ddiMount, message: "Image mounter niet beschikbaar")
            }
            defer { image_mounter_free(mounter) }

            let error = image.withUnsafeBytes { imageBytes in
                trustCache.withUnsafeBytes { trustBytes in
                    manifest.withUnsafeBytes { manifestBytes in
                        image_mounter_mount_personalized_rsd(
                            mounter, adapter, handshake,
                            imageBytes.bindMemory(to: UInt8.self).baseAddress, imageBytes.count,
                            trustBytes.bindMemory(to: UInt8.self).baseAddress, trustBytes.count,
                            manifestBytes.bindMemory(to: UInt8.self).baseAddress, manifestBytes.count,
                            nil,
                            chipID)
                    }
                }
            }
            try FFI.check(error, stage: .ddiMount, context: "Personalized DDI mounten")
        }
    }

    private func uniqueChipID(adapter: OpaquePointer, handshake: OpaquePointer) throws -> UInt64 {
        var lockdown: OpaquePointer?
        try FFI.check(lockdownd_connect_rsd(adapter, handshake, &lockdown),
                      stage: .ddiMount, context: "lockdownd verbinden")
        guard let lockdown else {
            throw SessionError(stage: .ddiMount, message: "lockdownd niet beschikbaar")
        }
        defer { lockdownd_client_free(lockdown) }

        var value: plist_t?
        try FFI.check(lockdownd_get_value(lockdown, "UniqueChipID", nil, &value),
                      stage: .ddiMount, context: "UniqueChipID opvragen")
        guard let value else {
            throw SessionError(stage: .ddiMount, message: "UniqueChipID ontbreekt")
        }
        defer { plist_free(value) }

        var chipID: UInt64 = 0
        plist_get_uint_val(value, &chipID)
        guard chipID != 0 else {
            throw SessionError(stage: .ddiMount, message: "UniqueChipID is leeg")
        }
        return chipID
    }

    // MARK: Location service

    private func openLocationService() throws {
        guard let adapter, let handshake else {
            throw SessionError(stage: .instruments, message: "Geen tunnel")
        }
        var server: OpaquePointer?
        try FFI.check(remote_server_connect_rsd(adapter, handshake, &server),
                      stage: .instruments, context: "Instruments-server verbinden")
        guard let server else {
            throw SessionError(stage: .instruments, message: "Instruments-server niet beschikbaar")
        }

        var simulation: OpaquePointer?
        if let message = FFI.take(location_simulation_new(server, &simulation), context: "LocationSimulation openen") {
            remote_server_free(server)
            throw SessionError(stage: .instruments, message: message)
        }
        guard let simulation else {
            remote_server_free(server)
            throw SessionError(stage: .instruments, message: "LocationSimulation niet beschikbaar")
        }
        // The simulation handle borrows the server, so both stay alive together.
        remoteServer = server
        locationSimulation = simulation
    }

    private func send(_ coordinate: Coordinate) throws {
        guard let simulation = locationSimulation else {
            throw SessionError(stage: .location, message: "Niet verbonden")
        }
        try FFI.check(location_simulation_set(simulation, coordinate.latitude, coordinate.longitude),
                      stage: .location, context: "Locatie zetten")
    }

    // MARK: Keep-alive

    private func startResendTimer() {
        stopResendTimer()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Self.resendInterval, repeating: Self.resendInterval, leeway: .milliseconds(500))
        timer.setEventHandler { [weak self] in self?.resendTick() }
        timer.resume()
        resendTimer = timer
    }

    private func stopResendTimer() {
        resendTimer?.cancel()
        resendTimer = nil
    }

    private func resendTick() {
        guard let coordinate = pinned else { return }
        if locationSimulation != nil, (try? send(coordinate)) != nil {
            return
        }

        // Connection lost: reconnect, but not more often than every few seconds.
        closeHandles()
        publish { $0.connected = false }
        guard Date().timeIntervalSince(lastReconnectAttempt) >= Self.reconnectBackoff else { return }
        lastReconnectAttempt = Date()

        do {
            try establish()
            try send(coordinate)
            publish { $0.warning = nil }
        } catch let error as SessionError {
            publish {
                $0.activity = nil
                $0.warning = "Verbinding kwijt, opnieuw proberen… (\(error.advice.title))"
            }
        } catch {
            publish {
                $0.activity = nil
                $0.warning = "Verbinding kwijt, opnieuw proberen…"
            }
        }
    }

    // MARK: Helpers

    private func closeHandles() {
        if let locationSimulation { location_simulation_free(locationSimulation) }
        if let remoteServer { remote_server_free(remoteServer) }
        if let handshake { rsd_handshake_free(handshake) }
        if let adapter { adapter_free(adapter) }
        locationSimulation = nil
        remoteServer = nil
        handshake = nil
        adapter = nil
    }

    /// Runs `work` and converts any thrown error to a SessionError. On failure the connection is closed.
    private func capture(_ work: () throws -> Void) -> SessionError? {
        do {
            try work()
            return nil
        } catch {
            let sessionError = (error as? SessionError)
                ?? SessionError(stage: .location, message: error.localizedDescription)
            closeHandles()
            publish {
                $0.connected = false
                $0.activity = nil
            }
            return sessionError
        }
    }

    private func finish(_ error: SessionError?, _ completion: @escaping (SessionError?) -> Void) {
        DispatchQueue.main.async { completion(error) }
    }

    private func publish(_ change: (inout SessionSnapshot) -> Void) {
        change(&snapshot)
        let copy = snapshot
        DispatchQueue.main.async { self.onSnapshot(copy) }
    }
}
