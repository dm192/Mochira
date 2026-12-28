// The service shares the tray's UI thread for state changes. Pipe I/O stays
// on a worker so a slow controller cannot delay the overlay or input.
#include "channel.h"
static volatile LONG feedbackEnabled = 1;
static HANDLE channel;

static void enableFeedback(BOOL enabled) {
    DWORD value = enabled;
    RegSetKeyValueW(HKEY_CURRENT_USER, settings, L"Feedback", REG_DWORD, &value, sizeof(value));
    InterlockedExchange(&feedbackEnabled, enabled);
}

static BOOL createChannel(void) {
    wchar_t acl[256], name[256];
    if (!channelIdentity(name, acl)) return FALSE;
    SECURITY_ATTRIBUTES attributes = {.nLength = sizeof(attributes)};
    if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(acl, SDDL_REVISION_1,
            &attributes.lpSecurityDescriptor, NULL)) return FALSE;
    channel = CreateNamedPipeW(name, PIPE_ACCESS_DUPLEX | FILE_FLAG_FIRST_PIPE_INSTANCE,
        PIPE_TYPE_MESSAGE | PIPE_READMODE_MESSAGE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS,
        1, 512, 512, 1000, &attributes);
    LocalFree(attributes.lpSecurityDescriptor);
    DWORD value, bytes = sizeof(value);
    if (RegGetValueW(HKEY_CURRENT_USER, settings, L"Feedback", RRF_RT_REG_DWORD,
                     NULL, &value, &bytes) == ERROR_SUCCESS) feedbackEnabled = !!value;
    return channel != INVALID_HANDLE_VALUE;
}

static DWORD WINAPI serve(LPVOID window) {
    for (;;) {
        if (!ConnectNamedPipe(channel, NULL) && GetLastError() != ERROR_PIPE_CONNECTED) {
            DisconnectNamedPipe(channel);
            Sleep(30);
            continue;
        }
        char request[128] = {0}, response[192], op[16], expected[128];
        DWORD count = 0, id;
        BOOL stop = FALSE;
        for (int i = 0; i < 100 && PeekNamedPipe(channel, NULL, 0, NULL, &count, NULL) && !count; ++i)
            Sleep(10);
        // Only the canonical single-message envelope from control.c is accepted.
        if (count && ReadFile(channel, request, sizeof(request)-1, &count, NULL) &&
            sscanf(request, "{\"v\":1,\"id\":%lu,\"op\":\"%15[a-z]", &id, op) == 2) {
            StringCchPrintfA(expected, sizeof(expected), "{\"v\":1,\"id\":%lu,\"op\":\"%s\"}", id, op);
            if (strlen(expected) == count && !memcmp(request, expected, count)) {
                BOOL valid = TRUE;
                if (!strcmp(op, "enable")) enableFeedback(TRUE);
                else if (!strcmp(op, "disable")) enableFeedback(FALSE);
                else if (!strcmp(op, "stop")) stop = TRUE;
                else if (strcmp(op, "status")) valid = FALSE;
                StringCchPrintfA(response, sizeof(response),
                    "{\"v\":1,\"id\":%lu,\"enabled\":%s,\"error\":%s}\n", id,
                    feedbackEnabled ? "true" : "false", valid ? "null" : "\"unsupported\"");
                WriteFile(channel, response, (DWORD)strlen(response), &count, NULL);
                FlushFileBuffers(channel);
            }
        }
        DisconnectNamedPipe(channel);
        if (stop) { PostMessageW((HWND)window, WM_CLOSE, 0, 0); return 0; }
    }
}
