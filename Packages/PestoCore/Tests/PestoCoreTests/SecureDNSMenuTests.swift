import Testing
@testable import PestoCore

@Suite struct SecureDNSMenuTests {
    /// Each choice is in the menu once, each provider says where it sends lookups, and picking one reads back as itself.
    @Test func everyProviderOnceWithItsAddress() throws {
        let choices = SecureDNSMenu.choices
        #expect(choices.first?.choice == .automatic && choices.last?.choice == .custom)
        #expect(Set(choices.map(\.title)).count == choices.count)
        for provider in SecureDNSProvider.all {
            let item = try #require(choices.first { $0.choice == .provider(provider) })
            #expect(item.help == provider.template)
            #expect(SecureDNSPrefs(item.choice)?.choice == item.choice)
        }
        #expect(choices.first { $0.choice == .off }?.help.contains("plain text") == true)
    }
}
