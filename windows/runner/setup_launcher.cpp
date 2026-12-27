#include "setup_launcher.h"

#include <bcrypt.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <wrl/client.h>

#include <array>
#include <filesystem>
#include <memory>

namespace {
using Handle = std::unique_ptr<void, decltype(&CloseHandle)>;

// Check the bytes again after the attachment service has processed the file,
// then hold the same file read-only until the OS has opened it.
bool Matches(HANDLE file, const std::string& expected) {
  LARGE_INTEGER length{};
  if (expected.size() != 64 || !GetFileSizeEx(file, &length) ||
      length.QuadPart <= 0 || length.QuadPart > 128 * 1024 * 1024) {
    return false;
  }
  Handle mapping(CreateFileMappingW(file, nullptr, PAGE_READONLY, 0, 0, nullptr),
                 CloseHandle);
  if (!mapping) return false;
  auto bytes = static_cast<PUCHAR>(
      MapViewOfFile(mapping.get(), FILE_MAP_READ, 0, 0, 0));
  if (!bytes) return false;
  std::array<UCHAR, 32> digest{};
  auto status = BCryptHash(BCRYPT_SHA256_ALG_HANDLE, nullptr, 0, bytes,
                           length.LowPart, digest.data(),
                           static_cast<ULONG>(digest.size()));
  UnmapViewOfFile(bytes);
  if (status != 0) return false;
  constexpr char hex[] = "0123456789abcdef";
  std::string value;
  for (auto byte : digest) {
    value.push_back(hex[byte >> 4]);
    value.push_back(hex[byte & 15]);
  }
  return value == expected;
}
}  // namespace

bool LaunchAtlasSetup(HWND owner, const std::string& path,
                      const std::string& origin, const std::string& sha256) {
  constexpr char source[] =
      "https://github.com/semorai2miku/deadlock-atlas/releases/download/";
  if (origin.rfind(source, 0) != 0 || path.find('\0') != std::string::npos ||
      origin.find('\0') != std::string::npos) return false;
  auto file = std::filesystem::u8path(path);
  const auto name = file.filename().u8string();
  const auto folder = file.parent_path();
  std::error_code error;
  const auto temp = std::filesystem::temp_directory_path(error);
  if (error || !std::filesystem::equivalent(folder.parent_path(), temp, error) ||
      folder.filename().u8string().rfind("DeadlockAtlas-setup-", 0) != 0 ||
      name.rfind("Deadlock-Atlas-", 0) != 0 ||
      name != origin.substr(origin.find_last_of('/') + 1) ||
      file.extension() != L".exe") return false;

  Microsoft::WRL::ComPtr<IAttachmentExecute> attachment;
  const std::wstring url(origin.begin(), origin.end());
  if (FAILED(CoCreateInstance(CLSID_AttachmentServices, nullptr,
                              CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&attachment))) ||
      FAILED(attachment->SetLocalPath(file.c_str())) ||
      FAILED(attachment->SetSource(url.c_str())) ||
      FAILED(attachment->Save())) return false;

  HANDLE source_file = CreateFileW(file.c_str(), GENERIC_READ, FILE_SHARE_READ,
                                   nullptr, OPEN_EXISTING,
                                   FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (source_file == INVALID_HANDLE_VALUE) return false;
  Handle lock(source_file, CloseHandle);
  if (!Matches(lock.get(), sha256)) return false;
  const auto args = L"--update=" + std::to_wstring(GetCurrentProcessId());
  SHELLEXECUTEINFOW request{};
  request.cbSize = sizeof(request);
  request.hwnd = owner;
  request.lpFile = file.c_str();
  request.lpParameters = args.c_str();
  request.lpVerb = L"open";
  request.nShow = SW_SHOWNORMAL;
  request.fMask = SEE_MASK_NOASYNC;
  return ShellExecuteExW(&request) != FALSE;
}
