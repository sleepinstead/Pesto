// Shared extensions (bug-595): an extension Pesto's Settings ▸ Extensions keeps in every profile, or
// every one the person left it in. Pesto decides which; Chrome keeps it installed there (a ManagementPolicy provider:
// chrome://extensions has no Remove for it, chrome.management.uninstall and the Web Store's "Remove from Chrome"
// are refused) and chrome://extensions says it is managed by Pesto (patches/extension-managed-by-pesto.patch).
#ifndef PESTO_MANAGED_EXTENSIONS_H_
#define PESTO_MANAGED_EXTENSIONS_H_

#include <map>
#include <set>
#include <string>

class Profile;

namespace pesto {

// Profile folder name ("Default", "Profile <id>") → the extension IDs Pesto manages there. Replaces the whole map;
// profiles that load later take theirs as they load.
void SetManagedExtensions(std::map<std::string, std::set<std::string>> ids_by_profile);

// A profile loaded (pesto/profile_prefs.mm): its management policy asks Pesto from now on.
void WatchManagedExtensions(Profile* profile);

// Whether Pesto manages `extension_id` in `profile`.
bool IsManagedExtension(const Profile* profile, const std::string& extension_id);

// A shared extension whose data is one profile's (bug-595's follow-up): `home`, the profile folder it was set
// up in, and the folders that use its chrome.storage (home among them).
struct SharedStorage {
  std::string home;
  std::set<std::string> profiles;
};

// Extension ID → its shared storage. Replaces the whole map. Sets the storage hooks (patches/extension-shared-storage.patch).
void SetSharedExtensionStorage(std::map<std::string, SharedStorage> by_extension);

// chrome://extensions' words for it.
inline constexpr char kManagedByPesto[] = "Managed by Pesto";

}  // namespace pesto

#endif  // PESTO_MANAGED_EXTENSIONS_H_
