import SwiftUI

struct FilterListGroupCard<Rows: View>: View {
    let title: String
    let selected: Int
    let total: Int
    var icon: SettingsIcon?
    @State var isExpanded: Bool
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        let summary = "\(selected) of \(total) selected"
        SettingsCard {
            Button { withAnimation(.easeOut(duration: 0.16)) { isExpanded.toggle() } } label: {
                SettingsCardRow {
                    icon
                    SettingsWords(title: title)
                } trailing: {
                    Text("\(selected) of \(total)").textLine(13, 18).foregroundStyle(Color.settingsFaint).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.settingsFaint)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0)).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isExpanded ? "Expanded, " + summary : "Collapsed, " + summary)
            if isExpanded { rows() }
        }
    }
}
