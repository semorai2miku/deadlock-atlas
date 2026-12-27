#include "window_caption.h"

#include <commctrl.h>
#include <windowsx.h>

#include <utility>

namespace {
constexpr UINT kApplyFrame = WM_APP + 41;
constexpr UINT_PTR kCaptionSubclass = 1;
// Logical pixels. Keep in sync with lib/src/app/window_caption.dart.
constexpr int kHeight = 34;
constexpr int kButton = 46;

POINT ScreenPoint(LPARAM lparam) {
  return {GET_X_LPARAM(lparam), GET_Y_LPARAM(lparam)};
}
}  // namespace

WindowCaption::WindowCaption(HWND window, HWND view, OnChange on_change)
    : window_(window), view_(view), on_change_(std::move(on_change)) {}

WindowCaption::~WindowCaption() {
  if (enabled_ && IsWindow(view_)) {
    RemoveWindowSubclass(view_, ViewProc, kCaptionSubclass);
  }
}

void WindowCaption::Enable() {
  if (!enabled_) {
    enabled_ = SetWindowSubclass(view_, ViewProc, kCaptionSubclass,
                                 reinterpret_cast<DWORD_PTR>(this)) != FALSE;
    // Recalculating the client can trigger a synchronous Flutter resize.
    if (enabled_) PostMessageW(window_, kApplyFrame, 0, 0);
  }
  Notify(true);
}

bool WindowCaption::IsPinned() const {
  return (GetWindowLongPtrW(window_, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
}

void WindowCaption::TogglePin() {
  SetWindowPos(window_, IsPinned() ? HWND_NOTOPMOST : HWND_TOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  Notify();
}

void WindowCaption::ToggleMaximize() {
  PostMessageW(window_, WM_SYSCOMMAND,
               IsZoomed(window_) ? SC_RESTORE : SC_MAXIMIZE, 0);
}

void WindowCaption::Notify(bool force) {
  const bool zoomed = IsZoomed(window_) != FALSE;
  const bool pinned = IsPinned();
  if (!force && pinned_ == pinned && maximized_ == zoomed) return;
  pinned_ = pinned;
  maximized_ = zoomed;
  on_change_(pinned_, maximized_, hover_max_);
}

int WindowCaption::HitTest(POINT point) const {
  RECT bounds{};
  if (!ScreenToClient(window_, &point) || !GetClientRect(window_, &bounds) ||
      !PtInRect(&bounds, point)) return HTNOWHERE;
  const auto dpi = static_cast<int>(GetDpiForWindow(window_));
  const auto px = [dpi](int value) { return MulDiv(value, dpi, 96); };
  if (point.y >= px(kHeight)) return HTCLIENT;
  if (!IsZoomed(window_) && point.y < px(5)) {
    if (point.x < px(6)) return HTTOPLEFT;
    if (point.x >= bounds.right - px(6)) return HTTOPRIGHT;
    return HTTOP;
  }
  const LONG right = bounds.right - point.x;
  if (right > px(kButton * 4)) return HTCAPTION;
  // Windows 11 uses HTMAXBUTTON to display the Snap Layouts flyout.
  if (right > px(kButton) && right <= px(kButton * 2)) return HTMAXBUTTON;
  return HTCLIENT;
}

LRESULT CALLBACK WindowCaption::ViewProc(HWND view, UINT message, WPARAM wparam,
                                         LPARAM lparam, UINT_PTR id,
                                         DWORD_PTR data) {
  if (message == WM_NCHITTEST) {
    const auto bar = reinterpret_cast<WindowCaption*>(data);
    const auto hit = bar->HitTest(ScreenPoint(lparam));
    if (hit != HTCLIENT && hit != HTNOWHERE) return HTTRANSPARENT;
  } else if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(view, ViewProc, id);
  }
  return DefSubclassProc(view, message, wparam, lparam);
}

std::optional<LRESULT> WindowCaption::HandleMessage(UINT message, WPARAM wparam,
                                                    LPARAM lparam) {
  if (!enabled_) return std::nullopt;
  switch (message) {
    case kApplyFrame:
      SetWindowPos(window_, nullptr, 0, 0, 0, 0,
                   SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                       SWP_NOZORDER | SWP_NOACTIVATE);
      return 0;
    case WM_NCCALCSIZE: {
      if (!wparam || IsIconic(window_)) break;
      auto& client = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam)->rgrc[0];
      const LONG top = client.top;
      // Preserve system side/bottom borders and the maximized work area.
      DefWindowProcW(window_, message, wparam, lparam);
      const auto dpi = GetDpiForWindow(window_);
      const int inset = GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
                        GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
      client.top = top + (IsZoomed(window_) ? inset : 0);
      return 0;
    }
    case WM_NCHITTEST: {
      const int result = HitTest(ScreenPoint(lparam));
      if (result != HTNOWHERE) return result;
      break;
    }
    case WM_NCMOUSEMOVE:
    case WM_NCMOUSELEAVE: {
      const bool hover = message == WM_NCMOUSEMOVE && wparam == HTMAXBUTTON;
      if (hover != hover_max_) {
        hover_max_ = hover;
        if (hover) {
          TRACKMOUSEEVENT track = {sizeof(track), TME_NONCLIENT | TME_LEAVE,
                                   window_, 0};
          TrackMouseEvent(&track);
        }
        Notify(true);
      }
      break;
    }
    case WM_NCLBUTTONDOWN:
    case WM_NCLBUTTONDBLCLK:
      if (wparam == HTMAXBUTTON) {
        pressing_max_ = true;
        SetCapture(window_);
        return 0;
      }
      break;
    case WM_LBUTTONUP:
      if (pressing_max_) {
        POINT pt = ScreenPoint(lparam);
        ClientToScreen(window_, &pt);
        ReleaseCapture();
        if (HitTest(pt) == HTMAXBUTTON) ToggleMaximize();
        return 0;
      }
      break;
    case WM_CAPTURECHANGED:
      pressing_max_ = false;
      break;
    case WM_SIZE:
      if (wparam != SIZE_MINIMIZED) Notify();
      break;
    case WM_WINDOWPOSCHANGED:
      if (pinned_ != IsPinned()) Notify();
      break;
  }
  return std::nullopt;
}
