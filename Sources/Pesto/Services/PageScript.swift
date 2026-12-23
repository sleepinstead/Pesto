import Foundation

/// Scripts that run in every page before its own (PestoEngineRuntime.setDocumentStartScript), so Pesto
/// can read what the page itself doesn't expose. Almost all of it runs in an isolated world the
/// page can't see (Chrome extensions' content scripts work the same way); `window.__pesto` exists
/// only there:
///
/// - `typed`: fields the user typed into (trusted input events only, so values a framework sets
///   don't count), with the URL they were typed on. Tab sleeping keeps such a page awake.
/// - `volume`: the sidebar player's volume drawer; media that starts playing later gets it too.
/// - `lt`: the top frame's long tasks (50 ms or more) for the performance recorder (bug-91):
///   a count, the total and the last 100 durations, which Pesto reads and resets for the visible
///   tab every few seconds. No attribution, no addresses; the observer only runs when a long
///   task happens, so it never polls or wakes a background tab.
enum PageScript {
    static let world = "pesto"
    private static let channel = "c" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()


    /// Attaching a shadow root to an existing host does not mutate its document. Watch open
    /// shadow roots with lightweight 'playing' and 'timeupdate' capture listeners and notify the
    /// isolated world only when a video actually plays inside one, on the page: 'timeupdate' sees
    /// one that started playing while its host was off the page.
    static let videoShadowRoots = """
    (() => {
      const proto = Element.prototype, descriptor = Object.getOwnPropertyDescriptor(proto, 'attachShadow');
      const original = descriptor?.value, signal = '\(channel)s';
      const NativeEvent = Event, dispatch = EventTarget.prototype.dispatchEvent, apply = Reflect.apply;
      const addListener = EventTarget.prototype.addEventListener, removeListener = EventTarget.prototype.removeEventListener;
      const HTMLVideo = window.HTMLVideoElement;
      // CDP can install this hook in a document that already has it.
      if (typeof original !== 'function' || !apply(dispatch, window, [new NativeEvent(signal, {cancelable: true})])) return;
      const onPlay = e => {
        const root = e.currentTarget, host = root?.host;
        if (!e.isTrusted || !(e.target instanceof HTMLVideo)) return;
        if (host?.isConnected) {
          apply(removeListener, root, ['playing', onPlay, true]);
          apply(removeListener, root, ['timeupdate', onPlay, true]);
          apply(dispatch, host, [new NativeEvent(signal, {bubbles: true, composed: true})]);
        }
      };
      const replacement = { attachShadow(options) {
        const root = apply(original, this, arguments);
        if (root?.mode === 'open') {
          apply(addListener, root, ['playing', onPlay, true]);
          apply(addListener, root, ['timeupdate', onPlay, true]);
        }
        return root;
      } }.attachShadow;
      if (Reflect.defineProperty(proto, 'attachShadow', {...descriptor, value: replacement}))
        addEventListener(signal, e => { if (e.target === window && e.cancelable) e.preventDefault(); });
    })();
    """

    static let mainWorld = videoShadowRoots

