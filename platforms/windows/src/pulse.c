// A click-through visual only. No mouse hooks, cursor replacement or input injection.
#define UNICODE
#define _UNICODE
#define _WIN32_WINNT 0x0A00
#include <windows.h>
#include <shellapi.h>
#include <math.h>
#include <stdint.h>

#include "feedback.h"

enum { TRAY = WM_APP + 1 };
static NOTIFYICONDATAW tray;
static HDC canvas;
static uint32_t *pixels;
#include "tray.h"

// GetIconInfo returns private GDI bitmaps, but the cursor handle stays borrowed.
static BOOL read_shape(HCURSOR cursor, Shape *s) {
    ICONINFO icon = {0};
    BITMAP bm;
    BOOL ok = FALSE;
    if (!GetIconInfo(cursor, &icon)) return FALSE;
    HBITMAP bitmap = icon.hbmColor ? icon.hbmColor : icon.hbmMask;
    if (!GetObjectW(bitmap, sizeof(bm), &bm)) goto done;
    int w = bm.bmWidth, h = icon.hbmColor ? bm.bmHeight : bm.bmHeight/2;
    if (w <= 0 || h <= 0 || w > MAX_CURSOR || h > MAX_CURSOR ||
        icon.xHotspot >= (DWORD)w || icon.yHotspot >= (DWORD)h) goto done;
    s->width = w;
    s->height = h;
    s->hot_x = icon.xHotspot;
    s->hot_y = icon.yHotspot;
    BITMAPINFO format = {.bmiHeader = {.biSize = sizeof(BITMAPINFOHEADER),
        .biWidth = w, .biHeight = -h, .biPlanes = 1, .biBitCount = 32,
        .biCompression = BI_RGB}};
    static uint32_t raw[2 * MAX_CURSOR * MAX_CURSOR];
    int any = 0;
    if (icon.hbmColor && bm.bmBitsPixel == 32 &&
        GetDIBits(canvas, icon.hbmColor, 0, h, raw, &format, DIB_RGB_COLORS) == h) {
        for (int i = 0; i < w*h; ++i) {
            s->alpha[i] = raw[i] >> 24;
            any |= s->alpha[i];
        }
    }
    if (!any) {
        // Legacy masks have AND on top and XOR below for monochrome cursors.
        int rows = icon.hbmColor ? h : 2*h;
        format.bmiHeader.biHeight = -rows;
        format.bmiHeader.biSizeImage = 0;
        if (!icon.hbmMask ||
            GetDIBits(canvas, icon.hbmMask, 0, rows, raw, &format, DIB_RGB_COLORS) != rows)
            goto done;
        for (int i = 0; i < w*h; ++i) {
            s->alpha[i] = !(raw[i] & 255) || (!icon.hbmColor && (raw[i+w*h] & 255)) ? 255 : 0;
            any |= s->alpha[i];
        }
    }
    if (any) {
        prepare(s);
        ok = TRUE;
    }
done:
    if (icon.hbmMask) DeleteObject(icon.hbmMask);
    if (icon.hbmColor) DeleteObject(icon.hbmColor);
    return ok;
}

static void tick(HWND hwnd) {
    static Pulse pulse;
    static Shape shape;
    static HCURSOR cached;
    static double refreshed;
    static BOOL settled;
#ifdef MOCHIRA_SERVICE
    if (!feedbackEnabled) {
        pulse = (Pulse){0};
        goto hide;
    }
#endif
    // Sample only the high bit for current button state. A short tap can
    // fall between ticks, so animation counts cannot measure delivered clicks.
    int buttons = (GetAsyncKeyState(VK_LBUTTON) & 0x8000 ? 1 : 0) |
                  (GetAsyncKeyState(VK_RBUTTON) & 0x8000 ? 2 : 0);
    LARGE_INTEGER ticks, frequency;
    QueryPerformanceCounter(&ticks);
    QueryPerformanceFrequency(&frequency);
    double now = ticks.QuadPart * 1000. / frequency.QuadPart;
    CURSORINFO info = {.cbSize = sizeof(info)};
    if (!GetCursorInfo(&info) ||
        !(info.flags & CURSOR_SHOWING) || (info.flags & CURSOR_SUPPRESSED) || !info.hCursor)
        goto hide;

#ifdef MOCHIRA_SERVICE
    static Motion script;
    static int custom;
    // Snapshot a validated profile for one gesture, including its release.
    if (buttons && !pulse.buttons) {
        WCHAR path[MAX_PATH];
        DWORD n = GetEnvironmentVariableW(L"APPDATA", path, MAX_PATH);
        custom = 0;
        if (n && n < MAX_PATH - 24) {
            wcscat(path, L"\\mochira\\profile.bin");
            FILE *file = _wfopen(path, L"rb");
            if (file) {
                unsigned char data[3953];
                custom = loadMotion(&script, data, fread(data, 1, sizeof(data), file));
                fclose(file);
            }
        }
    }
    if (custom) {
        settled = FALSE;
        if (!scripted(&script, &pulse, buttons, now, info.ptScreenPos.x, info.ptScreenPos.y))
            goto hide;
    } else
#endif
    if (!advance(&pulse, buttons, now)) goto hide;

    // Refresh even when stationary: a handle can be reused or change at a DPI boundary.
    BOOL changed = info.hCursor != cached || now - refreshed >= 200.;
    if (changed) {
        if (!read_shape(info.hCursor, &shape)) goto hide;
        cached = info.hCursor;
        refreshed = now;
    }
    POINT dst = {info.ptScreenPos.x - shape.hot_x - PAD,
                 info.ptScreenPos.y - shape.hot_y - PAD};
    // During a steady drag the bitmap is unchanged. Move it without
    // activating the window or uploading the same pixels again.
    if (settled && !changed && pulse.light == 1. && buttons) {
        SetWindowPos(hwnd, NULL, dst.x, dst.y, 0, 0, SWP_NOACTIVATE | SWP_NOSIZE | SWP_NOZORDER);
        return;
    }
    SIZE size = {shape.width + PAD*2, shape.height + PAD*2};
    POINT origin = {0, 0};
    BLENDFUNCTION blend = {AC_SRC_OVER, 0, 255, AC_SRC_ALPHA};
    render(&shape, &pulse, pixels);
#ifdef MOCHIRA_SERVICE
    if (custom) {
        for (int i = 0; i < SIDE * SIDE; ++i) {
            uint32_t a = pixels[i] >> 24;
            pixels[i] = (a << 24) | ((a * (script.rgb >> 16) / 255) << 16)
                | ((a * ((script.rgb >> 8) & 255) / 255) << 8) | (a * (script.rgb & 255) / 255);
        }
    }
#endif
    if (!UpdateLayeredWindow(hwnd, NULL, &dst, &size, canvas, &origin, 0, &blend, ULW_ALPHA))
        goto hide;
    if (!IsWindowVisible(hwnd)) ShowWindow(hwnd, SW_SHOWNOACTIVATE);
    settled = buttons && pulse.light == 1.;
    return;
hide:
    if (IsWindowVisible(hwnd)) ShowWindow(hwnd, SW_HIDE);
    cached = NULL;
    settled = FALSE;
}

