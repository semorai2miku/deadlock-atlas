#ifndef RUNNER_IMAGE_CLIPBOARD_H_
#define RUNNER_IMAGE_CLIPBOARD_H_

#include <windows.h>

#include <cstdint>
#include <vector>

namespace image_clipboard {
// Returns a movable CF_DIB block. The caller owns the block until published.
HGLOBAL MakeBitmap(int width, int height, const std::vector<uint8_t>& rgba);
bool Copy(HWND owner, int width, int height, const std::vector<uint8_t>& rgba);
}  // namespace image_clipboard

#endif  // RUNNER_IMAGE_CLIPBOARD_H_
