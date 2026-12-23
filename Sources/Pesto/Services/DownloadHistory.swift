import AppKit
import PestoEngine
import Observation
import QuickLookThumbnailing

/// Finished downloads, newest last, for the list Arc shows when you hover the Library
/// button (its downloads tray) and on Library ▸ Downloads. Kept in downloads.json; files deleted
/// since drop out. Downloads still running, and ones that failed or were cancelled, are listed
/// in both too (`live`, not saved): Arc shows progress and failures there, not in a toast. Which
/// rows each list shows is `DownloadList` (PestoCore).
@MainActor
@Observable
final class DownloadHistory {
    private(set) var entries: [Entry]

    /// Quick Look thumbnails by path, made on demand.
    private(set) var thumbnails: [String: NSImage] = [:]

    @ObservationIgnored private let file = JSONStore<[Entry]>("downloads.json")

    @ObservationIgnored private var loading: Set<String> = []

    let clock: Scheduler

    init(clock: Scheduler) {
        self.clock = clock
        entries = file.load(or: { [] })
    }

    private(set) var live: [Live] = []

    @ObservationIgnored private var whereFroms: [String: [String]] = [:]
}

extension DownloadHistory {
    static let shared = DownloadHistory(clock: LiveScheduler.shared)

    typealias Entry = DownloadList.Entry

    typealias Live = DownloadList.Live

    typealias Listed = DownloadList.Listed

    /// How many downloads the panel lists before Show All.
    static let listLimit = 6

    /// The hover list: newest downloads, oldest first: files still on disk, and running, failed
    /// or cancelled ones. An incognito window's lists only its own, a normal window's none of them (bug-899).
    func recent(incognito: Bool = false) -> [Listed] {
        DownloadList.tray(entries: entries, live: live, limit: Self.listLimit,
                          incognito: incognito) {
            FileManager.default.fileExists(atPath: $0)
        }
    }

    /// Library ▸ Downloads: every download, newest first, running ones included (bug-245).
    func library(query: String, incognito: Bool = false) -> [Listed] {
        DownloadList.library(entries: entries, live: live, query: query, incognito: incognito) { FileManager.default.fileExists(atPath: $0) }
    }

    /// Running or paused: quitting would cancel it.
    var hasRunningDownloads: Bool { live.contains(where: \.running) }

    /// The ring on the Library button: the running downloads' progress together (bug-272).
    func progress(incognito: Bool = false) -> Double? { DownloadList.progress(live.filter { $0.incognito == incognito }) }

    /// Chromium's report on a download: running ones update their row, a finished one leaves for
    /// `add(path:)`, a failed or cancelled one stays listed for this session.
    func report(id: UInt32, name: String, path: String, received: Int64, total: Int64, percent: Int,
                complete: Bool, cancelled: Bool, failed: Bool, paused: Bool = false, incognito: Bool = false, url: String = "",
                now: Date = Date()) {
        if complete {
            live.removeAll { $0.id == id }
            return
        }
        var l = live.first { $0.id == id } ?? Live(id: id, name: name, path: path, started: now, received: received, total: total,
                                                    percent: percent, updated: now)
        l.incognito = incognito
        if let host = URL(string: url)?.host, !host.isEmpty { l.host = host }
        if !url.isEmpty { l.url = url }
        if l.sampleAt == .distantPast {
            (l.sampleBytes, l.sampleAt) = (received, now)
        } else if let speed = DownloadRow.speed(fromBytes: l.sampleBytes, at: l.sampleAt, toBytes: received, at: now) {
            // Steadied, so the time left counts down rather than jumping with each sample (bug-898).
            l.bytesPerSecond = DownloadRow.smoothed(l.bytesPerSecond, speed)
            (l.sampleBytes, l.sampleAt) = (received, now)
        }
        l.updated = now
        // Paused or resumed: the wait for bytes starts again.
        if received != l.received || (paused && !failed && !cancelled) != l.paused { l.moved = now }
        l.name = name
        if !path.isEmpty { l.path = path }
        l.received = received
        l.total = total
        l.percent = percent
        l.failed = failed
        l.cancelled = cancelled
        l.paused = paused && !failed && !cancelled
        // A paused download has no speed; it starts measuring again when it resumes.
        if l.paused { (l.bytesPerSecond, l.sampleAt) = (nil, .distantPast) }
        if let i = live.firstIndex(where: { $0.id == id }) { live[i] = l } else { live.append(l) }
    }

    /// Chrome dropped the download from its own list (an extension took it over, bug-1382): its row goes, a finished
    /// file stays (`DownloadList.removedByChrome`).
    func removedByChrome(id: UInt32) {
        live = DownloadList.removedByChrome(id, from: live)
    }

    // MARK: Acting on a row (bug-272)

    /// Pauses, resumes or cancels a download still in progress; Chromium's next report shows it.
    func control(_ id: UInt32, _ action: PestoDownloadControl) {
        guard PestoEngineRuntime.controlDownload(id, action: action) else {
            PestoLog.note("download control: no download in progress by that id")
            return
        }
        PestoLog.note("download control: \(["pause", "resume", "cancel"][action.rawValue])")
    }

    /// Arc's Hide from Arc: the row leaves both lists, the file stays where it is.
    func hide(_ row: Listed) {
        switch row {
        case .finished(let e): forget(e)
        case .live(let l): live.removeAll { $0.id == l.id }
        }
    }

