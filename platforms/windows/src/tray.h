// LicenseRef-Malsora-1.0. This hidden owner is independent of the transparent overlay.
#include <strsafe.h>
#include "text.h"

#ifndef MOCHIRA_SERVICE
static const wchar_t *langs[] = {L"English",L"简体中文",L"繁體中文",L"日本語",L"한국어"};
static const wchar_t *tags[] = {L"en",L"zh-CN",L"zh-TW",L"ja",L"ko"};
#endif
static const wchar_t settings[] = L"Software\\Mochira";
#ifndef MOCHIRA_SERVICE
static const wchar_t runKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
#endif
static int lang;
static DWORD choice;
static UINT taskbar;
static wchar_t exe[MAX_PATH], command[MAX_PATH+4];
static HWND overlay;
static BOOL inDialog;
#define T(k) text[lang][TXT_##k]

#ifdef MOCHIRA_SERVICE
#include "service.h"
static void openDesktop(HWND hwnd) {
    wchar_t path[MAX_PATH];
    StringCchCopyW(path, MAX_PATH, exe);
    wchar_t *end = wcsrchr(path, L'\\');
    if (!end) return;
    end[1] = 0;
    if (SUCCEEDED(StringCchCatW(path, MAX_PATH, L"Mochira.exe")))
        ShellExecuteW(hwnd, L"open", path, NULL, NULL, SW_SHOW);
}
#endif

// Zero follows the Windows UI language. Explicit choices are one-based
// in the registry so switching back to automatic needs no extra flag.
static void language(void) {
    DWORD bytes = sizeof(choice);
    if (RegGetValueW(HKEY_CURRENT_USER, settings, L"Language", RRF_RT_REG_DWORD,
                     NULL, &choice, &bytes) != ERROR_SUCCESS || choice > 5) choice = 0;
    if (choice) { lang = (int)choice-1; return; }
    LANGID id = GetUserDefaultUILanguage();
    switch (PRIMARYLANGID(id)) {
    case LANG_CHINESE:
        lang = SUBLANGID(id) == SUBLANG_CHINESE_SIMPLIFIED ||
               SUBLANGID(id) == SUBLANG_CHINESE_SINGAPORE ? 1 : 2;
        break;
    case LANG_JAPANESE: lang = 3; break;
    case LANG_KOREAN: lang = 4; break;
    default: lang = 0;
    }
}

#ifndef MOCHIRA_SERVICE
static BOOL starts(void) {
    wchar_t value[MAX_PATH+4];
    DWORD bytes = sizeof(value);
    return RegGetValueW(HKEY_CURRENT_USER, runKey, L"Mochira", RRF_RT_REG_SZ,
                        NULL, value, &bytes) == ERROR_SUCCESS && !lstrcmpiW(value, command);
}

static void fail(HWND hwnd) {
    MessageBoxW(hwnd,T(error),L"Mochira",MB_OK|MB_ICONWARNING);
}

static void openLocal(HWND hwnd, const wchar_t *relative) {
    wchar_t path[MAX_PATH];
    StringCchCopyW(path,MAX_PATH,exe);
    wchar_t *end = wcsrchr(path,L'\\');
    if (!end) return;
    end[1] = 0;
    wchar_t editor[MAX_PATH], arg[MAX_PATH+2];
    UINT n = GetSystemDirectoryW(editor, MAX_PATH);
    if (!n || n >= MAX_PATH ||
        FAILED(StringCchCatW(editor,MAX_PATH,L"\\notepad.exe")) ||
        FAILED(StringCchCatW(path,MAX_PATH,relative)) ||
        FAILED(StringCchPrintfW(arg,MAX_PATH+2,L"\"%ls\"",path)) ||
        (INT_PTR)ShellExecuteW(hwnd,L"open",editor,arg,NULL,SW_SHOW) <= 32)
        fail(hwnd);
}

static void about(HWND hwnd) {
    if (inDialog) return;
    inDialog = TRUE;
    wchar_t body[1400];
    StringCchPrintfW(body,1400,L"Mochira  %ls %ls\n© %ls\n%ls: OpenAI ChatGPT (Codex)\n\n"
                    L"Malsora License 1.0 · CC BY-NC-SA 4.0\nppy/osu-resources · CC BY-NC 4.0\n\n%ls",
                    T(version),VERSION,T(author),T(ai),T(notice));
    MSGBOXPARAMSW box = {.cbSize=sizeof(box),.hwndOwner=hwnd,.hInstance=GetModuleHandleW(NULL),
        .lpszText=body,.lpszCaption=T(about),.dwStyle=MB_OK|MB_USERICON,.lpszIcon=MAKEINTRESOURCEW(1)};
    MessageBoxIndirectW(&box);
    inDialog = FALSE;
}

