// The service owns a non-activating overlay. Pipe I/O stays
// on a worker so a slow controller cannot delay the overlay or input.
#include "channel.h"
static volatile LONG feedbackEnabled = 1;
static HANDLE channel;

static BOOL enableFeedback(BOOL enabled) {
    DWORD value = enabled;
    if (RegSetKeyValueW(HKEY_CURRENT_USER, settings, L"Feedback", REG_DWORD, &value, sizeof(value)) != ERROR_SUCCESS) return FALSE;
    InterlockedExchange(&feedbackEnabled, enabled);
    return TRUE;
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
        DWORD count = 0, id, version;
        BOOL stop = FALSE;
        for (int i = 0; i < 100 && PeekNamedPipe(channel, NULL, 0, NULL, &count, NULL) && !count; ++i)
            Sleep(10);
        // Only the canonical single-message envelope from control.c is accepted.
        if (count && ReadFile(channel, request, sizeof(request)-1, &count, NULL) &&
            sscanf(request, "{\"v\":%lu,\"id\":%lu,\"op\":\"%15[a-z]", &version, &id, op) == 3 && (version==1 || version==2)) {
            StringCchPrintfA(expected, sizeof(expected), "{\"v\":%lu,\"id\":%lu,\"op\":\"%s\"}", version, id, op);
            if (strlen(expected) == count && !memcmp(request, expected, count)) {
                BOOL valid = TRUE;
                if (!strcmp(op,"reload")) valid=(BOOL)SendMessageW((HWND)window,RELOAD,0,0);
                else if (!strcmp(op,"enable") || !strcmp(op,"disable")) {
                    valid=enableFeedback(!strcmp(op,"enable"));
                    if (!feedbackEnabled) SendMessageW((HWND)window,RESET_GESTURE,0,0);
                }
                else if (!strcmp(op, "stop")) stop = TRUE;
                else if (strcmp(op, "status")) valid = FALSE;
                StringCchPrintfA(response, sizeof(response),
                    "{\"v\":%lu,\"id\":%lu,\"enabled\":%s,\"error\":%s}\n", version, id,
                    feedbackEnabled ? "true" : "false", valid ? "null" : "\"unsupported\"");
                WriteFile(channel, response, (DWORD)strlen(response), &count, NULL);
                FlushFileBuffers(channel);
            }
        }
        DisconnectNamedPipe(channel);
        if (stop) { PostMessageW((HWND)window, WM_CLOSE, 0, 0); return 0; }
    }
}
