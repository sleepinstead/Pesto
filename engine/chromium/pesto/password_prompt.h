// Pesto's sheet for Chrome's "Save password?" bubble (password_prompt.mm says what it is).
#ifndef PESTO_PASSWORD_PROMPT_H_
#define PESTO_PASSWORD_PROMPT_H_

#import <Foundation/Foundation.h>

namespace content {
class WebContents;
}

namespace pesto {

// Takes Pesto's sheet down unanswered: Chrome took the prompt away.
using PasswordPromptWithdraw = void (^)(void);
// Asks Pesto's app for the page `contents`: the prompt as PestoCore's PasswordSavePrompt reads it (its keys in
// PasswordSavePrompt.Key), and `answer` to call once with a PasswordSavePrompt.Answer raw value. Returns how to take
// the sheet down, or nil when the app leaves the prompt to Chrome's bubble.
using PasswordPromptAsker = PasswordPromptWithdraw (^)(content::WebContents* contents,
                                                      NSDictionary<NSString*, id>* prompt,
                                                      void (^answer)(NSInteger answer));

// chrome/browser/pesto_password_prompt_hook.h's g_password_prompt: true when `ask` took a "Save password?" for
// `contents`; false (any other bubble, or the app left it) and Chrome shows its own.
bool TakePasswordPrompt(content::WebContents* contents, bool user_action, PasswordPromptAsker ask);

// chrome/browser/pesto_password_prompt_hook.h's g_password_prompt_close: the sheet up for `contents`, or the one up
// anywhere when null, goes unanswered.
void ClosePasswordPrompt(content::WebContents* contents);

}  // namespace pesto

#endif  // PESTO_PASSWORD_PROMPT_H_
