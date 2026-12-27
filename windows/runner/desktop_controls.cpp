#include "desktop_controls.h"

#include <dwmapi.h>
#include <shellapi.h>
#include <windows.ui.viewmanagement.h>
#include <windowsx.h>
#include <wrl.h>
#include <wrl/wrappers/corewrappers.h>

#include "image_clipboard.h"
#include "resource.h"
#include "setup_launcher.h"

namespace {
using Value = flutter::EncodableValue;
constexpr UINT kTrayEvent = WM_APP + 40;
constexpr UINT kIconId = 1;
constexpr UINT kShow = 1;
constexpr UINT kQuit = 2;

// A portable client beside an installed copy must not inherit its setup choice.
Value InstallLanguage() {
  constexpr auto key = L"Software\\dev.semorai\\Deadlock Atlas";
  wchar_t folder[MAX_PATH]{}, module[MAX_PATH]{}, language[3]{};
  DWORD bytes = sizeof(folder);
  const DWORD count = GetModuleFileNameW(nullptr, module, MAX_PATH);
  if (count == 0 || count >= MAX_PATH ||
      RegGetValueW(HKEY_LOCAL_MACHINE, key, L"InstallDir", RRF_RT_REG_SZ,
                   nullptr, folder, &bytes) != ERROR_SUCCESS) {
    return Value();
  }
  const std::wstring path(module, count);
  const auto end = path.find_last_of(L'\\');
  std::wstring installed(folder);
  if (!installed.empty() && installed.back() == L'\\') installed.pop_back();
  if (end == std::wstring::npos ||
      _wcsicmp(path.substr(0, end).c_str(), installed.c_str()) != 0) {
    return Value();
  }
  bytes = sizeof(language);
  if (RegGetValueW(HKEY_LOCAL_MACHINE, key, L"Language", RRF_RT_REG_SZ,
                   nullptr, language, &bytes) == ERROR_SUCCESS) {
    if (wcscmp(language, L"en") == 0) return Value("en");
    if (wcscmp(language, L"zh") == 0) return Value("zh");
  }
  return Value();
}

int64_t ReadAccent() {
  using namespace ABI::Windows::UI::ViewManagement;
  using namespace Microsoft::WRL;
  using namespace Microsoft::WRL::Wrappers;
  RoInitializeWrapper runtime(RO_INIT_SINGLETHREADED);
  ComPtr<IInspectable> instance;
  ComPtr<IUISettings3> settings;
  ABI::Windows::UI::Color color{};
  if (SUCCEEDED(runtime) &&
      SUCCEEDED(RoActivateInstance(
          HStringReference(RuntimeClass_Windows_UI_ViewManagement_UISettings)
              .Get(),
          &instance)) &&
      SUCCEEDED(instance.As(&settings)) &&
      SUCCEEDED(settings->GetColorValue(UIColorType_Accent, &color))) {
    return 0xFF000000LL | (color.R << 16) | (color.G << 8) | color.B;
  }
  DWORD argb = 0;
  BOOL opaque = FALSE;
  if (SUCCEEDED(DwmGetColorizationColor(&argb, &opaque))) {
    return 0xFF000000LL | argb;
  }
  return 0xFF186BD5LL;
}

NOTIFYICONDATAW TrayIcon(HWND window) {
  NOTIFYICONDATAW icon{};
  icon.cbSize = sizeof(icon);
  icon.hWnd = window;
  icon.uID = kIconId;
  return icon;
}
}  // namespace

