import SwiftUI

/// Air Traffic Control (Settings ▸ Links), Arc's: which links from other apps open in which space, and where the rest go.
/// Past Arc (bug-258): a Little Window destination gets a second menu that picks its space.
struct AirTrafficControlView: View {
    @Environment(SidebarStore.self) private var store
    let close: () -> Void
    @FocusState private var focusedRoute: UUID?

    var body: some View {
        @Bindable var store = store
        let routes = store.settings.linkRoutes
        SettingsSheetFrame("Air Traffic Control", about: "Open links from other apps in the space they belong to.", width: 560, close: close) {
            Button("New Route") { addRoute() }
        } content: {
            VStack(spacing: 0) {
                SettingsSheetList(isEmpty: routes.isEmpty, empty: "Add a route to open matching links from other apps in a chosen space.",
                                  newest: routes.last.flatMap { focusedRoute == $0.id ? $0.id : nil }) {
                    ForEach(routes) { route in
                        VStack(spacing: 0) {
                            if route.id != routes.first?.id { SettingsCardDivider() }
                            routeRow(route.id)
                        }
                        .id(route.id)
                    }
                }
                SettingsCardDivider()
                HStack(spacing: 8) {
                    SettingsWords(title: "Any other link")
                    Spacer(minLength: 8)
                    destinationPicker($store.settings.defaultLinkDestination)
                }
                .padding(.horizontal, 20).padding(.vertical, 14)
            }
        }
        // Arc opens the sheet with nothing focused; AppKit would select the first route's text.
        .onAppear { DispatchQueue.main.async { NSApp.keyWindow?.makeFirstResponder(nil) } }
    }

    private func routeRow(_ id: UUID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Link").textLine(13, 18, weight: .medium).frame(width: 52, alignment: .leading)
                SettingsMenuPicker("Match", options: LinkMatchStyle.allCases.map { ($0.label, $0) }, selection: binding(id, \.match))
                SettingsField(placeholder: "example.com", text: binding(id, \.text)).focused($focusedRoute, equals: id).accessibilityLabel("URL")
                SettingsIconButton("minus.circle", "Remove") { removeRoute(id) }
            }
            HStack(spacing: 8) {
                Text("Open in").textLine(13, 18, weight: .medium).frame(width: 52, alignment: .leading)
                destinationPicker(binding(id, \.destination))
                Spacer(minLength: 0)
            }
        }
        .padding(.leading, SettingsMetrics.cardRowInset).padding(.trailing, 8).padding(.vertical, 10)
    }

    /// Arc's destination menu: Most Recent Space and every space, then Little Window after a separator. With Little Window
    /// chosen, a second menu beside it names the space the window opens in (bug-258).
    private func destinationPicker(_ selection: Binding<LinkDestination>) -> some View {
        let spaces = store.orderedSpaces
        func known(_ id: UUID?) -> UUID? { id.flatMap { id in spaces.contains { $0.id == id } ? id : nil } }
        func item(_ space: Space) -> SettingsPopup.Item {
            let title = SpaceMenuTitle.plain(space.title)
            return .init(title: title.title, help: title.fullTitle, image: SpaceMenuIcon.image(for: space))
        }
        let destinations = [LinkDestination.mostRecentSpace] + spaces.map { .space($0.id) } + [.littleWindowInUse]
        // A route to a deleted space opens in the most recent one; show it that way. The first menu shows any Little
        // Window as "Little Window", and choosing it again keeps the space.
        let shown: LinkDestination = switch selection.wrappedValue {
        case .space(let sid) where known(sid) == nil: .mostRecentSpace
        case .littleWindow: .littleWindowInUse
        default: selection.wrappedValue
        }
        let places = [SettingsPopup.Item(title: "Most Recent Space", heading: "Open in Space")] + spaces.map { item($0) }
        var littleSpace: UUID?
        if case .littleWindow(let sid) = selection.wrappedValue { littleSpace = known(sid) }
        let littles: [UUID?] = [nil] + spaces.map { Optional($0.id) }
        return HStack(spacing: 8) {
            SettingsMenuPicker(label: "Open in", items: places + [.init(title: "Little Window", starts: true)],
                               selection: destinations.firstIndex(of: shown) ?? 0, maxWidth: 180) { i in
                if destinations[i].isLittleWindow, selection.wrappedValue.isLittleWindow { return }
                selection.wrappedValue = destinations[i]
            }
            if selection.wrappedValue.isLittleWindow {
                SettingsMenuPicker(label: "Little Window space", items: [.init(title: "Most Recent Space", heading: "Little Window in")] + places.dropFirst(),
                                   selection: littles.firstIndex(of: littleSpace) ?? 0, maxWidth: 180) { selection.wrappedValue = .littleWindow(space: littles[$0]) }
                    .help("The space the Little Window opens in: the page loads with its sign-ins, and ⌘O moves it there")
            }
        }
        .fixedSize()
    }

    private func binding<T>(_ id: UUID, _ key: WritableKeyPath<LinkRoute, T>) -> Binding<T> {
        Binding(
            get: { store.settings.linkRoutes.first { $0.id == id }.map { $0[keyPath: key] } ?? LinkRoute()[keyPath: key] },
            set: { value in
                guard let i = store.settings.linkRoutes.firstIndex(where: { $0.id == id }) else { return }
                store.settings.linkRoutes[i][keyPath: key] = value
            })
    }

    private func addRoute() {
        let route = LinkRoute()
        store.settings.linkRoutes.append(route)
        focusedRoute = route.id
    }

    private func removeRoute(_ id: UUID) {
        if focusedRoute == id { focusedRoute = nil }
        store.settings.linkRoutes.removeAll { $0.id == id }
    }
}
