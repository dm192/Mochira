#pragma once
#include <sddl.h>

// Scope the named pipe to one user AND one interactive session.
static BOOL channelIdentity(wchar_t *name, wchar_t *acl) {
    HANDLE token;
    DWORD length = 0, session;
    BYTE info[sizeof(TOKEN_USER) + SECURITY_MAX_SID_SIZE];
    LPWSTR sid;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return FALSE;
    BOOL ok = GetTokenInformation(token, TokenUser, info, sizeof(info), &length);
    CloseHandle(token);
    if (!ok || !ProcessIdToSessionId(GetCurrentProcessId(), &session) ||
        !ConvertSidToStringSidW(((TOKEN_USER *)info)->User.Sid, &sid)) return FALSE;
    StringCchPrintfW(acl, 256, L"D:P(A;;GA;;;%ls)", sid);
    StringCchPrintfW(name, 256, L"\\\\.\\pipe\\Mochira-%ls-%lu", sid, session);
    LocalFree(sid);
    return TRUE;
}
