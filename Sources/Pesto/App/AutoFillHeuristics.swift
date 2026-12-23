import AppKit

/// A plain text field can flash an empty code suggestion over the command bar or a sidebar rename.
/// Opt those fields out when they ask for an editor. The process-wide NSAutoFillHeuristicsEnabled
/// switch also silences fields explicitly marked .oneTimeCode.
@MainActor
enum AutoFillHeuristics {
    // Settings, alerts and sheets can use plain NSWindow instances. Intercept the public
    // field editor entry point once, before any window can request an editor.
    private static let installation: Void = {
        guard let original = class_getInstanceMethod(NSWindow.self, #selector(NSWindow.fieldEditor(_:for:))),
              let replacement = class_getInstanceMethod(NSWindow.self, #selector(NSWindow.pestoFieldEditor(_:for:))) else {
            UserDefaults.standard.register(defaults: ["NSAutoFillHeuristicsEnabled": false])
            return
        }
        method_exchangeImplementations(original, replacement)
    }()

    static func install() { _ = installation }

    static func configure(_ object: Any?) {
        guard let field = object as? NSTextField, field.contentType == nil, !(field is NSSecureTextField) else { return }
        field.contentType = NSTextContentType(rawValue: "none")
    }
}

private extension NSWindow {
    @objc dynamic func pestoFieldEditor(_ create: Bool, for object: Any?) -> NSText? {
        AutoFillHeuristics.configure(object)
        return pestoFieldEditor(create, for: object)
    }
}
