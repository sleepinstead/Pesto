// Hash's hook into Chrome's password bubble (engine/chromium in the Hash repository;
// patches/hash-password-save-prompt.patch). //hash sets both; Chrome never does.
#ifndef CHROME_BROWSER_HASH_PASSWORD_PROMPT_HOOK_H_
#define CHROME_BROWSER_HASH_PASSWORD_PROMPT_HOOK_H_

namespace content {
class WebContents;
}

namespace hash {

// Chrome is about to show its password bubble for `web_contents` (PasswordBubbleViewBase::ShowBubble): Hash may ask a
// "Save password?" in its own sheet instead (bug-1513). True when Hash took it, and Chrome shows nothing: Hash then
// answers it as the bubble would, through a SaveUpdateBubbleController of its own. False shows Chrome's bubble.
using PasswordPromptHook = bool (*)(content::WebContents* web_contents, bool user_action);
inline PasswordPromptHook g_password_prompt = nullptr;

// Chrome takes its password bubble down: the one up, wherever it is (`web_contents` null, CloseCurrentBubble), or the
// one for `web_contents` (TabDialogsViews::HideManagePasswordsBubble). Hash's sheet goes the same way, unanswered.
using PasswordPromptCloseHook = void (*)(content::WebContents* web_contents);
inline PasswordPromptCloseHook g_password_prompt_close = nullptr;

}  // namespace hash

#endif  // CHROME_BROWSER_HASH_PASSWORD_PROMPT_HOOK_H_
