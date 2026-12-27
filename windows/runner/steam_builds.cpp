#include "steam_builds.h"

#include <shlobj.h>
#include <tlhelp32.h>

#include <algorithm>
#include <array>
#include <string>
#include <utility>

namespace atlas::builds {
namespace {
using Path = std::filesystem::path;
constexpr size_t kLimit = 8 * 1024 * 1024;
constexpr wchar_t kCache[] = L"cached_hero_builds.kv3";

class Handle {
 public:
  explicit Handle(HANDLE value) : value_(value) {}
  Handle(const Handle&) = delete;
  Handle& operator=(const Handle&) = delete;
  ~Handle() {
    if (valid()) CloseHandle(value_);
  }
  HANDLE get() const { return value_; }
  bool valid() const { return value_ != INVALID_HANDLE_VALUE; }

 private:
  const HANDLE value_;
};

const char* CheckGameClosed() {
  const Handle list(CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0));
  if (!list.valid()) return "access";
  PROCESSENTRY32W entry{};
  entry.dwSize = sizeof(entry);
  if (!Process32FirstW(list.get(), &entry)) return "access";
  do {
    for (const auto name : {L"deadlock.exe", L"project8.exe", L"citadel.exe"}) {
      if (_wcsicmp(entry.szExeFile, name) == 0) return "running";
    }
  } while (Process32NextW(list.get(), &entry));
  return GetLastError() == ERROR_NO_MORE_FILES ? nullptr : "access";
}

bool LocalFolder(const Path& directory, bool create) {
  if (!directory.is_absolute() || directory.root_name().native().size() != 2 ||
      GetDriveTypeW(directory.root_path().c_str()) != DRIVE_FIXED) {
    return false;
  }
  Path part = directory.root_path();
  for (const auto& item : directory.relative_path()) {
    if (item == L"." || item == L".." || item.native().find(L':') != std::wstring::npos) {
      return false;
    }
    part /= item;
    DWORD flags = GetFileAttributesW(part.c_str());
    if (flags == INVALID_FILE_ATTRIBUTES && create && GetLastError() == ERROR_FILE_NOT_FOUND) {
      if (!CreateDirectoryW(part.c_str(), nullptr) && GetLastError() != ERROR_ALREADY_EXISTS) {
        return false;
      }
      flags = GetFileAttributesW(part.c_str());
    }
    if (flags == INVALID_FILE_ATTRIBUTES || !(flags & FILE_ATTRIBUTE_DIRECTORY) ||
        (flags & FILE_ATTRIBUTE_REPARSE_POINT)) {
      return false;
    }
  }
  return true;
}

HANDLE OpenOriginal(const Path& file) {
  // Keep write-sharing disabled while comparing, backing up and replacing.
  return CreateFileW(file.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE,
                     nullptr, OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
}

bool ReadContents(HANDLE handle, Bytes* output, BY_HANDLE_FILE_INFORMATION* info) {
  if (!GetFileInformationByHandle(handle, info) || info->nNumberOfLinks != 1 ||
      (info->dwFileAttributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_READONLY |
                                 FILE_ATTRIBUTE_REPARSE_POINT)) ||
      info->nFileSizeHigh != 0 || info->nFileSizeLow < 120 ||
      info->nFileSizeLow > kLimit) {
    return false;
  }
  output->resize(info->nFileSizeLow);
  DWORD read = 0;
  return ReadFile(handle, output->data(), info->nFileSizeLow, &read, nullptr) &&
         read == info->nFileSizeLow;
}

bool Matches(const Path& file, const Bytes& expected,
             const BY_HANDLE_FILE_INFORMATION* original = nullptr) {
  Handle check(OpenOriginal(file));
  BY_HANDLE_FILE_INFORMATION current{};
  Bytes content;
  if (!check.valid() || !ReadContents(check.get(), &content, &current)) return false;
  if (original && (current.dwVolumeSerialNumber != original->dwVolumeSerialNumber ||
                   current.nFileIndexHigh != original->nFileIndexHigh ||
                   current.nFileIndexLow != original->nFileIndexLow)) {
    return false;
  }
  return content == expected;
}

bool WriteNew(const Path& file, const Bytes& data) {
  bool written = false;
  {
    Handle handle(CreateFileW(file.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW,
                              FILE_ATTRIBUTE_NORMAL, nullptr));
    if (!handle.valid()) return false;
    DWORD count = 0;
    written = WriteFile(handle.get(), data.data(), static_cast<DWORD>(data.size()),
                        &count, nullptr) &&
              count == data.size() && FlushFileBuffers(handle.get());
  }
  if (written && Matches(file, data)) return true;
  DeleteFileW(file.c_str());
  return false;
}

const char* Recheck(Resolve resolve, const Location& previous) {
  Location next;
  if (auto issue = resolve(&next)) return issue;
  if (next.account != previous.account || next.file != previous.file ||
      next.backups != previous.backups) return "accountChanged";
  if (!LocalFolder(next.file.parent_path(), false) ||
      !LocalFolder(next.backups, false)) return "access";
  return nullptr;
}

std::wstring FileStamp(DWORD account) {
  FILETIME time{};
  GetSystemTimePreciseAsFileTime(&time);
  const auto stamp = (static_cast<uint64_t>(time.dwHighDateTime) << 32) | time.dwLowDateTime;
  return std::to_wstring(account) + L"-" + std::to_wstring(stamp) + L"-" +
         std::to_wstring(GetCurrentProcessId());
}
}  // namespace

