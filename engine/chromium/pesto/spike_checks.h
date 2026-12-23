// The engine test build's checks (docs/chromium-engine.md, step 1). With --pesto-spike, the browser
// process runs them once Chrome has started and prints "PESTO-SPIKE PASS|FAIL <check>" lines, then quits.
#ifndef PESTO_SPIKE_CHECKS_H_
#define PESTO_SPIKE_CHECKS_H_

#include <memory>

class ChromeBrowserMainExtraParts;

namespace pesto {

std::unique_ptr<ChromeBrowserMainExtraParts> MakeSpikeParts();

}  // namespace pesto

#endif  // PESTO_SPIKE_CHECKS_H_
