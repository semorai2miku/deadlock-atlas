#include "image_clipboard.h"

#include <algorithm>
#include <climits>

int main() {
  using image_clipboard::MakeBitmap;
  const std::vector<uint8_t> pixels = {
      255, 0, 0, 255,   0, 0, 255, 255,
      0, 255, 0, 255,   1, 2, 3, 255,
  };
  if (MakeBitmap(0, 0, {}) || MakeBitmap(-1, -1, pixels) ||
      MakeBitmap(INT_MAX, INT_MAX, pixels) || MakeBitmap(1, 2, pixels) ||
      MakeBitmap(2, 3, pixels) || image_clipboard::Copy(nullptr, 2, 2, pixels)) {
    return 1;
  }
  HGLOBAL bitmap = MakeBitmap(2, 2, pixels);
  if (!bitmap) return 2;
  const auto* header = static_cast<const BITMAPINFOHEADER*>(GlobalLock(bitmap));
  if (!header) {
    GlobalFree(bitmap);
    return 3;
  }
  const std::vector<uint8_t> dib = {
      0, 255, 0, 255,   3, 2, 1, 255,
      0, 0, 255, 255,   255, 0, 0, 255,
  };
  const bool valid = header->biWidth == 2 && header->biHeight == 2 &&
      header->biSize == sizeof(BITMAPINFOHEADER) && header->biPlanes == 1 &&
      header->biBitCount == 32 && header->biCompression == BI_RGB &&
      header->biSizeImage == dib.size() &&
      std::equal(dib.begin(), dib.end(),
                 reinterpret_cast<const uint8_t*>(header + 1));
  GlobalUnlock(bitmap);
  GlobalFree(bitmap);
  return valid ? 0 : 4;
}
