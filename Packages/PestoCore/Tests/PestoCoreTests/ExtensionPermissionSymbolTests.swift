import PestoCore
import Testing

struct ExtensionPermissionSymbolTests {
    @Test(arguments: [
        ("Read and change all your data on all websites", "globe"), ("Manage your downloads", "arrow.down.to.line"),
        ("Read your browsing history", "clock"), ("Display notifications", "bell"),
        ("Communicate with cooperating native applications", "macwindow"), ("Etwas in einer anderen Sprache", "checkmark")
    ])
    func aPermissionGetsASymbolForWhatItReaches(_ line: String, _ symbol: String) {
        #expect(ExtensionPermissionSymbol.name(for: line) == symbol)
    }
}
