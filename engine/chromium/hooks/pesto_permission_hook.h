// Pesto's hook into Chrome's permission prompts (engine/chromium in the Pesto repository; patches/pesto-permissions.patch).
// //pesto sets it; Chrome never does.
#ifndef CHROME_BROWSER_PESTO_PERMISSION_HOOK_H_
#define CHROME_BROWSER_PESTO_PERMISSION_HOOK_H_

#include <memory>

#include "components/permissions/permission_prompt.h"

namespace pesto {

// The prompt for a page of Pesto's: Pesto's own (its app asks), or nullptr for a page that isn't Pesto's, which gets
// Chrome's.
using PermissionPromptHook = std::unique_ptr<permissions::PermissionPrompt> (*)(
    content::WebContents* web_contents,
    permissions::PermissionPrompt::Delegate* delegate);
inline PermissionPromptHook g_permission_prompt = nullptr;

}  // namespace pesto

#endif  // CHROME_BROWSER_PESTO_PERMISSION_HOOK_H_
