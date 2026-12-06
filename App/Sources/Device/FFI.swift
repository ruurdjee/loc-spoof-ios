import Foundation
import IDevice
import LocSpoofCore

/// An error from one step of the device session, with the stage it happened in.
struct SessionError: Error, LocalizedError {
    let stage: FailureStage
    let message: String

    var errorDescription: String? { message }
    var advice: Advice { ErrorAdvisor.advice(stage: stage, message: message) }
}

enum FFI {
    /// Converts (and frees) an idevice error pointer. Returns nil when `error` is nil (success).
    static func take(_ error: UnsafeMutablePointer<IdeviceFfiError>?, context: String) -> String? {
        guard let error else { return nil }
        let detail: String
        if let cMessage = error.pointee.message {
            detail = String(cString: cMessage)
        } else {
            detail = "onbekende fout"
        }
        let code = error.pointee.code
        idevice_error_free(error)
        return "\(context): \(detail) (code \(code))"
    }

    /// Throws a `SessionError` when the FFI call returned an error.
    static func check(_ error: UnsafeMutablePointer<IdeviceFfiError>?, stage: FailureStage, context: String) throws {
        if let message = take(error, context: context) {
            throw SessionError(stage: stage, message: message)
        }
    }

    /// Builds an IPv4 socket address. Returns nil for an invalid address.
    static func socketAddress(ip: String, port: UInt16) -> sockaddr_in? {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        let ok = ip.withCString { inet_pton(AF_INET, $0, &address.sin_addr) }
        return ok == 1 ? address : nil
    }
}
