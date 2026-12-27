#include "steam_builds.h"

#include <cstdlib>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>

namespace {
namespace fs = std::filesystem;
using namespace atlas::builds;
Location sandbox;
int calls = 0;
int running_at = 0;
int switch_at = 0;

const char* ResolveFake(Location* result) {
  *result = sandbox;
  if (++calls == running_at) return "running";
  if (calls == switch_at) ++result->account;
  return nullptr;
}

void Check(bool test, const char* failure) {
  if (!test) {
    std::cerr << failure << " (" << GetLastError() << ")" << std::endl;
    std::exit(1);
  }
}

bool Is(const char* error, const std::string& expected) {
  return error && error == expected;
}

Bytes ReadFixture(const fs::path& file) {
  std::ifstream stream(file, std::ios::binary);
  const std::string data(std::istreambuf_iterator<char>{stream}, {});
  return Bytes(data.begin(), data.end());
}
}  // namespace

int main() {
  const auto root = fs::current_path() /
      (L"build-test-" + std::to_wstring(GetCurrentProcessId()) + L"-" +
       std::to_wstring(GetTickCount64()));
  Check(fs::create_directory(root), "New isolated folder");
  sandbox = {42, root / L"cfg" / L"cached_hero_builds.kv3",
             root / L"local" / L"BuildBackups"};
  Snapshot data;
  Check(Is(Read(ResolveFake, &data), "noCache"), "Missing directory");
  fs::create_directory(sandbox.file.parent_path());
  Check(Is(Read(ResolveFake, &data), "noCache"), "Missing cache");
  Bytes before{5, 0x33, 0x56, 0x4b};
  before.resize(120, 0);
  before.insert(before.end(), {0, 0xdd, 0xee, 0xff});
  Bytes after = before;
  after[90] = 1;
  {
    std::ofstream file(sandbox.file, std::ios::binary);
    file.write(reinterpret_cast<const char*>(before.data()), before.size());
  }
  Check(!Read(ResolveFake, &data) && data.account == 42 && data.contents == before,
        "Read matching snapshot");
  Check(Is(Commit(ResolveFake, 7, before, after), "accountChanged"), "Wrong account");
  Check(Is(Commit(ResolveFake, 42, after, before), "changed"), "Stale snapshot");
  Check(!fs::exists(sandbox.backups), "No backups before confirmation");
  const auto link = root / L"alias";
  fs::create_hard_link(sandbox.file, link);
  Check(Is(Commit(ResolveFake, 42, before, after), "access"), "Linked file");
  fs::remove(link);
  {
    const auto lock = CreateFileW(sandbox.file.c_str(), GENERIC_WRITE, FILE_SHARE_READ,
                                  nullptr, OPEN_EXISTING, 0, nullptr);
    Check(lock != INVALID_HANDLE_VALUE, "Lock fixture");
    Check(Is(Commit(ResolveFake, 42, before, after), "access"), "Busy file");
    CloseHandle(lock);
  }
  switch_at = calls + 2;
  Check(Is(Commit(ResolveFake, 42, before, after), "accountChanged"), "Account switched");
  running_at = calls + 3;
  Check(Is(Commit(ResolveFake, 42, before, after), "running"), "Game started");
  Check(ReadFixture(sandbox.file) == before, "Interrupted save preserved original");
  for (const auto& file : fs::directory_iterator(sandbox.file.parent_path())) {
    Check(file.path() == sandbox.file, "Staging cleanup");
  }
  const auto error = Commit(ResolveFake, 42, before, after);
  Check(!error, error ? error : "Success");
  Check(ReadFixture(sandbox.file) == after, "New file");
  Check(Is(Commit(ResolveFake, 42, before, after), "changed"), "Refuse stale retry");

  size_t count = 0;
  for (const auto& backup : fs::directory_iterator(sandbox.backups)) {
    Check(ReadFixture(backup.path()) == before, "Intact backup");
    ++count;
    fs::remove(backup.path());
  }
  Check(count == 2, "Distinct backups");
  fs::remove(sandbox.file);
  fs::remove(sandbox.file.parent_path());
  fs::remove(sandbox.backups);
  fs::remove(sandbox.backups.parent_path());
  Check(fs::remove(root), "All fixture files cleaned");
  std::cout << "Isolated private build file checks passed" << std::endl;
  return 0;
}
