#ifndef RUNNER_DESKTOP_CONTROLS_H_
#define RUNNER_DESKTOP_CONTROLS_H_

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>

#include <optional>

#include "window_caption.h"

// Tray presence follows the preference, independently of window visibility.
class DesktopControls {
 public:
  DesktopControls(HWND window, HWND view, flutter::BinaryMessenger* messenger);
  ~DesktopControls();

  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam,
                                       LPARAM lparam);

 private:
  void NotifyAccent();
  bool AddIcon();
  void RemoveIcon();
  void Restore();
  void ShowMenu(POINT point);
  void Quit();
  LRESULT Maintenance(WPARAM process, LPARAM request, bool removal);

  const HWND window_;
  const UINT taskbar_created_;
  const UINT maintenance_message_;
  const UINT removal_message_;
  int32_t maintenance_request_ = 0;
  flutter::MethodChannel<flutter::EncodableValue> channel_;
  WindowCaption caption_;
  const wchar_t* Title() const;
  bool english_ = false;
  bool keep_in_tray_ = false;
  bool has_icon_ = false;
  bool quitting_ = false;
  int64_t accent_ = 0;
};

#endif  // RUNNER_DESKTOP_CONTROLS_H_
