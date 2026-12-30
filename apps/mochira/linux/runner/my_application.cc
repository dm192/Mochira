#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

struct _MyApplication {
  GtkApplication parent_instance;
  FlMethodChannel* links;
  gboolean ready;
  gchar* pending;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  GtkWindow* active = gtk_application_get_active_window(GTK_APPLICATION(application));
  if (active) {
    gtk_window_present(active);
    return;
  }
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));

  // Use a header bar when running in GNOME as this is the common style used
  // by applications and is the setup most users will be using (e.g. Ubuntu
  // desktop).
  // If running on X and not using GNOME then just use a traditional title bar
  // in case the window manager does more exotic layout, e.g. tiling.
  // If running on Wayland assume the header bar will work (may need changing
  // if future cases occur).
  gboolean use_header_bar = TRUE;
#ifdef GDK_WINDOWING_X11
  GdkScreen* screen = gtk_window_get_screen(window);
  if (GDK_IS_X11_SCREEN(screen)) {
    const gchar* wm_name = gdk_x11_screen_get_window_manager_name(screen);
    if (g_strcmp0(wm_name, "GNOME Shell") != 0) {
      use_header_bar = FALSE;
    }
  }
#endif
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "Mochira");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "Mochira");
  }

  gtk_window_set_default_size(window, 1280, 720);
  gtk_widget_show(GTK_WIDGET(window));

  g_autoptr(FlDartProject) project = fl_dart_project_new();


  FlView* view = fl_view_new(project);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  // Dart subscribes after the first frame. Hold the cold-start URI until then.
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->links = fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "mochira/links", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->links,
    [](FlMethodChannel*, FlMethodCall* call, gpointer data) {
      auto app = MY_APPLICATION(data);
      app->ready = TRUE;
      g_autoptr(FlValue) value = app->pending ? fl_value_new_string(app->pending) : fl_value_new_null();
      fl_method_call_respond_success(call, value, nullptr);
      g_clear_pointer(&app->pending, g_free);
    }, self, nullptr);
  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// GApplication forwards subsequent launches to the session's existing window.
static int command_line(GApplication* application, GApplicationCommandLine* cmd) {
  auto self = MY_APPLICATION(application);
  int count;
  g_auto(GStrv) args = g_application_command_line_get_arguments(cmd, &count);
  if (count > 2 || (count == 2 && strlen(args[1]) > 2048)) return 1;
  g_application_activate(application);
  if (count == 2) {
    if (self->ready) {
      g_autoptr(FlValue) value = fl_value_new_string(args[1]);
      fl_method_channel_invoke_method(self->links, "open", value, nullptr, nullptr, nullptr);
    } else {
      g_free(self->pending);
      self->pending = g_strdup(args[1]);
    }
  }
  return 0;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  //MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application startup.

  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);
}

// Implements GApplication::shutdown.
static void my_application_shutdown(GApplication* application) {
  //MyApplication* self = MY_APPLICATION(object);

  // Perform any actions required at application shutdown.

  G_APPLICATION_CLASS(my_application_parent_class)->shutdown(application);
}

// Implements GObject::dispose.
static void my_application_dispose(GObject* object) {
  MyApplication* self = MY_APPLICATION(object);
  g_clear_pointer(&self->pending, g_free);
  g_clear_object(&self->links);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->command_line = command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // Set the program name to the application ID, which helps various systems
  // like GTK and desktop environments map this running application to its
  // corresponding .desktop file. This ensures better integration by allowing
  // the application to be recognized beyond its binary name.
  g_set_prgname(APPLICATION_ID);

  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", APPLICATION_ID,
                                     "flags", G_APPLICATION_HANDLES_COMMAND_LINE,
                                     nullptr));
}
