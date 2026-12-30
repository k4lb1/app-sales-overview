import Foundation
import Testing
@testable import ASCKit

/// Errors are shown short: a sentence and a code, never Apple's whole answer.
struct ErrorTextTests {
    @Test func httpShowsStatusNotBody() {
        let text = ErrorText.short(ASCError.http(401, #"{"errors":[{"status":"401","detail":"long and technical"}]}"#))
        #expect(text.hasSuffix("(HTTP 401)"))
        #expect(!text.contains("errors"))
    }

    @Test func offlineShowsURLCode() {
        #expect(ErrorText.short(URLError(.notConnectedToInternet)).hasSuffix("(-1009)"))
    }

    @Test func cancellationIsNoError() {
        #expect(ErrorText.isCancellation(CancellationError()))
        #expect(ErrorText.isCancellation(URLError(.cancelled)))
        #expect(!ErrorText.isCancellation(URLError(.timedOut)))
    }

    @Test func timeoutIsTransient() {
        #expect(ErrorText.isTransient(URLError(.timedOut)))
        #expect(ErrorText.isTransient(URLError(.networkConnectionLost)))
        #expect(!ErrorText.isTransient(URLError(.notConnectedToInternet)))
        #expect(!ErrorText.isTransient(ASCError.http(401, "")))
    }
}
