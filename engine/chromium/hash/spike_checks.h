// The engine test build's checks (docs/chromium-engine.md, step 1). With --hash-spike, the browser
// process runs them once Chrome has started and prints "HASH-SPIKE PASS|FAIL <check>" lines, then quits.
#ifndef HASH_SPIKE_CHECKS_H_
#define HASH_SPIKE_CHECKS_H_

#include <memory>

class ChromeBrowserMainExtraParts;

namespace hash {

std::unique_ptr<ChromeBrowserMainExtraParts> MakeSpikeParts();

}  // namespace hash

#endif  // HASH_SPIKE_CHECKS_H_