DesktopControls::DesktopControls(HWND window, HWND view,
                                 flutter::BinaryMessenger* messenger)
    : window_(window),
      taskbar_created_(RegisterWindowMessageW(L"TaskbarCreated")),
      maintenance_message_(RegisterWindowMessageW(
          L"dev.semorai.DeadlockAtlas.Maintenance.v1")),
      removal_message_(RegisterWindowMessageW(
          L"dev.semorai.DeadlockAtlas.Removal.v1")),
      channel_(messenger, "dev.semorai.luma/desktop",
               &flutter::StandardMethodCodec::GetInstance()),
      caption_(window, view, [this](bool pinned, bool zoomed, bool hover) {
        channel_.InvokeMethod("captionChanged",
            std::make_unique<Value>(flutter::EncodableList{
                Value(pinned), Value(zoomed), Value(hover)}));
      }) {
  channel_.SetMethodCallHandler(
      [this](const flutter::MethodCall<Value>& call,
             std::unique_ptr<flutter::MethodResult<Value>> result) {
        if (call.method_name() == "accent") {
          accent_ = ReadAccent();
          result->Success(Value(accent_));
        } else if (call.method_name() == "installLanguage") {
          result->Success(InstallLanguage());
        } else if (call.method_name() == "installUpdate") {
          const auto* args = std::get_if<flutter::EncodableList>(call.arguments());
          if (!args || args->size() != 3) {
            result->Success(Value(false));
            return;
          }
          const auto* path = std::get_if<std::string>(&args->at(0));
          const auto* url = std::get_if<std::string>(&args->at(1));
          const auto* hash = std::get_if<std::string>(&args->at(2));
          result->Success(Value(path && url && hash &&
              LaunchAtlasSetup(window_, *path, *url, *hash)));
        } else if (call.method_name() == "copyImage") {
          const auto* data = std::get_if<flutter::EncodableList>(call.arguments());
          if (!data || data->size() != 3) {
            result->Success(Value(false));
            return;
          }
          const auto* width = std::get_if<int32_t>(&data->at(0));
          const auto* height = std::get_if<int32_t>(&data->at(1));
          const auto* pixels = std::get_if<std::vector<uint8_t>>(&data->at(2));
          result->Success(Value(width && height && pixels &&
              image_clipboard::Copy(window_, *width, *height, *pixels)));
        } else if (call.method_name() == "enableCaption") {
          result->Success();
          caption_.Enable();
        } else if (call.method_name() == "togglePin") {
          result->Success();
          caption_.TogglePin();
        } else if (call.method_name() == "toggleMaximize") {
          result->Success();
          caption_.ToggleMaximize();
        } else if (call.method_name() == "minimize") {
          PostMessageW(window_, WM_SYSCOMMAND, SC_MINIMIZE, 0);
          result->Success();
        } else if (call.method_name() == "closeWindow") {
          PostMessageW(window_, WM_CLOSE, 0, 0);
          result->Success();
        } else if (call.method_name() == "language") {
          const auto language = std::get_if<std::string>(call.arguments());
          if (!language || (*language != "en" && *language != "zh")) {
            result->Error("invalid", "Unknown language");
            return;
          }
          english_ = *language == "en";
          SetWindowTextW(window_, Title());
          if (has_icon_) {
            auto icon = TrayIcon(window_);
            icon.uFlags = NIF_TIP | NIF_SHOWTIP;
            wcscpy_s(icon.szTip, Title());
            Shell_NotifyIconW(NIM_MODIFY, &icon);
          }
          result->Success();
        } else if (call.method_name() == "closeAction") {
          const auto action = std::get_if<std::string>(call.arguments());
          if (!action || (*action != "exit" && *action != "tray")) {
            result->Error("invalid", "Unknown close action");
            return;
          }
          keep_in_tray_ = *action == "tray";
          if (keep_in_tray_ && !quitting_) {
            AddIcon();
          } else {
            if (has_icon_ && !IsWindowVisible(window_) && !quitting_) Restore();
            RemoveIcon();
          }
          result->Success();
        } else if (call.method_name() == "restore") {
          Restore();
          result->Success();
        } else if (call.method_name() == "maintenanceReady" ||
                   call.method_name() == "maintenanceRefused") {
          const auto request = std::get_if<int32_t>(call.arguments());
          if (request && *request > 0 && *request == maintenance_request_) {
            maintenance_request_ = 0;
            if (call.method_name() == "maintenanceReady") Quit();
          }
          result->Success();
        } else if (call.method_name() == "quit") {
          result->Success();
          Quit();
        } else {
          result->NotImplemented();
        }
      });
}

DesktopControls::~DesktopControls() {
  RemoveIcon();
  channel_.SetMethodCallHandler(nullptr);
}

void DesktopControls::NotifyAccent() {
  if (!accent_) return;
  const auto next = ReadAccent();
  if (next == accent_) return;
  accent_ = next;
  channel_.InvokeMethod("accentChanged", std::make_unique<Value>(accent_));
}

const wchar_t* DesktopControls::Title() const {
  return english_ ? L"Deadlock Atlas"
                  : L"\u5F02\u9501\u56FE\u9274 \u00B7 Deadlock Atlas";
}