static void menu(HWND hwnd) {
    enum { START=1, ABOUT, PROJECT, LICENSES, CREDITS, EXIT_APP, LANG_BASE=20 };
    HMENU popup = CreatePopupMenu(), sub = CreatePopupMenu();
    if (!popup || !sub) { if (popup) DestroyMenu(popup); if (sub) DestroyMenu(sub); return; }
    wchar_t title[100];
    StringCchPrintfW(title,100,L"%ls  %ls",T(version),VERSION);
    AppendMenuW(popup,MF_GRAYED,0,L"Mochira");
    AppendMenuW(popup,MF_GRAYED,0,title);
    AppendMenuW(popup,MF_SEPARATOR,0,NULL);
    AppendMenuW(popup,starts()?MF_CHECKED:0,START,T(start));
    for (int i=0;i<=5;i++) AppendMenuW(sub,MF_STRING,LANG_BASE+i,i?langs[i-1]:T(auto));
    CheckMenuRadioItem(sub,LANG_BASE,LANG_BASE+5,LANG_BASE+choice,MF_BYCOMMAND);
    AppendMenuW(popup,MF_POPUP,(UINT_PTR)sub,T(language));
    AppendMenuW(popup,MF_SEPARATOR,0,NULL);
    AppendMenuW(popup,MF_STRING,ABOUT,T(about));
    AppendMenuW(popup,MF_STRING,PROJECT,T(project));
    AppendMenuW(popup,MF_STRING,LICENSES,T(license));
    AppendMenuW(popup,MF_STRING,CREDITS,T(credits));
    AppendMenuW(popup,MF_SEPARATOR,0,NULL);
    AppendMenuW(popup,MF_STRING,EXIT_APP,T(quit));
    POINT pt;
    GetCursorPos(&pt);
    SetForegroundWindow(hwnd);
    int selected = TrackPopupMenu(popup,TPM_RIGHTBUTTON|TPM_RETURNCMD,pt.x,pt.y,0,hwnd,NULL);
    PostMessageW(hwnd,WM_NULL,0,0);
    DestroyMenu(popup);
    if (selected >= LANG_BASE) {
        DWORD value = selected-LANG_BASE;
        if (RegSetKeyValueW(HKEY_CURRENT_USER,settings,L"Language",REG_DWORD,
                            &value,sizeof(value)) != ERROR_SUCCESS) fail(hwnd);
        language();
    } else if (selected == START) {
        LSTATUS rc = starts() ? RegDeleteKeyValueW(HKEY_CURRENT_USER,runKey,L"Mochira") :
            RegSetKeyValueW(HKEY_CURRENT_USER,runKey,L"Mochira",REG_SZ,command,
                            (lstrlenW(command)+1)*sizeof(wchar_t));
        if (rc != ERROR_SUCCESS) fail(hwnd);
    } else if (selected == ABOUT) about(hwnd);
    else if (selected == PROJECT) {
        if ((INT_PTR)ShellExecuteW(hwnd,L"open",L"https://github.com/dm192/Osu-Outline-Complete",
                                  NULL,NULL,SW_SHOW) <= 32) fail(hwnd);
    } else if (selected == LICENSES) {
        wchar_t relative[100];
        StringCchPrintfW(relative,100,L"licenses\\Malsora-1.0\\%ls.md",tags[lang]);
        openLocal(hwnd,relative);
    } else if (selected == CREDITS) openLocal(hwnd,L"NOTICE");
    else if (selected == EXIT_APP) DestroyWindow(hwnd);
}

#else
static void menu(HWND hwnd) {
    HMENU popup = CreatePopupMenu();
    AppendMenuW(popup, MF_STRING, 1, T(settings));
    AppendMenuW(popup, feedbackEnabled ? MF_CHECKED : MF_STRING, 2, T(feedback));
    AppendMenuW(popup, MF_STRING, 3, T(quit));
    POINT pt;
    GetCursorPos(&pt);
    SetForegroundWindow(hwnd);
    int selected = TrackPopupMenu(popup, TPM_RIGHTBUTTON|TPM_RETURNCMD, pt.x, pt.y, 0, hwnd, NULL);
    DestroyMenu(popup);
    if (selected == 1) openDesktop(hwnd);
    if (selected == 2) enableFeedback(!feedbackEnabled);
    if (selected == 3) DestroyWindow(hwnd);
}
#define about openDesktop
#endif

static LRESULT CALLBACK owner(HWND hwnd, UINT msg, WPARAM w, LPARAM l) {
    // Explorer drops icons on restart. Its notification can arrive before
    // the tray accepts new icons, so retry on the owner window timer.
    if (taskbar && msg == taskbar) {
        if (!Shell_NotifyIconW(NIM_ADD,&tray)) SetTimer(hwnd,2,1000,NULL);
        return 0;
    }
    switch (msg) {
    case WM_TIMER:
        if (Shell_NotifyIconW(NIM_ADD,&tray)) KillTimer(hwnd,2);
        return 0;
    case WM_SETTINGCHANGE: language(); return 0;
    case TRAY:
        if (!inDialog && l == WM_RBUTTONUP) menu(hwnd);
        else if (l == WM_LBUTTONDBLCLK) about(hwnd);
        return 0;
    case WM_DESTROY:
        KillTimer(hwnd,2);
        Shell_NotifyIconW(NIM_DELETE,&tray);
        DestroyWindow(overlay);
        PostQuitMessage(0);
        return 0;
    }
    return DefWindowProcW(hwnd,msg,w,l);
}