    /// In each frame the video elements that actually started playing report to this page's top
    /// frame. The isolated world's per-launch channel carries only a boolean, including for muted video.
    static let videoPlayback = """
    (() => {
      if (window.__pestoVideo) return;
      const video = window.__pestoVideo = {};
      const channel = '\(channel)video', topWindow = top, topFrame = window === topWindow, players = new Set(), frames = new Set();
      let playing = false, below = false, notify, removalObserver;
      const changed = () => { if (notify) notify(); };
      // Top holds playing sources. A document between top and a playing frame holds its child frame on that way, so
      // the frame's removal, which top can't see, reaches top.
      const pruneFrames = () => {
        const before = frames.size;
        for (const frame of frames) if (frame.closed) frames.delete(frame);
        return frames.size !== before;
      };
      // Capture survives a stop; only roots with playing video need an insertion watch.
      const captured = new WeakSet();
      let roots = new WeakSet();
      // Open shadow roots holding a frame, or a shadow host on the way down to one, looked for as the frames change:
      // a frame or host removed from one changes only it. Don't hold detached roots alive until the next frame plays.
      let framed = [];
      const framedRoots = (root, out) => {
        for (const element of root.querySelectorAll('*')) {
          const shadow = element.shadowRoot;
          if (!shadow) continue;
          const before = out.length;
          framedRoots(shadow, out);
          if (out.length > before || shadow.querySelector('iframe, frame')) out.push(new WeakRef(shadow));
        }
        return out;
      };
      const findFramed = () => { framed = frames.size ? framedRoots(document, []) : []; };
      const syncRemovalObserver = () => {
        const targets = [];
        if (players.size > 0 || frames.size > 0) {
          if (!roots.has(document)) targets.push(document);
          for (const ref of framed) {
            const root = ref.deref();
            if (root?.isConnected && !roots.has(root)) targets.push(root);
          }
          for (const p of players) {
            for (let node = p.getRootNode(); node instanceof ShadowRoot; ) {
              const parent = node.host?.getRootNode();
              if (parent instanceof ShadowRoot && !roots.has(parent)) targets.push(parent);
              node = parent;
            }
          }
        }
        if (!targets.length) {
          if (removalObserver) { removalObserver.disconnect(); removalObserver = undefined; }
          return;
        }
        if (!removalObserver) {
          removalObserver = new MutationObserver(records => {
            for (const r of records) {
              if (!r.removedNodes.length) continue;
              for (const p of players) if (!onPage(p)) players.delete(p);
              report();
              framesRemoved();
              break;
            }
          });
        }
        for (const t of targets) removalObserver.observe(t, {childList: true, subtree: true});
      };
      // The parent learns of a player at or below this document unless it is top, which sees its own children go.
      const tellParent = () => {
        const now = players.size > 0 || frames.size > 0;
        if (topFrame || parent === topWindow || now === below) return;
        below = now;
        parent.postMessage({channel, below}, '*');
      };
      const framesRemoved = () => {
        if (!pruneFrames()) return;
        findFramed();
        syncRemovalObserver();
        if (!topFrame) { topWindow.postMessage({channel, prune: true}, '*'); tellParent(); }
        else if (!frames.size && !playing) changed();
      };
      const report = () => {
        const now = players.size > 0;
        if (!now && playing) {
          mutations.disconnect();
          roots = new WeakSet();
        }
        syncRemovalObserver();
        if (now === playing) return;
        playing = now;
        if (topFrame) changed();
        else { topWindow.postMessage({channel, playing}, '*'); tellParent(); }
      };
      const onPage = v => v.isConnected && v.ownerDocument === document;
      const read = v => {
        if (onPage(v) && v.videoWidth && !v.paused && !v.ended && v.readyState >= 2) {
          players.add(v);
          const root = v.getRootNode();
          if (roots.has(root)) return;
          roots.add(root);
          if (removalObserver) { removalObserver.disconnect(); removalObserver = undefined; }
          mutations.observe(root, {childList: true, subtree: true});
        } else players.delete(v);
      };
      const update = e => {
        const v = e.target;
        if (!e.isTrusted || !(v instanceof HTMLVideoElement)) return;
        // 'timeupdate' catches a video started off the page, not one we already track.
        if (e.type === 'timeupdate' && (!v.videoWidth || (players.has(v) && roots.has(e.currentTarget)))) return;
        read(v);
        report();
      };
      const capture = root => {
        if (captured.has(root)) return;
        captured.add(root);
        for (const name of ['playing', 'timeupdate', 'pause', 'ended', 'emptied', 'resize']) root.addEventListener(name, update, true);
      };
      const visit = element => {
        if (element instanceof HTMLVideoElement) read(element);
        const shadow = element.shadowRoot;
        if (shadow && !roots.has(shadow)) inspectRoot(shadow);
      };
      const scan = node => {
        if (node instanceof Element) visit(node);
        if (node.childElementCount) for (const element of node.querySelectorAll('*')) visit(element);
      };
      const inspectRoot = root => {
        capture(root);
        scan(root);
      };
      const mutations = new MutationObserver(records => {
        const added = new Set();
        let removed = false;
        for (const record of records) {
          if (record.removedNodes.length) removed = true;
          for (const node of record.addedNodes) if (node instanceof Element && node.isConnected) added.add(node);
        }
        // Each inserted branch only needs one walk, even when the page built it in place.
        for (const node of added) {
          let ancestor = node.parentNode;
          while (ancestor && !added.has(ancestor)) ancestor = ancestor.parentNode || ancestor.host;
          if (!ancestor) scan(node);
        }
        if (removed) for (const player of players) if (!onPage(player)) players.delete(player);
        report();
        if (removed) framesRemoved();
      });
      addEventListener('\(channel)s', e => {
        const shadow = e.composedPath()[0]?.shadowRoot;
        if (shadow && !roots.has(shadow)) { inspectRoot(shadow); report(); }
      }, true);
      if (document.readyState !== 'loading' || document.documentElement?.childElementCount) {
        inspectRoot(document);
        report();
      } else {
        capture(document);
      }
      // Declarative shadow roots (<template shadowrootmode>) the parser has yet to reach never pass through attachShadow.
      if (document.readyState === 'loading') addEventListener('DOMContentLoaded', () => { inspectRoot(document); report(); }, {once: true});
      addEventListener('pagehide', () => { players.clear(); report(); });
      addEventListener('pageshow', e => { if (e.persisted) { inspectRoot(document); report(); } });
      if (!topFrame) {
        addEventListener('message', e => {
          if (!e.isTrusted || !e.source || e.data?.channel !== channel || typeof e.data.below !== 'boolean') return;
          if (e.source.parent !== window) return;
          e.stopImmediatePropagation();
          if (e.data.below) frames.add(e.source); else frames.delete(e.source);
          findFramed();
          syncRemovalObserver();
          tellParent();
        }, true);
        return;
      }
      addEventListener('message', e => {
        if (!e.isTrusted || !e.source || e.source === window || e.data?.channel !== channel) return;
        if (e.data.prune === true && e.source.top === window) {
          e.stopImmediatePropagation();
          framesRemoved();
          return;
        }
        if (typeof e.data.playing !== 'boolean') return;
        if (e.data.playing ? e.source.top !== window : !frames.has(e.source)) return;
        e.stopImmediatePropagation();
        if (e.data.playing) frames.add(e.source); else frames.delete(e.source);
        findFramed();
        syncRemovalObserver();
        changed();
      }, true);
      // the tests): whether the document's changes are watched, and what top reports.
      video.debug = () => (roots.has(document) ? 'watching ' : 'waiting ') + (playing || frames.size ? 'playing' : 'idle');
      video.after = previous => new Promise(resolve => {
        video.cancel?.();
        video.cancel = () => resolve('');
        notify = () => {
          pruneFrames();
          syncRemovalObserver();
          const state = playing || frames.size ? 'playing' : 'idle';
          if (state === previous) return;
          notify = video.cancel = undefined;
          resolve(state);
        };
        notify();
      });
    })();
    """

