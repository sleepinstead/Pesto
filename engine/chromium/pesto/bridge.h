// What Pesto's start-up part (engine_main.mm) calls in the bridge (bridge.mm).
#ifndef PESTO_BRIDGE_H_
#define PESTO_BRIDGE_H_

#include <string>

namespace base {
class DictValue;
}  // namespace base

namespace content {
class WebContents;
}  // namespace content

namespace pesto {

// Chrome is up (PostBrowserStart): runs what Pesto's app asked for with +[PestoEngineRuntime whenReady:].
void RunReadyBlocks();

// Chrome's main loop ended (PostMainMessageLoopRun): the bridge lets go of what it watches before Chrome tears it
// down (lists that must be empty by then).
void StopBridge();

// Pesto.debug* methods (page_protocol.mm) that let a scenario reach what Chrome does to the bridge's hidden pieces.
// False when `method` is none of them.
bool HandleDebugMethod(content::WebContents* contents,
                       const std::string& method,
                       const base::DictValue* params,
                       base::DictValue* result,
                       std::string* error);

}  // namespace pesto

#endif  // PESTO_BRIDGE_H_
