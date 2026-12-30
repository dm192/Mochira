// One short-lived controller per Flutter operation. Theme changes and login
// settings are independent of the visual service and never require elevation.
#define UNICODE
#define _UNICODE
#include <windows.h>
#include <stdio.h>
#include <strsafe.h>
#include "channel.h"
#include "roles.h"

static const wchar_t *roles[] = {
    L"Arrow", L"Help", L"AppStarting", L"Wait", L"Crosshair", L"IBeam", L"NWPen",
    L"No", L"SizeNS", L"SizeWE", L"SizeNWSE", L"SizeNESW", L"SizeAll", L"UpArrow",
    L"Hand", L"Pin", L"Person"
};
#define COUNT ARRAYSIZE(roles)
_Static_assert(COUNT == ARRAYSIZE(files), "Mismatched cursor catalog");
static const wchar_t cursors[] = L"Control Panel\\Cursors";
static const wchar_t schemes[] = L"Control Panel\\Cursors\\Schemes";
static const wchar_t backup[] = L"Software\\Mochira\\DesktopOriginal";
static const wchar_t startup[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
static wchar_t paths[COUNT][MAX_PATH], scheme[8192], login[MAX_PATH+4], folder[MAX_PATH];

static BOOL catalog(void) {
    DWORD length = GetModuleFileNameW(NULL, folder, MAX_PATH);
    if (!length || length >= MAX_PATH || wcschr(folder, L',')) return FALSE;
    wchar_t *last = wcsrchr(folder, L'\\');
    if (!last) return FALSE;
    last[1] = 0;
    for (size_t i = 0; i < COUNT; ++i) {
        if (FAILED(StringCchPrintfW(paths[i], MAX_PATH, L"%ls%ls", folder, files[i]))) return FALSE;
        if (i) StringCchCatW(scheme, ARRAYSIZE(scheme), L",");
        StringCchCatW(scheme, ARRAYSIZE(scheme), paths[i]);
    }
    return SUCCEEDED(StringCchPrintfW(login, ARRAYSIZE(login), L"\"%lsMochiraService.exe\"", folder));
}

static BOOL matches(const wchar_t *key, const wchar_t *name, const wchar_t *value) {
    wchar_t data[8192];
    DWORD bytes = sizeof(data);
    return RegGetValueW(HKEY_CURRENT_USER, key, name, RRF_RT_REG_SZ|RRF_RT_REG_EXPAND_SZ,
                        NULL, data, &bytes) == ERROR_SUCCESS && !lstrcmpiW(data, value);
}

static BOOL put(const wchar_t *key, const wchar_t *name, const wchar_t *value, DWORD type) {
    return RegSetKeyValueW(HKEY_CURRENT_USER, key, name, type, value,
                           (lstrlenW(value)+1)*sizeof(wchar_t)) == ERROR_SUCCESS;
}

// Preserve raw %SystemRoot% paths, registry types and absent roles. The
// complete flag is written last, before the first global scheme change.
static BOOL copyRoles(const wchar_t *from, const wchar_t *to) {
    for (size_t i = 0; i <= COUNT; ++i) {
        const wchar_t *name = i == COUNT ? L"" : roles[i];
        wchar_t data[8192];
        DWORD bytes = sizeof(data), type;
        LSTATUS rc = RegGetValueW(HKEY_CURRENT_USER, from, name,
                                  RRF_RT_REG_SZ|RRF_RT_REG_EXPAND_SZ|RRF_NOEXPAND,
                                  &type, data, &bytes);
        if (rc == ERROR_FILE_NOT_FOUND) {
            rc = RegDeleteKeyValueW(HKEY_CURRENT_USER, to, name);
            if (rc == ERROR_FILE_NOT_FOUND) continue;
        } else if (rc == ERROR_SUCCESS) {
            rc = RegSetKeyValueW(HKEY_CURRENT_USER, to, name, type, data, bytes);
        }
        if (rc != ERROR_SUCCESS) return FALSE;
    }
    return TRUE;
}

static BOOL refresh(void) {
    return SystemParametersInfoW(SPI_SETCURSORS, 0, NULL, SPIF_SENDCHANGE);
}

static BOOL restore(void) {
    if (!matches(backup, L"Complete", folder) || !copyRoles(backup, cursors) || !refresh()) return FALSE;
    return RegDeleteTreeW(HKEY_CURRENT_USER, backup) == ERROR_SUCCESS;
}

static BOOL apply(void) {
    if (!copyRoles(cursors, backup) || !put(backup, L"Complete", folder, REG_SZ)) return FALSE;
    for (size_t i = 0; i < COUNT; ++i)
        if (!put(cursors, roles[i], paths[i], REG_EXPAND_SZ)) goto rollback;
    if (put(cursors, L"", L"Mochira", REG_SZ) && refresh()) return TRUE;
rollback:
    restore();
    return FALSE;
}

static BOOL request(const char *op, BOOL *running, BOOL *enabled) {
    wchar_t name[256], acl[256];
    if (!channelIdentity(name, acl)) return FALSE;
    HANDLE pipe = CreateFileW(name, GENERIC_READ|GENERIC_WRITE, 0, NULL, OPEN_EXISTING,
                              SECURITY_SQOS_PRESENT|SECURITY_IDENTIFICATION, NULL);
    if (pipe == INVALID_HANDLE_VALUE)
        return GetLastError() == ERROR_FILE_NOT_FOUND && !strcmp(op,"status");
    DWORD count = 0, id = GetCurrentProcessId();
    char msg[128], reply[256] = {0}, expected[256];
    StringCchPrintfA(msg, sizeof(msg), "{\"v\":2,\"id\":%lu,\"op\":\"%s\"}", id, op);
    BOOL sent = WriteFile(pipe, msg, (DWORD)strlen(msg), &count, NULL);
    count = 0;
    for (int i = 0; sent && i < 200 && PeekNamedPipe(pipe,NULL,0,NULL,&count,NULL) && !count; ++i)
        Sleep(10);
    BOOL received = count && ReadFile(pipe, reply, sizeof(reply)-1, &count, NULL);
    CloseHandle(pipe);
    if (!received) return FALSE;
    *enabled = strstr(reply, "\"enabled\":true") != NULL;
    StringCchPrintfA(expected, sizeof(expected),
                     "{\"v\":2,\"id\":%lu,\"enabled\":%s,\"error\":null}\n",
                     id, *enabled ? "true" : "false");
    *running = !strcmp(expected,reply);
    return *running;
}

#define JSON(flag) ((flag) ? "true" : "false")
static BOOL execute(const char *op) {
    BOOL registered = matches(schemes, L"Mochira", scheme);
    BOOL active = matches(cursors, L"", L"Mochira"), inUse = FALSE;
    BOOL autostart = matches(startup, L"Mochira", login);
    BOOL saved = matches(backup, L"Complete", folder);
    BOOL running = FALSE, enabled = FALSE;
    for (size_t i=0; i<COUNT; ++i) {
        if (!matches(cursors, roles[i], paths[i])) active = FALSE;
        for (size_t j=0; j<COUNT && !inUse; ++j)
            inUse = matches(cursors, roles[i], paths[j]);
    }
    if (!strcmp(op, "status")) {
        if (!request(op, &running, &enabled)) return FALSE;
        printf("{\"protocol\":1,\"serviceVersion\":2,\"backend\":\"windows\",\"effective\":%s,\"running\":%s,\"enabled\":%s,\"installed\":%s,"
               "\"managed\":%s,\"active\":%s,\"auto\":%s,\"canRestore\":%s,\"canApply\":true}\n",
               JSON(running && enabled), JSON(running), JSON(enabled), JSON(registered), JSON(registered),
               JSON(active), JSON(autostart), JSON(active && saved));
        return TRUE;
    }
    if (!strcmp(op, "enable") || !strcmp(op,"disable") || !strcmp(op,"stop") || !strcmp(op,"reload"))
        return request(op, &running, &enabled);
    DWORD size = 0;
    if (!strcmp(op, "autoOn")) {
        if (!autostart && RegGetValueW(HKEY_CURRENT_USER,startup,L"Mochira",RRF_RT_ANY,
                                       NULL,NULL,&size) != ERROR_FILE_NOT_FOUND) return FALSE;
        return put(startup, L"Mochira", login, REG_SZ);
    }
    if (!strcmp(op, "autoOff"))
        return !autostart || !RegDeleteKeyValueW(HKEY_CURRENT_USER,startup,L"Mochira");
    if (!strcmp(op,"install")) {
        if (registered) return TRUE;
        if (RegGetValueW(HKEY_CURRENT_USER,schemes,L"Mochira",RRF_RT_ANY,
                         NULL,NULL,&size) != ERROR_FILE_NOT_FOUND) return FALSE;
        for (size_t i = 0; i < COUNT; ++i)
            if (GetFileAttributesW(paths[i]) == INVALID_FILE_ATTRIBUTES) return FALSE;
        return put(schemes,L"Mochira",scheme,REG_SZ);
    }
    if (!strcmp(op,"apply")) return registered && (active || apply());
    if (!strcmp(op,"restore")) return active && restore();
    if (!strcmp(op,"cleanup")) {
        if (active) {
            if (!restore()) return FALSE;
            inUse = FALSE;
        }
        if (inUse || (autostart && RegDeleteKeyValueW(HKEY_CURRENT_USER,startup,L"Mochira"))) return FALSE;
        if (!registered) return TRUE;
    } else if (strcmp(op,"uninstall")) return FALSE;
    return registered && !inUse && !RegDeleteKeyValueW(HKEY_CURRENT_USER,schemes,L"Mochira");
}

int main(int argc, char **argv) {
    HANDLE mutex = CreateMutexW(NULL, TRUE, L"Local\\MochiraDesktopControl");
    if (!mutex || GetLastError() == ERROR_ALREADY_EXISTS || argc != 2 || !catalog() || !execute(argv[1])) {
        fputs("Mochira control failed. Check for another installation or customized cursor paths.\n", stderr);
        return 1;
    }
    if (strcmp(argv[1],"status")) puts("true");
    return 0;
}