    /// Arc's Move to Trash: the file goes to the Bin, the row with it.
    func moveToTrash(_ e: Entry) {
        NSWorkspace.shared.recycle([URL(fileURLWithPath: e.path)]) { [weak self] _, error in
            guard error == nil else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.forget(e)
                }
            }
        }
    }

    private func forget(_ e: Entry) {
        entries.removeAll { $0.id == e.id }
        file.save(DownloadList.saved(entries))
    }

    @discardableResult
    /// An incognito download is listed for this session only, in incognito windows, and never saved (bug-899).
    func add(path: String, profile: String? = nil, incognito: Bool = false) -> Entry {
        let entry = Entry(id: UUID(), path: path, date: Date(), profile: profile, incognito: incognito)
        entries.append(entry)
        if entries.count > 200 { entries.removeFirst(entries.count - 200) }
        whereFroms[path] = nil
        file.save(DownloadList.saved(entries))
        return entry
    }

    /// A renamed (or reverted) file keeps its place in the list.
    func move(from old: String, to new: String, id: UUID? = nil) {
        guard let i = entries.lastIndex(where: { $0.path == old && (id == nil || $0.id == id) }) else { return }
        entries[i].path = new
        thumbnails[new] = thumbnails.removeValue(forKey: old)
        file.save(DownloadList.saved(entries))
    }

    /// Where a file came from, as Chromium leaves it on the file (kMDItemWhereFroms: the download's address,
    /// then the page's), for Library ▸ Downloads' "Movie from pixabay.com" (bug-898). Read once per path.
    func whereFroms(for path: String) -> [String] {
        if let known = whereFroms[path] { return known }
        let read = Self.readWhereFroms(path)
        whereFroms[path] = read
        return read
    }

    nonisolated static func readWhereFroms(_ path: String) -> [String] {
        let name = "com.apple.metadata:kMDItemWhereFroms"
        let size = getxattr(path, name, nil, 0, 0, 0)
        guard size > 0, size < 64 * 1024 else { return [] }
        var data = Data(count: size)
        let got = data.withUnsafeMutableBytes { getxattr(path, name, $0.baseAddress, size, 0, 0) }
        guard got == size else { return [] }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String] ?? []
    }

    func thumbnail(for path: String) -> NSImage? {
        if let image = thumbnails[path] { return image }
        loadThumbnail(path)
        return nil
    }

    private func loadThumbnail(_ path: String) {
        guard !loading.contains(path) else { return }
        loading.insert(path)
        let request = QLThumbnailGenerator.Request(fileAt: URL(fileURLWithPath: path), size: CGSize(width: 40, height: 40),
                                                   scale: NSScreen.main?.backingScaleFactor ?? 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] thumbnail, _ in
            let image = thumbnail?.nsImage
            DispatchQueue.main.async {
                guard let self else { return }
                self.loading.remove(path)
                self.thumbnails[path] = image ?? NSWorkspace.shared.icon(forFile: path)
            }
        }
    }
}

/// Only this window's unpaused downloads need stall checks. The rows themselves belong to
/// DownloadHistory: a pause still counts for quit confirmation, the progress ring and the bin.
@MainActor
final class DownloadWatchdog {
    private let history: DownloadHistory
    private let ended: (DownloadList.Live, DownloadList.Ending, Int64) -> Void
    private(set) var ids: Set<UInt32> = []
    private var stuck: Set<UInt32> = []
    private var timer: ScheduledWork?
    private var tornDown = false

    init(history: DownloadHistory, ended: @escaping (DownloadList.Live, DownloadList.Ending, Int64) -> Void) {
        self.history = history
        self.ended = ended
    }

    func tearDown() {
        tornDown = true
        stop()
    }

    private func stop() {
        timer?.cancel()
        timer = nil
    }

    func report(_ id: UInt32, active: Bool) {
        guard !tornDown else { return }
        ids.insert(id)
        // Progress can arrive many times a second; no need to search the list on every report.
        if active == (timer == nil) { refresh() }
    }

    private func watches(_ row: DownloadList.Live) -> Bool {
        row.running && !row.paused && ids.contains(row.id)
    }

    func refresh() {
        guard !tornDown, history.live.contains(where: watches) else { stop(); return }
        guard timer == nil else { return }
        // The run loop keeps a repeating timer even if the window disappears without teardown.
        var work: ScheduledWork?
        work = history.clock.every(2) { [weak self] in
            guard let self else { work?.cancel(); return }
            self.check()
        }
        timer = work
    }

    /// Once the tab is gone Chromium can go quiet while the download continues. Only the
    /// finished file counts: a missing file may still be "Unconfirmed <n>.crdownload" (bug-895).
    private func check() {
        let now = history.clock.now
        let fm = FileManager.default
        var watching = false
        for t in history.live where watches(t) {
            if now.timeIntervalSince(t.moved) >= DownloadList.stuckAfter, stuck.insert(t.id).inserted {
                PestoLog.note("Download \(t.id) stuck for \(Int(DownloadList.stuckAfter)) s: \(t.path.isEmpty ? "no file name yet" : "has its file name"), \(t.received) of \(t.total) bytes")
            }
            if !t.path.isEmpty, now.timeIntervalSince(t.updated) > 5,
               let size = (try? fm.attributesOfItem(atPath: t.path))?[.size] as? Int64,
               let ending = DownloadList.quietEnding(total: t.total, partialBesideIt: fm.fileExists(atPath: t.path + ".crdownload"), size: size) {
                ended(t, ending, size)
            } else {
                watching = true
            }
        }
        if !watching { stop() }
    }
}
