import Foundation
import Network

/// Finds the TCP port of the iPhone's own Remote Pairing service (`_remotepairing._tcp`)
/// via Bonjour. iOS picks this port dynamically, so a fixed port is only a fallback.
final class RemotePairingPortFinder {
    private let queue = DispatchQueue(label: "locspoof.portfinder")
    private var browser: NWBrowser?
    private var probe: NWConnection?
    private var probedEndpoint: NWEndpoint?
    private var probedIsLoopback = false
    private var result: UInt16?
    private var finished = false
    private let done = DispatchSemaphore(value: 0)

    /// Blocks the calling (background) thread for at most `timeout` seconds.
    /// Returns nil when nothing was found.
    static func find(timeout: TimeInterval = 4) -> UInt16? {
        let finder = RemotePairingPortFinder()
        finder.queue.async { finder.start() }
        _ = finder.done.wait(timeout: .now() + timeout)
        return finder.queue.sync {
            finder.finish()
            return finder.result
        }
    }

    private func start() {
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: "_remotepairing._tcp", domain: "local."), using: parameters)
        self.browser = browser

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self, !self.finished else { return }
            // Prefer the service seen on the loopback interface (that is this iPhone itself).
            let services = results.filter {
                if case .service = $0.endpoint { return true }
                return false
            }
            let loopback = services.first { result in result.interfaces.contains { $0.type == .loopback } }
            guard let chosen = loopback ?? services.first else { return }
            let isLoopback = loopback != nil
            // Only switch probes when upgrading to a loopback result.
            if self.probedEndpoint != nil && (self.probedIsLoopback || !isLoopback) { return }
            self.probedEndpoint = chosen.endpoint
            self.probedIsLoopback = isLoopback
            self.startProbe(to: chosen.endpoint, parameters: parameters)
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state { self?.finish() }
        }
        browser.start(queue: queue)
    }

    /// Resolves the service by opening (and immediately closing) a TCP connection to it.
    private func startProbe(to endpoint: NWEndpoint, parameters: NWParameters) {
        probe?.cancel()
        let connection = NWConnection(to: endpoint, using: parameters)
        probe = connection
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            guard let self, let connection, connection === self.probe, !self.finished else { return }
            switch state {
            case .ready, .waiting:
                if case .hostPort(_, let port)? = connection.currentPath?.remoteEndpoint, port.rawValue != 0 {
                    self.result = port.rawValue
                    self.finish()
                }
            case .failed:
                self.finish()
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func finish() {
        guard !finished else { return }
        finished = true
        browser?.cancel()
        probe?.cancel()
        done.signal()
    }
}

/// Checks whether the tunnel IP can be reached over TCP, i.e. whether LocalDevVPN routes it.
enum TunnelProbe {
    enum Result: Equatable {
        /// A TCP connection was made: VPN active and the service listens.
        case reachable
        /// The address answered with "connection refused": VPN active, but nothing on this port.
        case refused
        /// No answer at all: VPN most likely off.
        case unreachable
    }

    static func check(ip: String, port: UInt16, timeout: TimeInterval = 3) -> Result {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return .unreachable }
        let queue = DispatchQueue(label: "locspoof.tunnelprobe")
        let connection = NWConnection(host: NWEndpoint.Host(ip), port: nwPort, using: .tcp)
        let semaphore = DispatchSemaphore(value: 0)
        var outcome = Result.unreachable
        var signalled = false

        func complete(_ result: Result) {
            outcome = result
            if !signalled { signalled = true; semaphore.signal() }
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                complete(.reachable)
            case .waiting(let error), .failed(let error):
                if case .posix(let code) = error, code == .ECONNREFUSED {
                    complete(.refused)
                } else {
                    complete(.unreachable)
                }
            default:
                break
            }
        }
        connection.start(queue: queue)
        _ = semaphore.wait(timeout: .now() + timeout)
        connection.cancel()
        return queue.sync { outcome }
    }
}
