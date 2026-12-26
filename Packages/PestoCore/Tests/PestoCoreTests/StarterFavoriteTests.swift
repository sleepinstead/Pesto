import Foundation
import PestoCore
import Testing

@Suite struct StarterFavoriteTests {
    @Test func everyoneIsOfferedTheSameEight() {
        #expect(StarterFavorite.all.map(\.name) == ["Gmail", "YouTube", "Calendar", "Drive", "Maps", "Notion", "Slack", "Figma"])
        #expect(StarterFavorite.all.allSatisfy { URL(string: $0.url)?.scheme == "https" })
    }
    @Test func onlyVisitedOnesAreTicked() {
        #expect(StarterFavorite.ticked(visited: []).isEmpty)
        #expect(StarterFavorite.ticked(visited: ["cta.gallery", "youtube.com", "team.slack.com", "notslack.com", "app.slack.com"]) == ["youtube", "slack"])
    }
    @Test func theFourMostVisitedAre() {
        let visited = ["figma.com", "notion.com", "mail.google.com", "drive.google.com", "youtube.com"]
        #expect(StarterFavorite.ticked(visited: visited) == ["figma", "notion", "gmail", "drive"])
    }
}
