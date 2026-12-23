import Foundation
import Testing
@testable import PestoCore

#if os(macOS)

struct ProcessExitTests {
    @Test func waitReturnsOnceTheProcessHasEndedAndAgainAfter() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "exit 3"]
        let ended = ProcessExit(process)
        try process.run()
        ended.wait()
        #expect(!process.isRunning)
        #expect(process.terminationStatus == 3)
        ended.wait()  // a second wait, as a defer after the normal path does, returns too
    }

    @Test func aKilledProcessEndsTheWait() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["30"]
        let ended = ProcessExit(process)
        try process.run()
        kill(process.processIdentifier, SIGKILL)
        ended.wait()
        #expect(process.terminationReason == .uncaughtSignal)
    }

    @Test func aProgramThatCantStartThrowsInsteadOfCrashing() throws {
        #expect(throws: (any Error).self) { try ProcessExit.status(of: "/no/such/program", []) }
        #expect(try ProcessExit.status(of: "/bin/sh", ["-c", "exit 3"]) == 3)
    }
}
#endif
