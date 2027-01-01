import AppKit

extension NSMenuItem {
    nonisolated(unsafe) private static var visibleImageKey: UInt8 = 0

    /// Space identifiers, layout previews and extension icons are part of the choice itself, even with decorative
    /// menu icons hidden (macOS 27).
    func setVisibleImage(_ image: NSImage?) {
        self.image = image
        objc_setAssociatedObject(self, &Self.visibleImageKey, image == nil ? nil : true, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        #if compiler(>=6.4)
        if #available(macOS 27, *) {
            preferredImageVisibility = image == nil ? .automatic : .visible
        }
        #endif
    }

}
