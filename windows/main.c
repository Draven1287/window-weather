#include <stdlib.h>
#include <wchar.h>
#define WIN32_LEAN_AND_MEAN
#include "../core/scene.h"
#include <windows.h>
#include <windowsx.h>

enum { PICK = 101, SHELTER, GENTLE, PAUSE, FOCUS, QUIT };
static int dpi = 96;
static HFONT interfaceFont;
static int px(int value) { return MulDiv(value, dpi, 96); }
static HWND panel, preview, picker, shelter, energy, pauseBtn, focusBtn;
static HWND *layers;
static size_t count;
static int mode, quiet, gentle, paused;
static ULONGLONG last, deadline;
static double elapsed;
static const COLORREF key = RGB(1, 0, 2);
static const wchar_t *labels[] = {L"Snowfall", L"Evening rain",
                                  L"Northern lights", L"Fairy lights",
                                  L"Follow daylight"};
static void stroke(void *ctx, double x, double y, double u, double v,
                   double width, uint32_t rgb) {
  HDC dc = (HDC)ctx;
  COLORREF c = RGB(rgb >> 16, (rgb >> 8) & 255, rgb & 255);
  HPEN pen = CreatePen(PS_SOLID, (int)ceil(width), c);
  HGDIOBJ old = SelectObject(dc, pen);
  if (fabs(x - u) + fabs(y - v) < 1) {
    HGDIOBJ brush = SelectObject(dc, GetStockObject(DC_BRUSH));
    SetDCBrushColor(dc, c);
    int r = (int)ceil(width / 2);
    Ellipse(dc, (int)x - r, (int)y - r, (int)x + r + 1, (int)y + r + 1);
    SelectObject(dc, brush);
  } else {
    MoveToEx(dc, (int)x, (int)y, NULL);
    LineTo(dc, (int)u, (int)v);
  }
  SelectObject(dc, old);
  DeleteObject(pen);
}
// Each overlay keeps one compatible bitmap until the window size changes.
typedef struct {
  HDC dc;
  HBITMAP bitmap;
  HGDIOBJ original;
  int width, height;
} Surface;

static void releaseSurface(Surface *surface) {
  if (!surface->dc)
    return;
  SelectObject(surface->dc, surface->original);
  DeleteObject(surface->bitmap);
  DeleteDC(surface->dc);
  *surface = (Surface){0};
}

static HDC bufferFor(Surface *surface, HDC dest, int width, int height) {
  if (surface->dc && surface->width == width && surface->height == height)
    return surface->dc;
  releaseSurface(surface);
  if (width <= 0 || height <= 0)
    return NULL;
  HDC dc = CreateCompatibleDC(dest);
  if (!dc)
    return NULL;
  HBITMAP bitmap = CreateCompatibleBitmap(dest, width, height);
  HGDIOBJ original = bitmap ? SelectObject(dc, bitmap) : NULL;
  if (!original || original == HGDI_ERROR) {
    if (bitmap)
      DeleteObject(bitmap);
    DeleteDC(dc);
    return NULL;
  }
  *surface = (Surface){dc, bitmap, original, width, height};
  return dc;
}

