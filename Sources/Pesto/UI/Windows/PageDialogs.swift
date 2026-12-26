import AppKit
import ObjectiveC

/// The dialogs a page asks for (alert, confirm, prompt, "Leave site?", "Reload site?") in Pesto's own design. The engine
/// makes an NSAlert for each and keeps doing everything else: following the page, answering it, taking the dialog down.
/// Only the drawing is swapped, as the alert is about to show, for an `AppDialog` with the same words.
@MainActor
enum PageDialogs {
    private static var installed = false

    /// The site of the page in front, which "Leave site?" doesn't name.
    private static var leavingSite: () -> String? = { nil }

    static func install(leavingSite: @escaping () -> String? = { nil }) {
        self.leavingSite = leavingSite
        guard !installed else { return }
        installed = true
        installSheets()
        installAlerts()
    }

    fileprivate static func dialog(for alert: NSAlert, pageWidth: CGFloat, leaving: Bool = false) -> AppDialog {
        let actions = PageDialog.actions(accept: alert.buttons.first?.title ?? "OK", cancel: alert.buttons.dropFirst().first?.title)
        let asks = (alert.accessoryView as? NSTextField)?.stringValue
        let site = leaving ? leavingSite() : PageDialog.site(in: alert.messageText)
        return AppDialog(title: alert.messageText, message: alert.informativeText, actions: actions.buttons,
                         input: asks, inputLabel: asks == nil ? "" : "Answer",
                         suppressionTitle: alert.showsSuppressionButton ? alert.suppressionButton?.title : nil,
                         picture: site.map { .letter(ToastMessage.initial($0)) } ?? .glyph(.globe),
                         width: PageDialog.width(usual: DialogMetrics.width, pageWidth: pageWidth))
    }

    /// What the user typed and ticked, put where the engine reads it.
    fileprivate static func copyAnswer(of dialog: AppDialog, to alert: NSAlert) {
        if let answer = dialog.input { (alert.accessoryView as? NSTextField)?.stringValue = answer }
        if dialog.suppressionTitle != nil { alert.suppressionButton?.state = dialog.isSuppressed ? .on : .off }
    }

    // MARK: alert, confirm and prompt: a sheet over the page (page_dialog_sheet.mm)

    private typealias ShowIMP = @convention(c) (AnyObject, Selector, AnyObject, AnyObject) -> Void

    /// The engine's class, as its source and the prebuilt engine name it.
    fileprivate static let sheetClass: AnyClass? = ["PestoPageDialogSheet", "PstPageDialogSheet"].lazy.compactMap(NSClassFromString).first

    private static func installSheets() {
        let selector = NSSelectorFromString("showOverView:completion:")
        guard let cls = sheetClass, let method = class_getInstanceMethod(cls, selector), let alertIvar = class_getInstanceVariable(cls, "_alert") else {
            return PestoLog.note("page dialogs: the engine has no sheet to draw")
        }
        let original = unsafeBitCast(method_getImplementation(method), to: ShowIMP.self)
        let show: @convention(block) (AnyObject, AnyObject, AnyObject) -> Void = { sheet, page, completion in
            MainActor.assumeIsolated {
                if let alert = object_getIvar(sheet, alertIvar) as? NSAlert, !(alert is PageAlert) {
                    object_setIvarWithStrongDefault(sheet, alertIvar, PageAlert { page, answer in
                        let dialog = dialog(for: alert, pageWidth: page.frame.width)
                        dialog.present(over: page) { response in
                            copyAnswer(of: dialog, to: alert)
                            answer(response)
                        }
                    })
                }
            }
            original(sheet, selector, page, completion)
        }
        method_setImplementation(method, imp_implementationWithBlock(show))
        followPage(cls)
    }

    /// The engine puts the dialog's window where the page is, or away while the page is hidden: the dim goes along.
    private static func followPage(_ cls: AnyClass) {
        let selector = NSSelectorFromString("updateAnchor")
        guard let method = class_getInstanceMethod(cls, selector), let anchorIvar = class_getInstanceVariable(cls, "_anchor") else {
            return PestoLog.note("page dialogs: the engine's sheet doesn't say where its page is")
        }
        let original = unsafeBitCast(method_getImplementation(method), to: PlainIMP.self)
        let update: @convention(block) (AnyObject) -> Void = { sheet in
            original(sheet, selector)
            MainActor.assumeIsolated {
                ((object_getIvar(sheet, anchorIvar) as? NSWindow)?.attachedSheet as? DialogPanel)?.dimFollowsPage()
            }
        }
        method_setImplementation(method, imp_implementationWithBlock(update))
    }