bool DesktopControls::AddIcon() {
  if (has_icon_) return true;
  auto icon = TrayIcon(window_);
  icon.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  icon.uCallbackMessage = kTrayEvent;
  icon.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(icon.szTip, Title());
  if (!icon.hIcon || !Shell_NotifyIconW(NIM_ADD, &icon)) return false;
  icon.uVersion = NOTIFYICON_VERSION_4;
  if (!Shell_NotifyIconW(NIM_SETVERSION, &icon)) {
    Shell_NotifyIconW(NIM_DELETE, &icon);
    return false;
  }
  has_icon_ = true;
  return true;
}

void DesktopControls::RemoveIcon() {
  if (!has_icon_) return;
  has_icon_ = false;
  auto icon = TrayIcon(window_);
  Shell_NotifyIconW(NIM_DELETE, &icon);
}

void DesktopControls::Restore() {
  ShowWindow(window_, IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  SetForegroundWindow(window_);
}

void DesktopControls::ShowMenu(POINT point) {
  HMENU menu = CreatePopupMenu();
  if (!menu) return;
  AppendMenuW(menu, MF_STRING, kShow, english_ ? L"Open Deadlock Atlas" : L"\u6253\u5F00\u5F02\u9501\u56FE\u9274");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kQuit, english_ ? L"Quit" : L"\u9000\u51FA\u5E94\u7528");
  SetForegroundWindow(window_);
  const int command = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY, point.x, point.y,
      0, window_, nullptr);
  DestroyMenu(menu);
  PostMessage(window_, WM_NULL, 0, 0);
  if (command == kShow) Restore();
  if (command == kQuit) Quit();
}

void DesktopControls::Quit() {
  if (quitting_) return;
  quitting_ = true;
  RemoveIcon();
  // Let Flutter finish its normal exit request and shutdown animation.
  PostMessage(window_, WM_CLOSE, 0, 0);
}

// Setup sends a positive request ID, polls with 0, and withdraws with -ID.
// A stale reply must never close a window after the operation was cancelled.
LRESULT DesktopControls::Maintenance(WPARAM process, LPARAM request,
                                    bool removal) {
  constexpr LRESULT pending = 1, closing = 2, refused = 3;
  if (process != GetCurrentProcessId()) return refused;
  if (quitting_) return closing;
  if (request > 0 && request <= INT32_MAX) {
    if (maintenance_request_ != 0) return refused;
    maintenance_request_ = static_cast<int32_t>(request);
    channel_.InvokeMethod(removal ? "prepareRemoval" : "prepareMaintenance",
                          std::make_unique<Value>(maintenance_request_));
  } else if (request < 0 && request == -maintenance_request_) {
    const auto previous = maintenance_request_;
    maintenance_request_ = 0;
    channel_.InvokeMethod("withdrawMaintenance",
                          std::make_unique<Value>(previous));
  }
  return maintenance_request_ ? pending : refused;
}

std::optional<LRESULT> DesktopControls::HandleMessage(UINT message,
                                                      WPARAM wparam,
                                                      LPARAM lparam) {
  if (maintenance_message_ && message == maintenance_message_) {
    return Maintenance(wparam, lparam, false);
  }
  if (removal_message_ && message == removal_message_) {
    return Maintenance(wparam, lparam, true);
  }
  if (auto result = caption_.HandleMessage(message, wparam, lparam)) return result;
  if (taskbar_created_ && message == taskbar_created_ && keep_in_tray_ &&
      !quitting_) {
    // Explorer may restart while the window is hidden. Never strand the app.
    has_icon_ = false;
    if (!AddIcon() && !IsWindowVisible(window_)) Restore();
    return 0;
  }
  switch (message) {
    case WM_CLOSE:
      if (quitting_ || !keep_in_tray_) break;
      if (AddIcon()) {
        ShowWindow(window_, SW_HIDE);
      } else {
        ShowWindow(window_, SW_MINIMIZE);
      }
      return 0;
    case kTrayEvent:
      if (!has_icon_ || HIWORD(lparam) != kIconId) break;
      switch (LOWORD(lparam)) {
        case NIN_SELECT:
        case NIN_KEYSELECT:
          Restore();
          break;
        case WM_CONTEXTMENU:
          ShowMenu({GET_X_LPARAM(wparam), GET_Y_LPARAM(wparam)});
          break;
      }
      return 0;
    case WM_DWMCOLORIZATIONCOLORCHANGED:
    case WM_THEMECHANGED:
    case WM_SETTINGCHANGE:
      NotifyAccent();
      break;
  }
  return std::nullopt;
}