const char* CurrentLocation(Location* out) {
  DWORD account = 0;
  DWORD bytes = sizeof(account);
  if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Valve\\Steam\\ActiveProcess",
                   L"ActiveUser", RRF_RT_REG_DWORD, nullptr, &account, &bytes) !=
          ERROR_SUCCESS || !account) return "noAccount";
  if (auto issue = CheckGameClosed()) return issue;
  std::array<wchar_t, 4096> path{};
  bytes = static_cast<DWORD>(sizeof(path));
  if (RegGetValueW(HKEY_CURRENT_USER, L"Software\\Valve\\Steam", L"SteamPath",
                   RRF_RT_REG_SZ, nullptr, path.data(), &bytes) != ERROR_SUCCESS ||
      !path[0]) return "noCache";
  const auto user = std::to_wstring(account);
  out->account = account;
  out->file = Path(path.data()).make_preferred() / L"userdata" / user /
              L"1422450" / L"remote" / L"cfg" / kCache;
  PWSTR local = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &local))) {
    return "access";
  }
  out->backups = Path(local) / L"DeadlockAtlas" / L"BuildBackups";
  CoTaskMemFree(local);
  return nullptr;
}

const char* Read(Resolve resolve, Snapshot* snapshot) {
  Location location;
  if (auto issue = resolve(&location)) return issue;
  if (!LocalFolder(location.file.parent_path(), false)) return "noCache";
  const Handle handle(OpenOriginal(location.file));
  if (!handle.valid()) return GetLastError() == ERROR_FILE_NOT_FOUND ? "noCache" : "access";
  BY_HANDLE_FILE_INFORMATION info{};
  if (!ReadContents(handle.get(), &snapshot->contents, &info)) return "unsupported";
  snapshot->account = location.account;
  return nullptr;
}

const char* Commit(Resolve resolve, DWORD account, const Bytes& before,
                   const Bytes& after) {
  // The renderer cannot supply a path. Only allow KV3 v5 replacements of
  // existing cache files with an identical format identifier and a trailer.
  constexpr std::array<uint8_t, 4> magic{5, 0x33, 0x56, 0x4b};
  constexpr std::array<uint8_t, 4> end{0x00, 0xdd, 0xee, 0xff};
  if (before.size() < 120 || after.size() < 120 || before == after ||
      before.size() > kLimit || after.size() > kLimit ||
      !std::equal(magic.begin(), magic.end(), before.begin()) ||
      !std::equal(before.begin(), before.begin() + 20, after.begin()) ||
      !std::equal(end.begin(), end.end(), after.end() - 4)) return "unsupported";
  Location location;
  if (auto issue = resolve(&location)) return issue;
  if (account == 0 || account != location.account) return "accountChanged";
  const Path& file = location.file;
  if (file.filename() != kCache || !LocalFolder(file.parent_path(), false)) return "noCache";
  const Handle original(OpenOriginal(file));
  if (!original.valid()) return "access";
  BY_HANDLE_FILE_INFORMATION info{};
  Bytes current;
  if (!ReadContents(original.get(), &current, &info)) return "access";
  if (current != before) return "changed";

  const auto stamp = FileStamp(account);
  const auto backup = location.backups / (L"hero-builds-" + stamp + L".kv3");
  if (!LocalFolder(location.backups, true)) return "access";
  if (auto issue = Recheck(resolve, location)) return issue;
  if (!WriteNew(backup, before)) return "access";
  const auto staging = file.parent_path() / (L".atlas-" + stamp + L".tmp");
  if (!WriteNew(staging, after)) return "access";
  const char* error = Recheck(resolve, location);
  if (!error && !Matches(file, before, &info)) error = "changed";
  if (!error && !Matches(staging, after)) error = "access";
  if (!error && ReplaceFileW(file.c_str(), staging.c_str(), nullptr, 0, nullptr, nullptr)) {
    return nullptr;
  }
  DeleteFileW(staging.c_str());
  return error ? error : "access";
}
}  // namespace atlas::builds
