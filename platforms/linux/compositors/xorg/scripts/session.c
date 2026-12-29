/* This unmapped selection owner scopes feedback to an opted-in Xorg login. */
#include <X11/Xlib.h>
#include <stdio.h>
#include <unistd.h>
#include <stdlib.h>
#include <string.h>

// The server reads a bounded window property, never a user file.
static int publish(Display *display, Window owner)
{
    Atom key = XInternAtom(display, "_MOCHIRA_XORG_MOTION_V2", True);
    const char *config = getenv("XDG_CONFIG_HOME"), *home = getenv("HOME");
    char path[4096];
    unsigned char data[3953];
    if (!key || !home || snprintf(path, sizeof(path), "%s%s/mochira/profile.bin",
            config && *config ? config : home, config && *config ? "" : "/.config") >= (int)sizeof(path))
        return 1;
    if (!owner)
        return 0;
    FILE *file = fopen(path, "rb");
    if (file) {
        size_t n = fread(data, 1, sizeof(data), file);
        fclose(file);
        if (n != 3952 || memcmp(data, "MOT1", 4))
            return 1;
        XChangeProperty(display, owner, key, key, 8, PropModeReplace, data, n);
    } else {
        XDeleteProperty(display, owner, key);
    }
    XSync(display, False);
    return 0;
}

int main(int argc, char **argv)
{
    const char *type = getenv("XDG_SESSION_TYPE");
    if (!type || strcmp(type, "x11"))
        return 1;
    Display *display = XOpenDisplay(NULL);
    // Only look up the marker. Creating it here would make a stock server
    // pass its own compatibility check.
    if (!display || XInternAtom(display, "_MOCHIRA_XORG_V1", True) == None)
        return 1;
    Atom selection = XInternAtom(display, "_MOCHIRA_XORG_FEEDBACK", False);
    Window current = XGetSelectionOwner(display, selection);
    if (argc == 2 && !strcmp(argv[1], "--profile"))
        return publish(display, current);
    if (argc == 2 && !strcmp(argv[1], "--probe")) {
        if (XInternAtom(display, "_MOCHIRA_XORG_CONTROL_V1", True) == None)
            return 1;
        return current == None ? 3 : 0;
    }
    if (argc == 2 && !strcmp(argv[1], "--check"))
        return current == None;
    if (argc == 2 && !strcmp(argv[1], "--stop")) {
        XSetSelectionOwner(display, selection, None, CurrentTime);
        XSync(display, False);
        return 0;
    }
    if (argc != 1 || current != None)
        return 1;
    // Autostart keeps loading the same Xorg binary even when effects are off.
    const char *config = getenv("XDG_CONFIG_HOME"), *home = getenv("HOME");
    char path[4096];
    if (!home || snprintf(path, sizeof(path), "%s%s/mochira/xorg.off",
                         config && *config ? config : home,
                         config && *config ? "" : "/.config") >= (int)sizeof(path))
        return 1;
    if (access(path, F_OK) == 0)
        return 0;
    // The unmapped window keeps the selection alive until logout or --stop.
    // Closing the connection also clears ownership if the helper crashes.
    Window owner = XCreateSimpleWindow(display, DefaultRootWindow(display),
                                       0, 0, 1, 1, 0, 0, 0);
    publish(display, owner);
    XSetSelectionOwner(display, selection, owner, CurrentTime);
    if (XGetSelectionOwner(display, selection) != owner)
        return 1;
    for (;;) {
        XEvent event;
        XNextEvent(display, &event);
        if (event.type == SelectionClear)
            break;
    }
    XCloseDisplay(display);
    return 0;
}