static LRESULT CALLBACK handler(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    switch (msg) {
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_TIMER: tick(hwnd); return 0;
    case WM_DESTROY: KillTimer(hwnd, 1); return 0;
    }
    return DefWindowProcW(hwnd, msg, w, l);
}

int WINAPI WinMain(HINSTANCE instance, HINSTANCE prev, LPSTR cmd, int show) {
    (void)prev; (void)cmd; (void)show;
    HANDLE mutex = CreateMutexW(NULL, FALSE, L"Local\\OsuOutlinePulse");
    if (!mutex || GetLastError() == ERROR_ALREADY_EXISTS) return 1;
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    WNDCLASSW cls = {.lpfnWndProc = handler, .hInstance = instance, .lpszClassName = L"MochiraOverlay"};
    if (!RegisterClassW(&cls)) return 1;
    // The layered window paints only. Keep tray commands on a separate
    // owner so the pointer overlay never needs focus or mouse input.
    HWND hwnd = CreateWindowExW(WS_EX_LAYERED | WS_EX_NOACTIVATE | WS_EX_TRANSPARENT |
                                WS_EX_TOPMOST | WS_EX_TOOLWINDOW, cls.lpszClassName,
                                L"Mochira", WS_POPUP, 0, 0, SIDE, SIDE,
                                NULL, NULL, instance, NULL);
    BITMAPINFO bitmap = {.bmiHeader = {.biSize = sizeof(BITMAPINFOHEADER), .biWidth = SIDE,
        .biHeight = -SIDE, .biPlanes = 1, .biBitCount = 32, .biCompression = BI_RGB}};
    canvas = CreateCompatibleDC(NULL);
    HBITMAP dib = CreateDIBSection(canvas, &bitmap, DIB_RGB_COLORS, (void **)&pixels, NULL, 0);
    if (!hwnd || !canvas || !dib) return 1;
    HGDIOBJ old = SelectObject(canvas, dib);
    overlay = hwnd;
    cls.lpszClassName = L"MochiraTray";
    cls.lpfnWndProc = owner;
    cls.hIcon = LoadIconW(instance, MAKEINTRESOURCEW(1));
    if (!RegisterClassW(&cls)) return 1;
    HWND control = CreateWindowExW(WS_EX_TOOLWINDOW,cls.lpszClassName,L"Mochira",
                                    WS_POPUP,0,0,0,0,NULL,NULL,instance,NULL);
    DWORD length = GetModuleFileNameW(NULL,exe,MAX_PATH);
    if (!control || !length || length >= MAX_PATH) return 1;
    StringCchPrintfW(command,MAX_PATH+4,L"\"%ls\"",exe);
    taskbar = RegisterWindowMessageW(L"TaskbarCreated");
    language();
    tray.cbSize = sizeof(tray);
    tray.hWnd = control;
    tray.uID = 1;
    tray.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
    tray.uCallbackMessage = TRAY;
    tray.hIcon = LoadImageW(instance,MAKEINTRESOURCEW(2),IMAGE_ICON,GetSystemMetrics(SM_CXSMICON),GetSystemMetrics(SM_CYSMICON),LR_SHARED);
    lstrcpyW(tray.szTip, L"Mochira " VERSION);
    if (!SetTimer(hwnd, 1, 10, NULL) || !Shell_NotifyIconW(NIM_ADD, &tray)) return 1;
#ifdef MOCHIRA_SERVICE
    if (!createChannel()) return 1;
    HANDLE worker = CreateThread(NULL, 0, serve, control, 0, NULL);
    if (!worker) return 1;
    CloseHandle(worker);
#endif
    MSG msg;
    while (GetMessageW(&msg, NULL, 0, 0) > 0) DispatchMessageW(&msg);
    SelectObject(canvas, old);
    DeleteObject(dib);
    DeleteDC(canvas);
    CloseHandle(mutex);
    return 0;
}
