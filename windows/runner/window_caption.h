#ifndef RUNNER_WINDOW_CAPTION_H_
#define RUNNER_WINDOW_CAPTION_H_

#include <windows.h>

#include <functional>
#include <optional>

// Only the Atlas desktop shell opts in. Other Flutter entrypoints keep their
// normal system frame. The Flutter child and top-level HWND share a UI thread.
class WindowCaption {
 public:
  using OnChange = std::function<void(bool, bool, bool)>;
  WindowCaption(HWND window, HWND view, OnChange on_change);
  ~WindowCaption();

  void Enable();
  void TogglePin();
  void ToggleMaximize();
  std::optional<LRESULT> HandleMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  static LRESULT CALLBACK ViewProc(HWND, UINT, WPARAM, LPARAM, UINT_PTR,
                                   DWORD_PTR);
  int HitTest(POINT point) const;
  void Notify(bool force = false);
  bool IsPinned() const;

  const HWND window_;
  const HWND view_;
  OnChange on_change_;
  bool enabled_ = false;
  bool pinned_ = false;
  bool maximized_ = false;
  bool hover_max_ = false;
  bool pressing_max_ = false;
};

#endif  // RUNNER_WINDOW_CAPTION_H_
