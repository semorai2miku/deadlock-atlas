#include "flutter_window.h"

#include <algorithm>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
using Value = flutter::EncodableValue;
constexpr UINT kPrepareViewport = WM_APP + 37;
constexpr UINT_PTR kSettleTimer = 0xDA51;
constexpr UINT kStartupLeaseMs = 6000;
constexpr UINT kQuietMs = 1500;
constexpr UINT kInputGraceMs = 400;
constexpr unsigned int kMaxDeferrals = 4;
constexpr LONG kWidthStep = 448;
constexpr LONG kHeightStep = 240;

// Keep a small drag margin. Reserve a full work area only briefly at
// startup or when the user approaches a resize control.
SIZE ReserveSize(HWND window, const RECT& client, bool prime, bool rest) {
  MONITORINFO info{};
  info.cbSize = sizeof(info);
  const auto monitor = MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST);
  if (!GetMonitorInfo(monitor, &info)) return {client.right, client.bottom};

  const auto& work = info.rcWork;
  const LONG width = std::max(client.right, work.right - work.left);
  const LONG height = std::max(client.bottom, work.bottom - work.top);
  constexpr int64_t kWarmPixels = 3840LL * 2160;
  if (prime && static_cast<int64_t>(width) * height <= kWarmPixels) {
    return {width, height};
  }
  return {std::min(width, client.right + (rest ? 128 : kWidthStep)),
          std::min(height, client.bottom + (rest ? 64 : kHeightStep))};
}

// A user-initiated hint, never proof of identity. Zero means signed out.
void ReadActiveAccount(const flutter::MethodCall<Value>& call,
                       std::unique_ptr<flutter::MethodResult<Value>> result) {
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
  steam_channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      flutter_controller_->engine()->messenger(), "dev.semorai.luma/steam",
      &flutter::StandardMethodCodec::GetInstance());
  steam_channel_->SetMethodCallHandler(ReadActiveAccount);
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
  viewport_channel_.reset();
  steam_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::NoteInput(const MSG& message) {
  if (!viewport_enabled_) return;
  last_input_ = GetTickCount64();
  if (message.message != WM_KEYDOWN && message.message != WM_SYSKEYDOWN) return;
  if (message.lParam & (1LL << 30)) return;
  if ((message.message == WM_KEYDOWN &&
       (message.wParam == VK_LWIN || message.wParam == VK_RWIN)) ||
      (message.message == WM_SYSKEYDOWN && message.wParam == VK_SPACE)) {
    PrepareResize(Surface::kPrime);
  }
}

void FlutterWindow::SettleLater() {
  if (sizing_) return;
  settle_deferrals_ = 0;
  SetTimer(GetHandle(), kSettleTimer, kQuietMs, nullptr);
}

void FlutterWindow::PrepareResize(Surface plan) {
  if (sizing_ || IsZoomed(GetHandle())) return;
  if (plan > preparing_) {
    preparing_ = plan;
    PostMessage(GetHandle(), kPrepareViewport, 1, 0);
  }
  SettleLater();
}

// Resolving a Flutter child HWND resize can synchronously wait for a frame.
// Publish the visible client area before changing the surface. During the
// gesture the parent clips the child; only out-of-bounds drags need to grow it.
void FlutterWindow::SyncViewport(Surface plan) {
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

    if (plan != Surface::kKeep && !IsZoomed(GetHandle())) {
      const bool rest = plan == Surface::kRest;
      target = ReserveSize(GetHandle(), client, plan == Surface::kPrime, rest);
      if (!rest) {
        // A border hint must never shrink an existing larger reservation.
        target.cx = std::max(target.cx, surface.right);
        target.cy = std::max(target.cy, surface.bottom);
      } else if (surface.right <= target.cx && surface.bottom <= target.cy &&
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
      SyncViewport(wparam ? preparing_ : Surface::kPrime);
      if (viewport_enabled_ && !wparam) {
        // A launch shortcut or a quick maximize may have no pointer lead-in.
        // Keep the first reservation only until the window is in use.
        preparing_ = Surface::kPrime;
        settle_deferrals_ = 0;
        SetTimer(hwnd, kSettleTimer, kStartupLeaseMs, nullptr);
      }
      return 0;
    case WM_SETCURSOR:
      if (viewport_enabled_ && preparing_ != Surface::kKeep &&
          LOWORD(lparam) == HTCLIENT &&
          !sizing_) {
        preparing_ = Surface::kKeep;
        SettleLater();
      }
      break;
    case WM_NCMOUSEMOVE:
    case WM_NCLBUTTONDOWN:
      if (viewport_enabled_ &&
          (wparam == HTMAXBUTTON || wparam == HTCAPTION ||
           (wparam >= HTLEFT && wparam <= HTBOTTOMRIGHT))) {
        PrepareResize(wparam >= HTLEFT ? Surface::kDrag : Surface::kPrime);
      }
      break;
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
        // Do not rebuild the surface in the middle of a menu animation or
        // scroll. Cap the extra lifetime even under constant pointer motion.
        if (settle_deferrals_ < kMaxDeferrals &&
            GetTickCount64() - last_input_ < kInputGraceMs) {
          ++settle_deferrals_;
          SetTimer(hwnd, kSettleTimer, kInputGraceMs, nullptr);
          return 0;
        }
        preparing_ = Surface::kKeep;
        SyncViewport(Surface::kRest);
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
