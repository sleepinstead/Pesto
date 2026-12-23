import AppKit

/// For tests: a file from the Finder let go in the middle of the shown page, through the page
/// view's own dragging methods (and Pesto's PageDropRouter in front of them), as AppKit calls them for a real drag.
/// Tests can't move the pointer; this is the drop a page's drop handler sees (bug-593: a .crx on
/// chrome://extensions). Settings ▸ Extensions ▸ Install from .crx File… lets a package go there this way too (bug-1065).
@MainActor
enum PageFileDrop {
    static func drop(_ path: String, on container: NSView) {
        guard let page = EmbeddedPages.webContentsView(in: container), let window = page.window else {
            PestoLog.note("dropFile: no page view"); return
        }
        let pb = NSPasteboard(name: .init("local.armaan.pestobrowser.test-drop-file"))
        pb.clearContents()
        pb.writeObjects([URL(fileURLWithPath: path) as NSURL])
        let centre = page.convert(NSPoint(x: page.bounds.midX, y: page.bounds.midY), to: nil)
        let info = Info(pasteboard: pb, location: centre, window: window)
        let entered = page.draggingEntered(info)
        let updated = page.draggingUpdated(info)
        // The renderer answers the drag over in its own time: let it decide before the drop, as a hand would.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let again = page.draggingUpdated(info)
            let prepared = page.prepareForDragOperation(info)
            let performed = prepared && page.performDragOperation(info)
            page.concludeDragOperation(info)
            PestoLog.note("dropFile: entered=\(entered.rawValue) updated=\(again.rawValue) performed=\(performed)")
            pb.releaseGlobally()
        }
    }

    /// Also a sidebar row's drag over the empty Favorites card (FavoritesGridView.debugCardDrag, bug-1095), whose `items`
    /// are the images a destination changes.
    final class Info: NSObject, NSDraggingInfo {
        let draggingPasteboard: NSPasteboard
        var draggingLocation: NSPoint
        let draggingDestinationWindow: NSWindow?
        let draggingSourceOperationMask: NSDragOperation
        let items: [NSDraggingItem]
        init(pasteboard: NSPasteboard, location: NSPoint, window: NSWindow, mask: NSDragOperation = [.copy, .link, .generic],
             items: [NSDraggingItem] = []) {
            draggingPasteboard = pasteboard
            draggingLocation = location
            draggingDestinationWindow = window
            draggingSourceOperationMask = mask
            self.items = items
        }
        var draggedImageLocation: NSPoint { draggingLocation }
        var draggedImage: NSImage? { nil }
        var draggingSource: Any? { nil }
        let draggingSequenceNumber = 593_000
        func slideDraggedImage(to screenPoint: NSPoint) {}
        var draggingFormation: NSDraggingFormation = .default
        var animatesToDestination = false
        var numberOfValidItemsForDrop = 1
        func enumerateDraggingItems(options enumOpts: NSDraggingItemEnumerationOptions = [], for view: NSView?,
                                    classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any] = [:],
                                    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {
            var stop = ObjCBool(false)
            for (i, item) in items.enumerated() where !stop.boolValue { block(item, i, &stop) }
        }
        var springLoadingHighlight: NSSpringLoadingHighlight { .none }
        func resetSpringLoading() {}
    }
}
