// Hash's hook into Chrome's permission prompts (engine/chromium in the Hash repository; patches/hash-permissions.patch).
// //hash sets it; Chrome never does.
#ifndef CHROME_BROWSER_HASH_PERMISSION_HOOK_H_
#define CHROME_BROWSER_HASH_PERMISSION_HOOK_H_

#include <memory>

#include "components/permissions/permission_prompt.h"

namespace hash {

// The prompt for a page of Hash's: Hash's own (its app asks), or nullptr for a page that isn't Hash's, which gets
// Chrome's.
using PermissionPromptHook = std::unique_ptr<permissions::PermissionPrompt> (*)(
    content::WebContents* web_contents,
    permissions::PermissionPrompt::Delegate* delegate);
inline PermissionPromptHook g_permission_prompt = nullptr;

}  // namespace hash

#endif  // CHROME_BROWSER_HASH_PERMISSION_HOOK_H_
