#ifndef RUNNER_DESKTOP_CONTROLS_H_
#define RUNNER_DESKTOP_CONTROLS_H_

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <optional>

// Owns only the application's own window and its transient notification icon.
class DesktopControls {
 public:
  DesktopControls(HWND window, flutter::BinaryMessenger* messenger);
  ~DesktopControls();

  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  enum class CloseAction { kExit, kTaskbar, kTray };

  void NotifyAccent();
  bool AddIcon();
  void RemoveIcon();
  void Restore();
  void ShowMenu(POINT point);
  void Quit();

  const HWND window_;
  const UINT taskbar_created_;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  CloseAction close_action_ = CloseAction::kExit;
  bool has_icon_ = false;
  bool quitting_ = false;
  int64_t accent_ = 0;
};

#endif  // RUNNER_DESKTOP_CONTROLS_H_
