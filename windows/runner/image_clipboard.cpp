#include "image_clipboard.h"

namespace image_clipboard {
HGLOBAL MakeBitmap(int width, int height, const std::vector<uint8_t>& rgba) {
  if (width <= 0 || height <= 0 || width > 4096 || height > 4096) {
    return nullptr;
  }
  const size_t stride = static_cast<size_t>(width) * 4;
  const size_t bytes = stride * height;
  if (bytes != rgba.size() || bytes > 36u * 1024 * 1024) return nullptr;

  HGLOBAL bitmap = GlobalAlloc(GMEM_MOVEABLE, sizeof(BITMAPINFOHEADER) + bytes);
  if (!bitmap) return nullptr;
  auto* header = static_cast<BITMAPINFOHEADER*>(GlobalLock(bitmap));
  if (!header) {
    GlobalFree(bitmap);
    return nullptr;
  }
  *header = {};
  header->biSize = sizeof(BITMAPINFOHEADER);
  header->biWidth = width;
  header->biHeight = height;
  header->biPlanes = 1;
  header->biBitCount = 32;
  header->biCompression = BI_RGB;
  header->biSizeImage = static_cast<DWORD>(bytes);

  // The map fills its opaque canvas. CF_DIB expects bottom-up BGRX rows.
  auto* dest = reinterpret_cast<uint8_t*>(header + 1);
  for (int y = height - 1; y >= 0; --y) {
    const auto* src = rgba.data() + y * stride;
    for (int x = 0; x < width; ++x, src += 4, dest += 4) {
      dest[0] = src[2];
      dest[1] = src[1];
      dest[2] = src[0];
      dest[3] = 255;
    }
  }
  GlobalUnlock(bitmap);
  return bitmap;
}

bool Copy(HWND owner, int width, int height, const std::vector<uint8_t>& rgba) {
  if (!owner) return false;
  HGLOBAL bitmap = MakeBitmap(width, height, rgba);
  if (!bitmap) return false;
  bool copied = false;
  if (OpenClipboard(owner)) {
    copied = EmptyClipboard() && SetClipboardData(CF_DIB, bitmap) != nullptr;
    CloseClipboard();
  }
  if (!copied) GlobalFree(bitmap);
  return copied;
}
}  // namespace image_clipboard
