#include "ContentBlockerShim.h"
#include "HashContentBlocker.h"

extern "C" size_t hash_blocker_load(const char* text) {
    hash_blocker::Publish(hash_blocker::ParseList(text));
    hash_blocker::Enabled().store(true);
    return hash_blocker::Count();
}

extern "C" bool hash_blocker_should_block(const char* request_host, const char* page_host) {
    return hash_blocker::ShouldBlock(hash_blocker::NormalizeHost(request_host), hash_blocker::NormalizeHost(page_host));
}
