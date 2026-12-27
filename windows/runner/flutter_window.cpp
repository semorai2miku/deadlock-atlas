#include "flutter_window.h"

#include <algorithm>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "steam_builds.h"

namespace {
using Value = flutter::EncodableValue;
constexpr UINT kPrepareViewport = WM_APP + 37;
constexpr UINT_PTR kSettleTimer = 0xDA51;
constexpr UINT kQuietMs = 1500;
constexpr UINT kInputGraceMs = 400;
constexpr unsigned int kMaxDeferrals = 4;
constexpr LONG kWidthStep = 448;
constexpr LONG kHeightStep = 240;

// Keep one stable surface for ordinary window / maximize transitions. On
// large displays or small windows use a short drag margin instead. This
// bounds the extra area to about 8.6 MiB per 32-bit buffer on common screens.
SIZE RestSize(HWND window, const RECT& client) {
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  const auto monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  if (!GetMonitorInfo(monitor, &info)) return {client.right, client.bottom};

  const auto& work = info.rcWork;
  const LONG width = std::max(client.right, work.right - work.left);
  const LONG height = std::max(client.bottom, work.bottom - work.top);
  const auto pixels = static_cast<int64_t>(width) * height;
  const auto visible = static_cast<int64_t>(client.right) * client.bottom;
  if (pixels <= 2560LL * 1440 && pixels - visible <= 2250000) {
    return {width, height};
  }
  return {std::min(width, client.right + 128),
          std::min(height, client.bottom + 64)};
}

void HandleSteam(const flutter::MethodCall<Value>& call,
                       std::unique_ptr<flutter::MethodResult<Value>> result) {
  namespace builds = atlas::builds;
  if (call.method_name() == "readBuilds") {
    builds::Snapshot snapshot;
    if (auto error = builds::Read(builds::CurrentLocation, &snapshot)) {
      result->Error(error, "Cannot read build cache");
      return;
    }
    result->Success(Value(flutter::EncodableList{
        Value(static_cast<int64_t>(snapshot.account)), Value(std::move(snapshot.contents))}));
    return;
  }
  if (call.method_name() == "commitBuilds") {
    const auto list = std::get_if<flutter::EncodableList>(call.arguments());
    if (!list || list->size() != 3 ||
        !(std::holds_alternative<int32_t>(list->at(0)) ||
          std::holds_alternative<int64_t>(list->at(0)))) {
      result->Error("unsupported", "Invalid build request");
      return;
    }
    const auto account = list->at(0).LongValue();
    const auto before = std::get_if<builds::Bytes>(&list->at(1));
    const auto after = std::get_if<builds::Bytes>(&list->at(2));
    if (!before || !after || account < 1 || account > MAXDWORD) {
      result->Error("unsupported", "Invalid build request");
      return;
    }
    if (auto error = builds::Commit(builds::CurrentLocation, static_cast<DWORD>(account),
                                    *before, *after)) {
      result->Error(error, "Cannot save private build");
      return;
    }
    result->Success();
    return;
  }

  // A hint for profile linking. Zero means signed out.
  if (call.method_name() != "activeAccount") {
    result->NotImplemented();
    return;
  }
  DWORD account = 0;
  DWORD bytes = sizeof(account);
  const LSTATUS status = RegGetValueW(
      HKEY_CURRENT_USER, L"Software\\Valve\\Steam\\ActiveProcess", L"ActiveUser",
      RRF_RT_REG_DWORD, nullptr, &account, &bytes);
  if (status == ERROR_FILE_NOT_FOUND || status == ERROR_PATH_NOT_FOUND ||
      (status == ERROR_SUCCESS && account == 0)) {
    result->Success();
  } else if (status == ERROR_SUCCESS) {
    result->Success(Value(static_cast<int64_t>(account)));
  } else {
    result->Error("unavailable", "Steam account not available");
  }
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  desktop_ = std::make_unique<DesktopControls>(
      GetHandle(), flutter_controller_->view()->GetNativeWindow(),
      flutter_controller_->engine()->messenger());
  steam_channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      flutter_controller_->engine()->messenger(), "dev.semorai.luma/steam",
      &flutter::StandardMethodCodec::GetInstance());
  steam_channel_->SetMethodCallHandler(HandleSteam);
  viewport_channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      flutter_controller_->engine()->messenger(), "dev.semorai.luma/viewport",
      &flutter::StandardMethodCodec::GetInstance());
  viewport_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<Value>& call,
             std::unique_ptr<flutter::MethodResult<Value>> result) {
        if (call.method_name() != "listen") {
          result->NotImplemented();
          return;
        }
        const auto enabled = std::get_if<bool>(call.arguments());
        viewport_enabled_ = enabled && *enabled;
        last_client_ = {};
        result->Success();
        // A surface change can synchronously request a Flutter frame. Finish
        // the listen call before allowing the engine to re-enter Dart.
        PostMessage(GetHandle(), kPrepareViewport, 0, 0);
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  viewport_enabled_ = false;
  desktop_.reset();
  viewport_channel_.reset();
  steam_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::NoteInput() {
  if (viewport_enabled_) last_input_ = GetTickCount64();
}

void FlutterWindow::SettleLater() {
  if (sizing_) return;
  settle_deferrals_ = 0;
  SetTimer(GetHandle(), kSettleTimer, kQuietMs, nullptr);
}

// Resolving a Flutter child HWND resize can synchronously wait for a frame.
// Publish the visible client area before changing the surface. During the
// gesture the parent clips the child; only out-of-bounds drags need to grow it.
void FlutterWindow::SyncViewport(bool settle) {
  if (!flutter_controller_ || IsIconic(GetHandle())) return;
  const RECT client = GetClientArea();
  if (client.right <= 0 || client.bottom <= 0) return;

  HWND view = flutter_controller_->view()->GetNativeWindow();
  RECT surface{};
  if (!GetClientRect(view, &surface)) return;
  SIZE target{client.right, client.bottom};
  if (viewport_enabled_) {
    if (last_client_.cx != client.right || last_client_.cy != client.bottom) {
      last_client_ = target;
      auto size = flutter::EncodableList{Value(static_cast<int>(client.right)),
                                         Value(static_cast<int>(client.bottom))};
      viewport_channel_->InvokeMethod("size",
                                      std::make_unique<Value>(std::move(size)));
    }

    if (settle && !IsZoomed(GetHandle())) {
      target = RestSize(GetHandle(), client);
      if (target.cx <= client.right + 128 && target.cy <= client.bottom + 64 &&
          surface.right <= target.cx && surface.bottom <= target.cy &&
          surface.right >= client.right + 32 &&
          surface.bottom >= client.bottom + 16) {
        return;
      }
    } else {
      const bool zoomed = IsZoomed(GetHandle());
      target.cx = client.right > surface.right
                      ? client.right + (zoomed ? 0 : kWidthStep)
                      : surface.right;
      target.cy = client.bottom > surface.bottom
                      ? client.bottom + (zoomed ? 0 : kHeightStep)
                      : surface.bottom;
    }
  }
  if (target.cx != surface.right || target.cy != surface.bottom) {
    SetWindowPos(view, nullptr, 0, 0, target.cx, target.cy,
                 SWP_NOMOVE | SWP_NOACTIVATE | SWP_NOZORDER);
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // A minimized window must not enter Flutter's irreversible exit animation.
  if (desktop_) {
    auto result = desktop_->HandleMessage(message, wparam, lparam);
    if (result) return *result;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case kPrepareViewport:
      SyncViewport(true);
      return 0;
    case WM_ENTERSIZEMOVE:
      sizing_ = true;
      KillTimer(hwnd, kSettleTimer);
      break;
    case WM_EXITSIZEMOVE:
      sizing_ = false;
      if (viewport_enabled_) SettleLater();
      break;
    case WM_TIMER:
      if (wparam == kSettleTimer) {
        KillTimer(hwnd, kSettleTimer);
        if (!viewport_enabled_ || sizing_) return 0;
        // Defer reclaiming excess space during menu animations or scrolling.
        if (settle_deferrals_ < kMaxDeferrals &&
            GetTickCount64() - last_input_ < kInputGraceMs) {
          ++settle_deferrals_;
          SetTimer(hwnd, kSettleTimer, kInputGraceMs, nullptr);
          return 0;
        }
        SyncViewport(true);
        return 0;
      }
      break;
    case WM_SIZE:
      if (wparam == SIZE_MINIMIZED) return 0;
      if (viewport_enabled_) {
        SyncViewport();
        SettleLater();
        return 0;
      }
      break;
    case WM_DPICHANGED:
    case WM_DISPLAYCHANGE:
    case WM_SETTINGCHANGE:
      if (viewport_enabled_ &&
          (message != WM_SETTINGCHANGE || wparam == SPI_SETWORKAREA)) {
        SettleLater();
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
