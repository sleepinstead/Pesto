import AppKit

extension AppDelegate {
    @objc private func dismissReportedMenu(_ menu: NSMenu) {
        let rows = menu.items.filter { !$0.isHidden && !$0.isSeparatorItem }.map(\.title)
        NSLog("Hash menu shown: %@", rows.joined(separator: "|"))
        menu.cancelTrackingWithoutAnimation()
    }
}