    /// Pesto's isolated world.
    static let isolatedWorld = videoPlayback + "\n" + """
    (() => {
      if (window.__pesto) return;
      const typedByEl = new WeakMap();
      const pesto = window.__pesto = { typed: new Set(), volume: 1 };
      addEventListener('play', e => { if (pesto.volume < 1 && e.target instanceof HTMLMediaElement) e.target.volume = pesto.volume; }, true);
      addEventListener('input', e => {
        const t = e.isTrusted && e.composedPath()[0];
        if (!(t instanceof Element)) return;
        const existing = typedByEl.get(t);
        if (existing) {
          existing.href = location.href;
          pesto.typed.add(existing);
          return;
        }
        const entry = { ref: new WeakRef(t), href: location.href };
        typedByEl.set(t, entry);
        pesto.typed.add(entry);
        if (pesto.typed.size > 16) {
          for (const item of pesto.typed) if (!item.ref.deref()) pesto.typed.delete(item);
        }
      }, true);
      if (window.top === window) try {
        const lt = pesto.lt = { n: 0, t: 0, d: [] };
        new PerformanceObserver(list => {
          for (const e of list.getEntries()) { lt.n++; lt.t += e.duration; if (lt.d.length < 100) lt.d.push(Math.round(e.duration)); }
        }).observe({ type: 'longtask' });
        const lf = pesto.lf = { n: 0, max: 0 };
        new PerformanceObserver(list => {
          for (const e of list.getEntries()) { lf.n++; if (e.duration > lf.max) lf.max = Math.round(e.duration); }
        }).observe({ type: 'long-animation-frame' });
      } catch {}
    })();
    """
}
