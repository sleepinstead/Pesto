import PestoCore
import Testing

struct PageCrashTests {
    @Test func aCrashSaysSoAndASleepingTabDoesNot() {
        for detail in ["crashed", "abnormal termination", "killed", "launch failed"] {
            #expect(PageCrash.message(kind: "terminated", detail: detail) == "Something went wrong while displaying this webpage.")
        }
        #expect(PageCrash.message(kind: "terminated", detail: "out of memory")?.contains("memory") == true)
        for detail in ["normal exit", "unknown", ""] { #expect(PageCrash.message(kind: "terminated", detail: detail) == nil) }
        for kind in ["unresponsive", "responsive", "loadError"] { #expect(PageCrash.message(kind: kind, detail: "crashed") == nil) }
    }
}
