#include "ContentBlockerShim.h"
#include "PestoContentBlocker.h"

extern "C" size_t pesto_blocker_load(const char* text) {
    pesto_blocker::Publish(pesto_blocker::ParseList(text));
    pesto_blocker::Enabled().store(true);
    return pesto_blocker::Count();
}

extern "C" bool pesto_blocker_should_block(const char* request_host, const char* page_host) {
    return pesto_blocker::ShouldBlock(pesto_blocker::NormalizeHost(request_host), pesto_blocker::NormalizeHost(page_host));
}
