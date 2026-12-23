// Pesto's hook into Chrome's extension install prompt (engine/chromium in the Pesto repository;
// patches/pesto-extension-install-prompt.patch). //pesto sets it; Chrome never does.
#ifndef CHROME_BROWSER_PESTO_EXTENSION_INSTALL_HOOK_H_
#define CHROME_BROWSER_PESTO_EXTENSION_INSTALL_HOOK_H_

#include <memory>

#include "base/time/time.h"
#include "chrome/browser/extensions/extension_install_prompt.h"

class ExtensionInstallPromptShowParams;

namespace pesto {

// Chrome is about to show its install dialog for `prompt`: Pesto may ask it in its own sheet instead (bug-998).
// True when Pesto took it: it moved `show_params`, `done` and `prompt` out and runs `done` once, as the dialog would,
// and Chrome shows nothing. False leaves all three as they were, and Chrome's dialog shows. `accept_delay` is how long
// Chrome's dialog keeps its accept button off after it shows (g_install_delay_in_ms), which Pesto's sheet keeps too.
using ExtensionInstallPromptHook = bool (*)(std::unique_ptr<ExtensionInstallPromptShowParams>& show_params,
                                            ExtensionInstallPrompt::DoneCallback& done,
                                            std::unique_ptr<extensions::InstallPromptData>& prompt,
                                            base::TimeDelta accept_delay);
inline ExtensionInstallPromptHook g_extension_install_prompt = nullptr;

}  // namespace pesto

#endif  // CHROME_BROWSER_PESTO_EXTENSION_INSTALL_HOOK_H_