static LRESULT CALLBACK skyProc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
  Surface *surface = (Surface *)GetWindowLongPtr(w, GWLP_USERDATA);
  if (m == WM_NCCREATE) {
    surface = calloc(1, sizeof *surface);
    if (!surface)
      return FALSE;
    SetWindowLongPtr(w, GWLP_USERDATA, (LONG_PTR)surface);
  }
  if (m == WM_NCDESTROY && surface) {
    releaseSurface(surface);
    free(surface);
    SetWindowLongPtr(w, GWLP_USERDATA, 0);
  }
  if (m == WM_NCHITTEST && w != preview)
    return HTTRANSPARENT;
  if (m == WM_ERASEBKGND)
    return 1;
  if (m == WM_PAINT) {
    PAINTSTRUCT ps;
    HDC dest = BeginPaint(w, &ps);
    RECT r;
    GetClientRect(w, &r);
    HDC mem = surface ? bufferFor(surface, dest, r.right, r.bottom) : NULL;
    COLORREF background = w == preview ? RGB(22, 43, 55) : key;
    if (!mem) {
      SetDCBrushColor(dest, background);
      FillRect(dest, &ps.rcPaint, GetStockObject(DC_BRUSH));
      EndPaint(w, &ps);
      return 0;
    }
    SetDCBrushColor(mem, background);
    FillRect(mem, &r, GetStockObject(DC_BRUSH));
    if (w != preview && GetForegroundWindow() == panel) {
      RECT controls;
      GetWindowRect(panel, &controls);
      MapWindowPoints(NULL, w, (POINT *)&controls, 2);
      ExcludeClipRect(mem, controls.left, controls.top, controls.right,
                      controls.bottom);
    }
    if (!paused) {
      SYSTEMTIME st;
      GetLocalTime(&st);
      Frame f = {mode,     quiet,    gentle, elapsed, r.right,
                 r.bottom, st.wHour, stroke, mem};
      drawScene(f);
    }
    SelectClipRgn(mem, NULL);
    BitBlt(dest, ps.rcPaint.left, ps.rcPaint.top,
           ps.rcPaint.right - ps.rcPaint.left,
           ps.rcPaint.bottom - ps.rcPaint.top, mem, ps.rcPaint.left,
           ps.rcPaint.top, SRCCOPY);
    EndPaint(w, &ps);
    return 0;
  }
  return DefWindowProc(w, m, wp, lp);
}
static BOOL CALLBACK monitor(HMONITOR mon, HDC dc, LPRECT r, LPARAM data) {
  (void)mon;
  (void)dc;
  (void)data;
  HWND w = CreateWindowEx(WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW |
                              WS_EX_NOACTIVATE | WS_EX_TOPMOST,
                          L"WindowWeatherSky", L"", WS_POPUP, r->left, r->top,
                          r->right - r->left, r->bottom - r->top, NULL, NULL,
                          GetModuleHandle(NULL), NULL);
  if (w) {
    if (!SetLayeredWindowAttributes(w, key, 205, LWA_COLORKEY | LWA_ALPHA)) {
      DestroyWindow(w);
      return TRUE;
    }
    HWND *p = realloc(layers, (count + 1) * sizeof *layers);
    if (!p) {
      DestroyWindow(w);
      return FALSE;
    }
    layers = p;
    layers[count++] = w;
    if (!paused)
      ShowWindow(w, SW_SHOWNOACTIVATE);
  }
  return TRUE;
}
static void screens(void) {
  for (size_t i = 0; i < count; i++)
    DestroyWindow(layers[i]);
  free(layers);
  layers = NULL;
  count = 0;
  EnumDisplayMonitors(NULL, NULL, monitor, 0);
}
static HWND control(const wchar_t *cls, const wchar_t *title, DWORD style,
                    int id, int x, int y, int w, int h) {
  HWND c = CreateWindow(cls, title, WS_VISIBLE | WS_CHILD | style, px(x), px(y),
                        px(w), px(h), panel, (HMENU)(INT_PTR)id,
                        GetModuleHandle(NULL), NULL);
  SendMessage(c, WM_SETFONT, (WPARAM)interfaceFont, TRUE);
  return c;
}
static const wchar_t *pref = L"Software\\WindowWeather";
static DWORD readPref(const wchar_t *name) {
  DWORD n = 0, size = sizeof n;
  RegGetValue(HKEY_CURRENT_USER, pref, name, RRF_RT_REG_DWORD, NULL, &n, &size);
  return n;
}
static void writePref(const wchar_t *name, DWORD n) {
  HKEY k;
  if (RegCreateKeyEx(HKEY_CURRENT_USER, pref, 0, NULL, 0, KEY_SET_VALUE, NULL,
                     &k, NULL) == ERROR_SUCCESS) {
    RegSetValueEx(k, name, 0, REG_DWORD, (BYTE *)&n, sizeof n);
    RegCloseKey(k);
  }
}
static void schedule(void) {
  KillTimer(panel, 1);
  last = GetTickCount64();
  if (!paused)
    SetTimer(panel, 1, gentle ? 84 : 40, NULL);
}
static void toggle(void) {
  paused = !paused;
  deadline = 0;
  SetWindowText(pauseBtn, paused ? L"Resume effects" : L"Pause effects");
  SetWindowText(focusBtn, L"Set 25-minute timer");
  for (size_t i = 0; i < count; i++)
    ShowWindow(layers[i], paused ? SW_HIDE : SW_SHOWNOACTIVATE);
  InvalidateRect(preview, NULL, FALSE);
  schedule();
}
static LRESULT CALLBACK panelProc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
  switch (m) {
  case WM_DISPLAYCHANGE:
    screens();
    return 0;
  case WM_COMMAND:
    switch (LOWORD(wp)) {
    case PICK:
      if (HIWORD(wp) == CBN_SELCHANGE) {
        mode = (int)SendMessage(picker, CB_GETCURSEL, 0, 0);
        writePref(L"Scene", mode);
      }
      break;
    case SHELTER:
      quiet = Button_GetCheck(shelter) == BST_CHECKED;
      writePref(L"Quiet", quiet);
      break;
    case GENTLE:
      gentle = Button_GetCheck(energy) == BST_CHECKED;
      writePref(L"Gentle", gentle);
      schedule();
      break;
    case PAUSE:
      toggle();
      break;
    case FOCUS:
      if (paused)
        toggle();
      deadline = deadline ? 0 : GetTickCount64() + 1500000;
      SetWindowText(focusBtn, deadline ? L"Cancel timer (25 min)"
                                       : L"Set 25-minute timer");
      break;
    }
    InvalidateRect(preview, NULL, FALSE);
    return 0;
  case WM_TIMER: {
    ULONGLONG t = GetTickCount64();
    elapsed += fmin(.2, (t - last) / 1000.);
    last = t;
    if (deadline && t >= deadline) {
      toggle();
      return 0;
    }
    if (deadline) {
      wchar_t title[48];
      swprintf(title, 48, L"Cancel timer (%u min)",
               (unsigned)((deadline - t + 59999) / 60000));
      SetWindowText(focusBtn, title);
    }
    if (!IsIconic(w))
      InvalidateRect(preview, NULL, FALSE);
    for (size_t i = 0; i < count; i++)
      InvalidateRect(layers[i], NULL, FALSE);
    return 0;
  }
  case WM_DESTROY:
    PostQuitMessage(0);
    return 0;
  }
  return DefWindowProc(w, m, wp, lp);
}
int WINAPI wWinMain(HINSTANCE h, HINSTANCE prev, PWSTR args, int show) {
  (void)prev;
  (void)args;
  HANDLE singleInstance =
      CreateMutex(NULL, FALSE, L"Local\\io.github.draven1287.WindowWeather");
  if (!singleInstance)
    return 1;
  if (GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND other = FindWindow(L"WindowWeatherControls", L"Window Weather");
    if (other) {
      ShowWindow(other, SW_RESTORE);
      SetForegroundWindow(other);
    }
    CloseHandle(singleInstance);
    return 0;
  }
  SetProcessDPIAware();
  HDC desktop = GetDC(NULL);
  dpi = GetDeviceCaps(desktop, LOGPIXELSX);
  ReleaseDC(NULL, desktop);
  NONCLIENTMETRICS metrics = {0};
  metrics.cbSize = sizeof(metrics);
  SystemParametersInfo(SPI_GETNONCLIENTMETRICS, sizeof(metrics), &metrics, 0);
  interfaceFont = CreateFontIndirect(&metrics.lfMessageFont);
  WNDCLASS wc = {0};
  wc.hInstance = h;
  wc.lpszClassName = L"WindowWeatherSky";
  wc.lpfnWndProc = skyProc;
  if (!RegisterClass(&wc))
    return 1;
  wc.lpszClassName = L"WindowWeatherControls";
  wc.lpfnWndProc = panelProc;
  wc.hCursor = LoadCursor(NULL, IDC_ARROW);
  wc.hIcon = LoadIcon(h, MAKEINTRESOURCE(1));
  wc.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
  if (!RegisterClass(&wc))
    return 1;
  DWORD style = WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX;
  RECT r = {0, 0, px(430), px(355)};
  AdjustWindowRect(&r, style, FALSE);
  panel = CreateWindow(wc.lpszClassName, L"Window Weather", style,
                       CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left,
                       r.bottom - r.top, NULL, NULL, h, NULL);
  if (!panel)
    return 1;
  mode = (int)readPref(L"Scene");
  if (mode < 0 || mode > 4)
    mode = 0;
  quiet = !!readPref(L"Quiet");
  gentle = !!readPref(L"Gentle");
  preview = control(L"WindowWeatherSky", L"", 0, 0, 0, 0, 430, 130);
  control(L"STATIC", L"Choose your atmosphere", 0, 0, 20, 148, 390, 22);
  picker = control(L"COMBOBOX", L"", CBS_DROPDOWNLIST | WS_TABSTOP, PICK, 20,
                   174, 390, 155);
  for (int i = 0; i < 5; i++)
    SendMessage(picker, CB_ADDSTRING, 0, (LPARAM)labels[i]);
  SendMessage(picker, CB_SETCURSEL, mode, 0);
  shelter = control(L"BUTTON", L"Keep the center clear for reading",
                    BS_AUTOCHECKBOX | WS_TABSTOP, SHELTER, 20, 215, 390, 24);
  Button_SetCheck(shelter, quiet);
  energy = control(L"BUTTON", L"Gentle motion", BS_AUTOCHECKBOX | WS_TABSTOP,
                   GENTLE, 20, 246, 390, 24);
  Button_SetCheck(energy, gentle);
  pauseBtn =
      control(L"BUTTON", L"Pause effects", WS_TABSTOP, PAUSE, 20, 298, 165, 32);
  focusBtn = control(L"BUTTON", L"Set 25-minute timer", WS_TABSTOP, FOCUS, 196,
                     298, 214, 32);
  screens();
  ShowWindow(panel, show);
  schedule();
  MSG msg;
  int result;
  while ((result = GetMessage(&msg, NULL, 0, 0)) > 0) {
    if (!IsDialogMessage(panel, &msg)) {
      TranslateMessage(&msg);
      DispatchMessage(&msg);
    }
  }
  DeleteObject(interfaceFont);
  CloseHandle(singleInstance);
  return result < 0 ? 1 : 0;
}
