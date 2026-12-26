// A click-through visual only. No mouse hooks, cursor replacement or input injection.
#define UNICODE
#define _UNICODE
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <shellapi.h>
#include <math.h>
#include <stdint.h>

enum { SIDE = 192, TRAY = WM_APP + 1 };
static NOTIFYICONDATAW tray;
static HDC canvas;
static uint32_t *pixels;

static void paint(HWND hwnd, POINT pos, double scale, double light) {
    double radius = max(12, min(72, GetSystemMetrics(SM_CXCURSOR) * .54)) * scale;
    for (int y = 0; y < SIDE; y++) {
        for (int x = 0; x < SIDE; x++) {
            double d = hypot(x - SIDE/2, y - SIDE/2);
            double edge = fabs(d - radius);
            double alpha = (d < radius ? .38 : 0) + .42 * exp(-edge * edge / 24)
                           + .52 * max(0., 1. - edge / 2.);
            uint32_t a = (uint32_t)(255 * light * min(1., alpha));
            pixels[y * SIDE + x] = (a << 24) | (a << 16) |
                                    ((a * 90 / 255) << 8) | (a * 179 / 255);
        }
    }
    SIZE size = {SIDE, SIDE};
    POINT origin = {0, 0}, dst = {pos.x - SIDE/2, pos.y - SIDE/2};
    BLENDFUNCTION blend = {AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    UpdateLayeredWindow(hwnd, NULL, &dst, &size, canvas, &origin, 0, &blend, ULW_ALPHA);
    ShowWindow(hwnd, SW_SHOWNOACTIVATE);
}

static void tick(HWND hwnd) {
    static BOOL held, animating;
    static ULONGLONG start;
    static POINT last;
    BOOL down = ((GetAsyncKeyState(VK_LBUTTON) | GetAsyncKeyState(VK_RBUTTON)) & 0x8000) != 0;
    ULONGLONG now = GetTickCount64();
    if (down != held) {
        held = down;
        animating = TRUE;
        start = now;
    }
    if (!animating) return;
    double t = (now - start) / (down ? 800. : 500.);
    CURSORINFO info = {.cbSize = sizeof(info)};
    if (!down && t >= 1.) animating = FALSE;
    if (!animating || !GetCursorInfo(&info) || info.flags != CURSOR_SHOWING) {
        ShowWindow(hwnd, SW_HIDE);
        return;
    }
    if (down && t >= 1. && IsWindowVisible(hwnd) &&
        last.x == info.ptScreenPos.x && last.y == info.ptScreenPos.y) return;
    last = info.ptScreenPos;
    double fade = pow(1. - min(t, 1.), 5.);
    double scale = down ? .90 + .10 * fade : 1. - .10 * exp2(-10.*t) * cos(20.944*t);
    paint(hwnd, last, scale, down ? 1. - fade : fade);
}

static LRESULT CALLBACK handler(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    switch (msg) {
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_TIMER: tick(hwnd); return 0;
    case TRAY:
        if (l == WM_RBUTTONUP || l == WM_LBUTTONDBLCLK) DestroyWindow(hwnd);
        return 0;
    case WM_DESTROY:
        KillTimer(hwnd, 1);
        Shell_NotifyIconW(NIM_DELETE, &tray);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd, msg, w, l);
}

int WINAPI WinMain(HINSTANCE instance, HINSTANCE prev, LPSTR cmd, int show) {
    (void)prev; (void)cmd; (void)show;
    HANDLE mutex = CreateMutexW(NULL, FALSE, L"Local\\OsuOutlinePulse");
    if (!mutex || GetLastError() == ERROR_ALREADY_EXISTS) return 1;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSW cls = {.lpfnWndProc = handler, .hInstance = instance, .lpszClassName = L"OsuPulse"};
    if (!RegisterClassW(&cls)) return 1;
    HWND hwnd = CreateWindowExW(WS_EX_LAYERED | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT |
                                WS_EX_TOPMOST | WS_EX_TOOLWINDOW, cls.lpszClassName,
                                L"Osu Outline", WS_POPUP, 0, 0, SIDE, SIDE,
                                NULL, NULL, instance, NULL);
    BITMAPINFO bitmap = {.bmiHeader = {.biSize = sizeof(BITMAPINFOHEADER), .biWidth = SIDE,
        .biHeight = -SIDE, .biPlanes = 1, .biBitCount = 32, .biCompression = BI_RGB}};
    canvas = CreateCompatibleDC(NULL);
    HBITMAP dib = CreateDIBSection(canvas, &bitmap, DIB_RGB_COLORS, (void **)&pixels, NULL, 0);
    if (!hwnd || !canvas || !dib) return 1;
    HGDIOBJ old = SelectObject(canvas, dib);
    tray.cbSize = sizeof(tray);
    tray.hWnd = hwnd;
    tray.uID = 1;
    tray.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    tray.uCallbackMessage = TRAY;
    tray.hIcon = LoadIconW(NULL, IDI_APPLICATION);
    lstrcpyW(tray.szTip, L"Osu Outline - right-click to exit");
    if (!SetTimer(hwnd, 1, 10, NULL) || !Shell_NotifyIconW(NIM_ADD, &tray)) return 1;
    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) DispatchMessageW(&msg);
    SelectObject(canvas, old);
    DeleteObject(dib);
    DeleteDC(canvas);
    CloseHandle(mutex);
    return 0;
}
