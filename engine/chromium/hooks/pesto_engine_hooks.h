// Pesto's hooks into Chrome's startup (engine/chromium in the Pesto repository). //pesto sets them before
// ChromeMain runs; Chrome itself never does, so nothing here changes Chrome's behaviour.
#ifndef CHROME_BROWSER_PESTO_ENGINE_HOOKS_H_
#define CHROME_BROWSER_PESTO_ENGINE_HOOKS_H_

#include <memory>
#include <optional>
#include <string>
#include <vector>

#include "base/files/file_path.h"
#include "base/functional/callback.h"
#include "ui/base/window_open_disposition.h"

class ChromeBrowserMainExtraParts;

namespace content {
class BrowserContext;
class WebContents;
struct ContextMenuParams;
struct GlobalRenderFrameHostId;
class NavigationThrottleRegistry;
}
namespace ui {
class SimpleMenuModel;
}
class RenderViewContextMenuBase;
namespace base {
class CommandLine;
}
namespace input {
struct NativeWebKeyboardEvent;
}
namespace download {
class DownloadItem;
}
class GURL;
namespace url {
class Origin;
}

namespace pesto {

// Pesto's part of the browser process's startup, added after Chrome's own parts.
using ExtraPartsFactory = std::unique_ptr<ChromeBrowserMainExtraParts> (*)();
inline ExtraPartsFactory g_extra_parts_factory = nullptr;

// Pesto's app made NSApp, its delegate and its main menu before ChromeMain: Chrome's AppController
// (NSApp's delegate in Chrome) and Chrome's main menu are never made (chrome_browser_main_mac.mm).
inline bool g_embedder_owns_app = false;

// A page asked to come to the front: an extension (chrome.tabs.update with active: true, or chrome.windows.update
// with focused: true for its window's active tab; by_page false) or the page itself (window.focus(), clients.focus()
// after a notification click). Pesto selects its tab; Chrome's window never shows (patches/page-activate.patch,
// patches/extension-tab-activate.patch, patches/extension-window-focus.patch).
using PageActivationHook = void (*)(content::WebContents* contents, bool by_page);
inline PageActivationHook g_page_activation = nullptr;


// A key in a page: before the page sees it (`unhandled` false: Pesto's reserved shortcuts) or after the page left
// it (true). -1 for a page that isn't Pesto's, which keeps Chrome's handling; else 1 handled, 0 not. Chrome's own
// shortcuts never run for Pesto's pages: its window never shows (patches/pesto-keys.patch).
using KeyEventHook = int (*)(content::WebContents* contents,
                             const input::NativeWebKeyboardEvent& event,
                             bool unhandled);
inline KeyEventHook g_key_event = nullptr;

// Where a download is saved: Pesto's app decides (its save panel, or its Downloads folder) instead of Chrome's
// save panel, for every download (Pesto sets download.prompt_for_download). `done` gets the path, or nothing to
// cancel (patches/pesto-downloads.patch).
using DownloadPathHook = void (*)(download::DownloadItem* download,
                                  const base::FilePath& suggested_path,
                                  base::OnceCallback<void(std::optional<base::FilePath>)> done);
inline DownloadPathHook g_download_path = nullptr;

// Element fullscreen in a page of Pesto's (a video's fullscreen button): Pesto's window shows it, Chrome's never
// does. `g_page_fullscreen` enters or leaves (false for a page that isn't Pesto's); `g_page_is_fullscreen` is -1
// for a page that isn't Pesto's, else 0 or 1 (patches/pesto-fullscreen-status.patch).
using PageFullscreenHook = bool (*)(content::WebContents* contents, bool enter);
inline PageFullscreenHook g_page_fullscreen = nullptr;
using PageIsFullscreenHook = int (*)(const content::WebContents* contents);
inline PageIsFullscreenHook g_page_is_fullscreen = nullptr;

// The link under the pointer in a page of Pesto's (empty when none), for Pesto's own status line. False for a page
// that isn't Pesto's.
using TargetURLHook = bool (*)(content::WebContents* contents, const GURL& url);
inline TargetURLHook g_target_url = nullptr;

// Whether a page of Pesto's is in the window the user is in: Pesto the active app and the page's view in its key
// window. -1 for a page that isn't Pesto's, which keeps Chrome's answer (its Browser's window, which for Pesto's
// pages is never seen and never active), else 0 or 1. PaymentRequest.show() asks it
// (patches/pesto-payments-window.patch), and chrome.action.openPopup() (patches/pesto-extension-popup-window.patch).
using PageWindowActiveHook = int (*)(content::WebContents* contents);
inline PageWindowActiveHook g_page_window_active = nullptr;

// The exclusive-access notice Chrome decided for a page ("Press Esc to exit full screen", "Press Esc to show your
// cursor", "Press and hold Esc"), which it hangs on its Browser's never-seen window: Pesto shows it over the page
// (patches/pesto-exclusive-access-notice.patch). `type` is Chrome's ExclusiveAccessBubbleType (0: none);
// `contents` is the page holding full screen or a lock, or null; `force_update`: show it again even if unchanged.
// True when the page is Pesto's and Pesto says it: Chrome's own bubble then stays away.
using ExclusiveAccessNoticeHook = bool (*)(content::WebContents* contents, int type, bool force_update);
inline ExclusiveAccessNoticeHook g_exclusive_access_notice = nullptr;

// A copy of Pesto on a data folder of its own (PESTO_DATA_DIR: a scenario's, a second copy for testing) never makes
// itself the Mac's app for a kind of link a site was let open: that would take mailto: away from the user's real Pesto
// or mail app (patches/pesto-link-handlers.patch, bug-1103).
inline bool g_test_copy = false;

// Whether a page is one of Pesto's. Its DevTools never dock into Chrome's window: they open in a DevTools window
// of their own, which Pesto's layer takes over (patches/pesto-devtools.patch).
using IsPestoPageHook = bool (*)(const content::WebContents* contents);
inline IsPestoPageHook g_is_pesto_page = nullptr;

// Pesto's ad and tracker blocking (Settings): whether a subresource or subframe request from `frame` is stopped, as
// PestoContentBlocker.h decides. A frame's navigation has no `frame` (Chromium proxies it with no process); `top_frame`
// is then the origin of the page it navigates in, from the navigation's isolation info, or null. Top-level
// navigations never come here (patches/pesto-content-blocking.patch).
using BlockRequestHook = bool (*)(const GURL& url,
                                  const content::GlobalRenderFrameHostId& frame,
                                  const url::Origin* top_frame);
inline BlockRequestHook g_block_request = nullptr;

// A Boost's colours for a page of Pesto's: Arc's colorize as 6 comma-separated numbers (Boost.tint) that Blink draws
// every colour of the page through but its images (GraphicsContext::SetPestoTint), as Arc's Boosts do. Empty for none
// (patches/pesto-boost-tint.patch, bug-602).
using BoostTintHook = std::string (*)(content::WebContents* contents);
inline BoostTintHook g_boost_tint = nullptr;

// A page's context menu, Arc's in Pesto's pages (patches/pesto-page-menu.patch): Pesto changes the model Chrome built,
// runs its own items (ids kPestoMenuFirst to kPestoMenuLast) and the Chrome ones it takes over (true: done), and
// may run a command instead of showing the menu, or show none (false: not shown).
inline constexpr int kPestoMenuFirst = 56700;
inline constexpr int kPestoMenuLast = 56799;
inline bool IsPestoMenuCommand(int id) {
  return id >= kPestoMenuFirst && id <= kPestoMenuLast;
}
using PageMenuBuiltHook = void (*)(content::WebContents* contents,
                                   const content::ContextMenuParams& params,
                                   ui::SimpleMenuModel* model);
inline PageMenuBuiltHook g_page_menu_built = nullptr;
using PageMenuCommandHook = bool (*)(content::WebContents* contents,
                                     const content::ContextMenuParams& params,
                                     int command_id);
inline PageMenuCommandHook g_page_menu_command = nullptr;
using PageMenuShowHook = bool (*)(content::WebContents* contents, RenderViewContextMenuBase* menu);
inline PageMenuShowHook g_page_menu_show = nullptr;

// Another launch of Pesto handed its command line over (Chrome's process singleton): Pesto opens its URLs, Chrome
// opens no window (patches/pesto-relaunch.patch).
using RelaunchHook = void (*)(const base::CommandLine& command_line);
inline RelaunchHook g_relaunch = nullptr;

// A link a page of Pesto's opens anywhere but in its own tab (a target=_blank or ⌘-click link, a Shift-click,
// window.open, Chrome's split view click): Pesto may open it its own way instead (a Peek, a Little Window, a split
// pane, another app), and then Chrome makes no tab (true, patches/pesto-links.patch). `keeps_opener`: the new
// page is one its opener holds on to (window.open without noopener), which a Little Window keeps a pop-up rather
// than load in place (bug-1335).
using LinkOpenHook = bool (*)(content::WebContents* source,
                              const GURL& url,
                              WindowOpenDisposition disposition,
                              bool user_gesture,
                              bool keeps_opener);
inline LinkOpenHook g_link_open = nullptr;

// An address no page loads (another app's, Pesto's pesto-boost:) from a page of Pesto's: Pesto asks about it over the
// page instead of Chrome's external protocol dialog, which would hang off Chrome's never-shown window (true:
// handled). `initiating_origin`: the origin that started the navigation, which Chrome's dialog names and remembers
// "Always allow" for (an extension's chrome.tabs.update is the extension's own, bug-785).
using ExternalProtocolHook = bool (*)(content::WebContents* contents,
                                      const GURL& url,
                                      bool user_gesture,
                                      const std::optional<url::Origin>& initiating_origin);
inline ExternalProtocolHook g_external_protocol = nullptr;

// Pesto's navigation throttles, for its pages' own navigations: a link that opens in a Peek, a page Pesto shows in
// its WebKit engine.
using NavigationThrottlesHook = void (*)(content::NavigationThrottleRegistry& registry);
inline NavigationThrottlesHook g_navigation_throttles = nullptr;

// A download a page of Pesto's starts: Pesto may take it instead (an Option-clicked link opens in Split View, as in
// Arc, bug-298). True: no download.
using DownloadInterceptHook = bool (*)(content::WebContents* contents, const GURL& url);
inline DownloadInterceptHook g_download_intercept = nullptr;

// Whether Pesto is closing this page of its own. Its beforeunload runs, as in Chrome, but it never asks "Leave site?":
// a tab closed in Pesto goes, as in Arc (patches/pesto-close-without-asking.patch, bug-705).
using ClosingWithoutAskingHook = bool (*)(content::WebContents* contents);
inline ClosingWithoutAskingHook g_closing_without_asking = nullptr;

// Whether Pesto manages an installed extension in this profile: a shared extension, which Pesto's Settings keep in
// every profile the person picked (bug-595). chrome://extensions says "Managed by Pesto" for it instead of
// nothing; Pesto's ManagementPolicy provider keeps it installed (patches/extension-managed-by-pesto.patch).
using ExtensionManagedHook = bool (*)(content::BrowserContext* context, const std::string& extension_id);
inline ExtensionManagedHook g_extension_managed = nullptr;

// A shared extension whose data comes from the profile it was set up in (bug-595's follow-up): the context
// whose chrome.storage.local and .sync it reads and writes from `context`, `context` itself when it isn't one or that
// profile hasn't loaded (patches/extension-shared-storage.patch).
using ExtensionStorageContextHook = content::BrowserContext* (*)(content::BrowserContext* context,
                                                                 const std::string& extension_id);
inline ExtensionStorageContextHook g_extension_storage_context = nullptr;

// The loaded contexts that use `context`'s data for `extension_id`, which storage.onChanged reaches too.
using ExtensionStoragePeersHook = std::vector<content::BrowserContext*> (*)(content::BrowserContext* context,
                                                                           const std::string& extension_id);
inline ExtensionStoragePeersHook g_extension_storage_peers = nullptr;

// Adaptive Dark Mode (Safari 27.3 design): whether a page of Pesto's is darkened at paint time by
// Blink's DarkModeFilter (patches/pesto-adaptive-dark-mode.patch). Null until Pesto configures it;
// when true, GetPreferredColorScheme answers dark (so color-scheme: light dark pages keep their
// own dark style) and OverrideWebPreferences / OverrideWebPreferencesAfterNavigation set
// force_dark_mode_enabled per WebContents with no CSS injection.
using AdaptiveDarkWebContentHook = bool (*)(content::WebContents* contents);
inline AdaptiveDarkWebContentHook g_adaptive_dark_web_content = nullptr;

}  // namespace pesto

#endif  // CHROME_BROWSER_PESTO_ENGINE_HOOKS_H_