    // MARK: "Leave site?" and "Reload site?": Chromium's app-wide alert (components/remote_cocoa/app_shim/alert.mm)

    private typealias PlainIMP = @convention(c) (AnyObject, Selector) -> Void
    private typealias EndIMP = @convention(c) (AnyObject, Selector, NSAlert, Int, UnsafeMutableRawPointer?) -> Void
    /// The dialog standing in for each of Chromium's alerts, by the object that owns the alert.
    private static let shown = NSMapTable<AnyObject, AppDialog>.weakToStrongObjects()

    private static func installAlerts() {
        let showSelector = NSSelectorFromString("showAlert"), closeSelector = NSSelectorFromString("closeWindow")
        let endSelector = NSSelectorFromString("alertDidEnd:returnCode:contextInfo:"), alertSelector = NSSelectorFromString("alert")
        guard let cls = NSClassFromString("AlertBridgeHelper"), let show = class_getInstanceMethod(cls, showSelector),
              let close = class_getInstanceMethod(cls, closeSelector), let end = class_getInstanceMethod(cls, endSelector),
              class_getInstanceMethod(cls, alertSelector) != nil else {
            return PestoLog.note("page dialogs: Chromium has no alert to draw")
        }
        let originalShow = unsafeBitCast(method_getImplementation(show), to: PlainIMP.self)
        let originalClose = unsafeBitCast(method_getImplementation(close), to: PlainIMP.self)
        let answer = unsafeBitCast(method_getImplementation(end), to: EndIMP.self)
        let showBlock: @convention(block) (NSObject) -> Void = { helper in
            let drawn = MainActor.assumeIsolated { () -> Bool in
                guard let alert = helper.perform(alertSelector)?.takeUnretainedValue() as? NSAlert,
                      let window = AppDialog.parentWindow(fitting: DialogMetrics.width),
                      DialogPanel.host(for: window).attachedSheet == nil else { return false }
                let dialog = dialog(for: alert, pageWidth: window.frame.width, leaving: true)
                shown.setObject(dialog, forKey: helper)
                dialog.present(over: window) { response in
                    // Chromium took the alert down itself: there is nobody left to answer.
                    guard shown.object(forKey: helper) === dialog else { return }
                    shown.removeObject(forKey: helper)
                    copyAnswer(of: dialog, to: alert)
                    // A window that closed under the dialog chose nothing, which Chromium knows as "stop".
                    answer(helper, endSelector, alert, (response == .abort ? .stop : response).rawValue, nil)
                }
                return true
            }
            if !drawn { originalShow(helper, showSelector) }
        }
        let closeBlock: @convention(block) (NSObject) -> Void = { helper in
            let ours = MainActor.assumeIsolated { () -> Bool in
                guard let dialog = shown.object(forKey: helper) else { return false }
                shown.removeObject(forKey: helper)
                dialog.close()
                return true
            }
            if !ours { originalClose(helper, closeSelector) }
        }
        method_setImplementation(show, imp_implementationWithBlock(showBlock))
        method_setImplementation(close, imp_implementationWithBlock(closeBlock))
    }
}

/// The engine's sheet over a page, with something of Pesto's on it: it follows the page and hides with it.
@MainActor
final class PageSheet {
    private let view: NSView

    /// Nil when the engine has no such sheet. `present` shows a dialog over the window it is given and reports its answer.
    init?(over page: NSView, present: @escaping PageAlert.Present, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        let show = NSSelectorFromString("showOverView:completion:")
        guard let cls = PageDialogs.sheetClass as? NSView.Type, let alert = class_getInstanceVariable(cls, "_alert"), cls.instancesRespond(to: show) else { return nil }
        view = cls.init(frame: .zero)
        object_setIvarWithStrongDefault(view, alert, PageAlert(present))
        let block: @convention(block) (Int) -> Void = { response in
            MainActor.assumeIsolated { completion(NSApplication.ModalResponse(rawValue: response)) }
        }
        view.perform(show, with: page, with: block)
    }

    /// Takes it down without an answer.
    func close() { view.perform(NSSelectorFromString("close")) }
}

/// Stands in for the alert of the engine's sheet: whatever `present` shows, in place of AppKit's.
final class PageAlert: NSAlert {
    typealias Present = @MainActor (NSWindow, @escaping (NSApplication.ModalResponse) -> Void) -> Void
    private let present: Present
    private var panel: NSWindow?

    init(_ present: @escaping Present) {
        self.present = present
        super.init()
    }

    override var window: NSWindow { panel ?? super.window }

    override func beginSheetModal(for page: NSWindow, completionHandler handler: ((NSApplication.ModalResponse) -> Void)? = nil) {
        present(page) { handler?($0) }
        panel = page.attachedSheet
    }
}
