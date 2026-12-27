#ifndef RUNNER_STEAM_BUILDS_H_
#define RUNNER_STEAM_BUILDS_H_

#include <windows.h>

#include <cstdint>
#include <filesystem>
#include <vector>

namespace atlas::builds {
using Bytes = std::vector<uint8_t>;

struct Location {
  DWORD account = 0;
  std::filesystem::path file;
  std::filesystem::path backups;
};

struct Snapshot {
  DWORD account = 0;
  Bytes contents;
};

// Only the production resolver reads Steam. The native smoke test supplies a
// temporary directory through this seam, never through the platform channel.
using Resolve = const char* (*)(Location*);
const char* CurrentLocation(Location* location);
const char* Read(Resolve resolve, Snapshot* snapshot);
const char* Commit(Resolve resolve, DWORD account, const Bytes& before,
                   const Bytes& after);
}  // namespace atlas::builds

#endif  // RUNNER_STEAM_BUILDS_H_
