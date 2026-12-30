import Foundation
import os

/// Errors as people should read them: a short sentence and a short code, e.g. "No internet connection. (-1009)".
/// Apple's full answer goes to the log only.
public enum ErrorText {
    private static let log = Logger(subsystem: "AppSales", category: "error")

    public static func short(_ error: any Error) -> String {
        log.error("\(String(describing: error), privacy: .public)")
        let (message, code) = parts(error)
        return code.map { "\(message) (\($0))" } ?? message
    }

    /// Cancelled, e.g. because the view went away: nothing to show.
    public static func isCancellation(_ error: any Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    /// A network hiccup that usually passes on its own: timed out (-1001), connection lost (-1005), host not
    /// reachable for a moment.
    public static func isTransient(_ error: any Error) -> Bool {
        switch (error as? URLError)?.code {
        case .timedOut, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed: true
        default: false
        }
    }

    static func parts(_ error: any Error) -> (message: String, code: String?) {
        switch error {
        case ASCError.http(let status, _):
            return (http(status), "HTTP \(status)")
        case let failure as URLError:
            return (network(failure.code), "\(failure.code.rawValue)")
        case is DecodingError:
            return (String(localized: "Apple's answer couldn't be read."), nil)
        default:
            let error = error as NSError
            return (String(localized: "Something went wrong."), "\(error.domain.split(separator: ".").last ?? "") \(error.code)")
        }
    }

    private static func http(_ status: Int) -> String {
        switch status {
        case 401: String(localized: "Apple didn't accept the key. Check the Issuer ID, the Key ID and the .p8 file.")
        case 403: String(localized: "The key doesn't have the rights for this.")
        case 429: String(localized: "Apple is getting too many requests. Try again in a few minutes.")
        case 500...: String(localized: "App Store Connect isn't answering right now. Try again later.")
        default: String(localized: "Apple answered with an error.")
        }
    }

    private static func network(_ code: URLError.Code) -> String {
        switch code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            String(localized: "No internet connection.")
        case .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            String(localized: "Apple can't be reached right now.")
        default:
            String(localized: "The connection failed.")
        }
    }
}
