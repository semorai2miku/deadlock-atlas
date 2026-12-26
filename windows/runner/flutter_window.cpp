#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
using Value = flutter::EncodableValue;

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
        if (!viewport_enabled_) FinishResize();
        result->Success();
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
  viewport_channel_.reset();
  steam_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

// Resizing the Flutter HWND recreates its rendering surface synchronously.
// The parent clips the child, so during a drag the surface only needs to
// grow when we run out of room. Dart lays out the real visible client area.
void FlutterWindow::ResizeViewport() {
  const RECT client = GetClientArea();
  HWND view = flutter_controller_->view()->GetNativeWindow();
  RECT surface{};
  if (!GetClientRect(view, &surface) || !client.right || !client.bottom) return;
  // Notify Dart before expanding. The synchronous resize frame must not
  // reflow the contents to the larger temporary surface.
  viewport_active_ = true;
  auto size = flutter::EncodableList{Value(static_cast<int>(client.right)),
                                     Value(static_cast<int>(client.bottom))};
  viewport_channel_->InvokeMethod("size",
                                  std::make_unique<Value>(std::move(size)));

  if (client.right > surface.right || client.bottom > surface.bottom) {
    // Leave space for a typical drag at 125% DPI. Only reserve space in
    // growing dimensions and release it as soon as the drag finishes.
    constexpr LONG kExtraWidth = 448;
    constexpr LONG kExtraHeight = 240;
    const LONG w = client.right > surface.right ? client.right + kExtraWidth
                                                : surface.right;
    const LONG h = client.bottom > surface.bottom ? client.bottom + kExtraHeight
                                                  : surface.bottom;
    SetWindowPos(view, nullptr, 0, 0, w, h,
                 SWP_NOMOVE | SWP_NOACTIVATE | SWP_NOZORDER);
  }
}

void FlutterWindow::FinishResize() {
  if (!viewport_active_) return;
  viewport_active_ = false;
  const RECT client = GetClientArea();
  if (client.right && client.bottom) {
    SetWindowPos(flutter_controller_->view()->GetNativeWindow(), nullptr, 0, 0,
                 client.right, client.bottom,
                 SWP_NOMOVE | SWP_NOACTIVATE | SWP_NOZORDER);
  }
  viewport_channel_->InvokeMethod("size", nullptr);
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
    case WM_ENTERSIZEMOVE:
      sizing_ = true;
      break;
    case WM_EXITSIZEMOVE:
      sizing_ = false;
      FinishResize();
      break;
    case WM_SIZE:
      if (sizing_ && viewport_enabled_ && wparam == SIZE_RESTORED) {
        ResizeViewport();
        return 0;
      }
      FinishResize();
      if (wparam == SIZE_MINIMIZED) return 0;
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
