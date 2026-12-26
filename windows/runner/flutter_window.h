#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <memory>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

  // Only messages already dispatched to this application's message loop.
  void NoteInput(const MSG& message);

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The parent clips the Flutter view to the visible client rectangle.
  enum class Surface { kKeep, kRest, kDrag, kPrime };
  void SyncViewport(Surface plan = Surface::kKeep);
  void PrepareResize(Surface plan);
  void SettleLater();

  bool viewport_enabled_ = false;
  SIZE last_client_{};
  Surface preparing_ = Surface::kKeep;
  bool sizing_ = false;
  ULONGLONG last_input_ = 0;
  unsigned int settle_deferrals_ = 0;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> viewport_channel_;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> steam_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
