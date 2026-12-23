import AppKit
import SwiftUI

// The cards and rows of Settings' SwiftUI blocks (profiles, extensions, shortcuts, …), drawn as SettingsFormView draws
// the rest.

extension Color {
    /// The system's accent colour, as every macOS app shows it (bug-1772).
    static let settingsAccent = Color(nsColor: .controlAccentColor)
    static let settingsHairline = Color(nsColor: SettingsPalette.hairline)
}

extension View {
    /// The macOS switch in Dia's size, in the system's accent colour (bug-1772).
    func settingsSwitch() -> some View { toggleStyle(.switch).controlSize(.mini) }

    func settingsCardLook() -> some View {
        frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous).fill(Color(nsColor: SettingsPalette.card)))
            .overlay(RoundedRectangle(cornerRadius: SettingsMetrics.cardCorner, style: .continuous)
                .strokeBorder(Color(nsColor: SettingsPalette.cardEdge), lineWidth: 1))
    }
}

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View { VStack(spacing: 0) { content }.settingsCardLook() }
}

/// One card row: label on the left, control on the right.
struct SettingsCardRow<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            leading
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, SettingsMetrics.cardRowInset)
        .padding(.vertical, 8)
        .frame(minHeight: SettingsMetrics.cardRowHeight)
    }
}

/// The coloured tile before a row's name, as SettingsTileView draws it.
struct SettingsIcon: View {
    let symbol: String
    let color: Color
    init(_ symbol: String, _ color: SettingsRow.Tile.Color) {
        self.symbol = symbol
        self.color = Color(nsColor: color.nsColor)
    }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color))
            .accessibilityHidden(true)
    }
}

/// A row's icon, its name and the line under it.
struct SettingsRowName: View {
    let title: String
    let detail: String
    let icon: SettingsIcon
    init(_ title: String, detail: String = "", icon: SettingsIcon) {
        self.title = title
        self.detail = detail
        self.icon = icon
    }
    var body: some View {
        icon
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13)).fixedSize()
            if !detail.isEmpty {
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(detail)
            }
        }
    }
}

/// Hairline between card rows.
struct SettingsCardDivider: View {
    var body: some View {
        Rectangle().fill(Color.settingsHairline)
            .frame(height: 0.5)
            .padding(.horizontal, SettingsMetrics.cardRowInset)
    }
}

/// The bold title over a card.
struct SettingsHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 13, weight: .bold))
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.bottom, 6)
    }
}

/// 11 pt secondary note under a card.
struct SettingsFootnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(.secondary)
            .padding(.leading, SettingsMetrics.cardRowInset)
            .padding(.top, 8)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A row with a line under its name. `below` holds what belongs to it: a count, a field.
struct SettingsPlainRow<Trailing: View, Below: View>: View {
    let title: String
    let detail: String
    let icon: SettingsIcon?
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let below: Below

    init(_ title: String, detail: String, icon: SettingsIcon? = nil, @ViewBuilder trailing: () -> Trailing,
         @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self.trailing = trailing()
        self.below = below()
    }

    var body: some View {
        SettingsCardRow {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if !detail.isEmpty {
                    Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                below.font(.system(size: 11))
            }
        } trailing: { trailing }
    }
}

/// A plain row whose control is a switch.
struct SettingsToggleRow<Below: View>: View {
    let title: String
    let detail: String
    let icon: SettingsIcon?
    @Binding var isOn: Bool
    @ViewBuilder let below: Below

    init(_ title: String, detail: String = "", icon: SettingsIcon? = nil, isOn: Binding<Bool>, @ViewBuilder below: () -> Below = { EmptyView() }) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self._isOn = isOn
        self.below = below()
    }

    var body: some View {
        SettingsPlainRow(title, detail: detail, icon: icon, trailing: { Toggle(title, isOn: $isOn).settingsSwitch().labelsHidden() }, below: { below })
    }
}
