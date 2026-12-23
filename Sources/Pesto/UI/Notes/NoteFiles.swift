import AppKit

/// An open note. Every tab and pane showing it shares this text, so an edit in one shows in the others at once.
@MainActor
final class NoteDocument: NSObject, NSTextStorageDelegate, NSTextViewDelegate {
    let id: UUID
    let storage: NSTextStorage
    /// The pages showing it, told of a new title.
    let views = NSHashTable<NoteBrowser>.weakObjects()
    private(set) var title: String
    private let undo = UndoManager()
    private let store: JSONStore<Note>
    /// Its text differs from its file's.
    private var edited = false
    var deleted = false

    var scale: CGFloat = 1 {
        didSet { if scale != oldValue { restyle(NSRange(location: 0, length: storage.length)) } }
    }

    init(id: UUID) {
        self.id = id
        store = NoteFiles.store(id)
        let note = store.load(or: { Note(id: id) })
        title = note.title
        storage = NSTextStorage(string: note.text)
        super.init()
        storage.delegate = self
        restyle(NSRange(location: 0, length: storage.length))
    }

    // MARK: Look

    func attributes(title: Bool) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = title ? 1.1 : 1.25
        paragraph.paragraphSpacing = (title ? 10 : 4) * scale
        return [.font: NSFont.systemFont(ofSize: (title ? 28 : 15) * scale, weight: title ? .bold : .regular),
                .foregroundColor: NSColor.textColor, .paragraphStyle: paragraph]
    }

    private static let links = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The lines `range` touches drawn as they should be: the first as the title, addresses as links.
    private func restyle(_ range: NSRange) {
        let text = storage.string as NSString
        guard text.length > 0 else { return }
        let lines = text.paragraphRange(for: range)
        let first = text.paragraphRange(for: NSRange(location: 0, length: 0))
        storage.setAttributes(attributes(title: false), range: lines)
        let titled = NSIntersectionRange(first, lines)
        if titled.length > 0 { storage.setAttributes(attributes(title: true), range: titled) }
        Self.links?.enumerateMatches(in: storage.string, range: lines) { hit, _, _ in
            if let hit, let url = hit.url { storage.addAttribute(.link, value: url, range: hit.range) }
        }
    }

    // MARK: Edits

    nonisolated func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                                 range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        MainActor.assumeIsolated {
            // The line after a split or joined title changes its look too.
            let text = storage.string as NSString
            let end = min(text.length, editedRange.location + editedRange.length + 1)
            restyle(NSRange(location: editedRange.location, length: max(0, end - editedRange.location)))
            edited = true
            store.save(Note(id: id, text: storage.string))
            let now = Note.title(of: storage.string)
            guard now != title else { return }
            title = now
            for view in views.allObjects { view.titleChanged(now) }
        }
    }

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        guard let url = (link as? URL)?.absoluteString ?? link as? String else { return false }
        NoteFiles.openURL(url)
        return true
    }

    /// Typing after a deletion of everything starts a title again.
    func textViewDidChangeSelection(_ notification: Notification) {
        guard let view = notification.object as? NSTextView else { return }
        let first = (storage.string as NSString).paragraphRange(for: NSRange(location: 0, length: 0))
        let onTitle = view.selectedRange().location < NSMaxRange(first) || !storage.string.contains(where: \.isNewline)
        view.typingAttributes = attributes(title: onTitle)
    }

    /// Writes what was edited now. A note emptied leaves no file.
    func saveNow() {
        guard edited, !deleted else { return }
        edited = false
        let note = Note(id: id, text: storage.string)
        store.saveNow(note)
        if note.isBlank { NoteFiles.remove(id) }
    }
}

/// Where notes live: one JSON file each in the data folder.
@MainActor
enum NoteFiles {
    static let folderName = "Notes"
    /// A link clicked in a note opens in a tab.
    static var openURL: (String) -> Void = { _ in }

    static var folder: URL {
        let u = AppPaths.supportDir.appendingPathComponent(folderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func store(_ id: UUID) -> JSONStore<Note> {
        _ = folder
        return JSONStore<Note>("\(folderName)/\(id.uuidString).json")
    }

    private static let open = NSMapTable<NSUUID, NoteDocument>.strongToWeakObjects()

    static func document(_ id: UUID) -> NoteDocument {
        if let document = open.object(forKey: id as NSUUID) { return document }
        let document = NoteDocument(id: id)
        open.setObject(document, forKey: id as NSUUID)
        return document
    }

    private static var documents: [NoteDocument] { open.objectEnumerator()?.allObjects as? [NoteDocument] ?? [] }

    static func saveAll() { documents.forEach { $0.saveNow() } }

    /// The notes written, newest edit first.
    static func all() -> [Note] {
        saveAll()
        waitForPersistenceWrites()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(Note.self, from: Data(contentsOf: $0)) }
            .filter { !$0.isBlank }
            .sorted { $0.edited > $1.edited }
    }

    /// The note's file and the copy JSONStore keeps of the version before.
    static func remove(_ id: UUID) {
        waitForPersistenceWrites()
        let file = store(id).url
        for url in [file, file.appendingPathExtension("bak")] { try? FileManager.default.removeItem(at: url) }
    }

    static func confirmDelete(_ id: UUID, store: SidebarStore, over window: NSWindow?, close: @escaping (UUID) -> Void) {
        let dialog = AppDialog(title: "Delete “\(document(id).title)”?", message: "The note is deleted from this Mac. You can’t undo this.",
                               actions: [DialogAction("Delete Note", role: .destructive), .cancel], icon: .delete)
        let delete = {
            document(id).deleted = true
            let url = Note(id: id).url
            for tab in store.allTabs() where tab.tab?.url == url { close(tab.id) }
            remove(id)
        }
        if let window = window ?? AppDialog.parentWindow {
            dialog.present(over: window) { if $0 == .alertFirstButtonReturn { delete() } }
        } else if dialog.runModal() == .alertFirstButtonReturn { delete() }
    }
}

/// File ▸ Notes: every note on this Mac, so one whose tab was closed is never lost.
@MainActor
final class NotesMenu: NSObject, NSMenuDelegate {
    private weak var app: AppDelegate?
    private static let limit = 30

    init(app: AppDelegate?) { self.app = app }

    /// A menu of its own for each menu bar: the bar is built again after a launch, and AppKit stops the app when a menu
    /// is put under a second row.
    func newMenu() -> NSMenu {
        let menu = NSMenu(title: "Notes")
        menu.delegate = self
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let notes = NoteFiles.all()
        if notes.isEmpty { menu.addItem(withTitle: "No Notes", action: nil, keyEquivalent: "").isEnabled = false }
        for note in notes.prefix(Self.limit) {
            let item = menu.addItem(withTitle: note.title, action: #selector(open(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = note.id
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show Notes in Finder", action: #selector(reveal), keyEquivalent: "").target = self
    }

    /// The tab that has the note, else a new one.
    @objc private func open(_ item: NSMenuItem) {
        guard let app, let id = item.representedObject as? UUID else { return }
        let main = app.useNormalWindow(), url = Note(id: id).url
        if let tab = app.store.allTabs().first(where: { $0.tab?.url == url }) {
            app.store.selectTab(tab.id, window: main.windowID)
        } else {
            _ = app.store.createTab(url: url, title: item.title, select: true, window: main.windowID)
        }
    }

    @objc private func reveal() { NSWorkspace.shared.activateFileViewerSelecting([NoteFiles.folder]) }
}
