#include "my_application.h"

#include <flutter_linux/flutter_linux.h>
#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif

#include "flutter/generated_plugin_registrant.h"

extern "C" void RegisterLinuxWindow(void* window);

struct _MyApplication {
  GtkApplication parent_instance;
  char** dart_entrypoint_arguments;
  GtkWindow* main_window;
  FlMethodChannel* native_channel;
  gboolean quit_pending;
};

G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

static void on_quit_prepared(GObject* channel, GAsyncResult* result,
                             gpointer user_data) {
  g_autoptr(GObject) application = G_OBJECT(user_data);
  MyApplication* self = MY_APPLICATION(application);
  g_autoptr(FlMethodResponse) response = fl_method_channel_invoke_method_finish(
      FL_METHOD_CHANNEL(channel), result, nullptr);
  self->quit_pending = FALSE;
  if (self->main_window == nullptr) return;

  if (response != nullptr && FL_IS_METHOD_SUCCESS_RESPONSE(response)) {
    FlValue* value = fl_method_success_response_get_result(
        FL_METHOD_SUCCESS_RESPONSE(response));
    if (value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_BOOL &&
        fl_value_get_bool(value)) {
      gtk_widget_destroy(GTK_WIDGET(self->main_window));
      g_application_quit(G_APPLICATION(self));
      return;
    }
  }

  const gboolean chinese = g_str_has_prefix(g_get_language_names()[0], "zh");
  gtk_window_present(self->main_window);
  GtkWidget* dialog = gtk_message_dialog_new(
      self->main_window, GTK_DIALOG_DESTROY_WITH_PARENT, GTK_MESSAGE_ERROR,
      GTK_BUTTONS_CLOSE, "%s",
      chinese ? "无法安全退出 XConnect，请重试。"
              : "XConnect could not quit safely. Try again.");
  g_signal_connect_swapped(dialog, "response", G_CALLBACK(gtk_widget_destroy),
                           dialog);
  gtk_widget_show(dialog);
}

static void request_quit(GSimpleAction*, GVariant*, gpointer user_data) {
  MyApplication* self = MY_APPLICATION(user_data);
  if (self->quit_pending || self->native_channel == nullptr) return;
  self->quit_pending = TRUE;
  fl_method_channel_invoke_method(self->native_channel, "prepareDesktopQuit",
                                  nullptr, nullptr, on_quit_prepared,
                                  g_object_ref(self));
}

// Implements GApplication::activate.
static void my_application_activate(GApplication* application) {
  MyApplication* self = MY_APPLICATION(application);
  if (self->main_window != nullptr) {
    gtk_window_present(self->main_window);
    return;
  }
  GtkWindow* window =
      GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  self->main_window = window;
  g_object_add_weak_pointer(G_OBJECT(window),
                            reinterpret_cast<gpointer*>(&self->main_window));
  RegisterLinuxWindow(window);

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
  const gboolean chinese = g_str_has_prefix(g_get_language_names()[0], "zh");
  GtkWidget* quit = gtk_button_new_with_label(chinese ? "退出" : "Quit");
  gtk_actionable_set_action_name(GTK_ACTIONABLE(quit), "app.quit");
  gtk_widget_show(quit);
  if (use_header_bar) {
    GtkHeaderBar* header_bar = GTK_HEADER_BAR(gtk_header_bar_new());
    gtk_widget_show(GTK_WIDGET(header_bar));
    gtk_header_bar_set_title(header_bar, "xconnect");
    gtk_header_bar_set_show_close_button(header_bar, TRUE);
    gtk_header_bar_pack_end(header_bar, quit);
    gtk_window_set_titlebar(window, GTK_WIDGET(header_bar));
  } else {
    gtk_window_set_title(window, "xconnect");
  }

  gtk_window_set_default_size(window, 1280, 720);
  gtk_widget_show(GTK_WIDGET(window));

  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_dart_entrypoint_arguments(project, self->dart_entrypoint_arguments);

  FlView* view = fl_view_new(project);
  gtk_widget_show(GTK_WIDGET(view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->native_channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "plus.svc.xconnect/native", FL_METHOD_CODEC(codec));

  // X11 window managers with server-side decorations still need a visible Quit.
  GtkWidget* content = gtk_box_new(GTK_ORIENTATION_VERTICAL, 0);
  if (!use_header_bar) {
    gtk_widget_set_halign(quit, GTK_ALIGN_END);
    gtk_box_pack_start(GTK_BOX(content), quit, FALSE, FALSE, 0);
  }
  gtk_box_pack_start(GTK_BOX(content), GTK_WIDGET(view), TRUE, TRUE, 0);
  gtk_container_add(GTK_CONTAINER(window), content);
  gtk_widget_show(content);

  fl_register_plugins(FL_PLUGIN_REGISTRY(view));

  gtk_widget_grab_focus(GTK_WIDGET(view));
}

// Implements GApplication::local_command_line.
static gboolean my_application_local_command_line(GApplication* application, gchar*** arguments, int* exit_status) {
  MyApplication* self = MY_APPLICATION(application);
  // Handle version flags before D-Bus registration or GTK/Flutter initialization.
  if (*arguments != nullptr) {
    for (gint i = 1; (*arguments)[i] != nullptr; ++i) {
      const gchar* arg = (*arguments)[i];
      if (g_strcmp0(arg, "-v") == 0 || g_strcmp0(arg, "--version") == 0) {
        g_print("xconnect %s\n", XCONNECT_APP_VERSION);
        *exit_status = 0;
        return TRUE;
      }
    }
  }
  // Strip out the first argument as it is the binary name.
  self->dart_entrypoint_arguments = g_strdupv(*arguments + 1);

  g_autoptr(GError) error = nullptr;
  if (!g_application_register(application, nullptr, &error)) {
     g_warning("Failed to register: %s", error->message);
     *exit_status = 1;
     return TRUE;
  }

  g_application_activate(application);
  *exit_status = 0;

  return TRUE;
}

// Implements GApplication::startup.
static void my_application_startup(GApplication* application) {
  G_APPLICATION_CLASS(my_application_parent_class)->startup(application);

  g_autoptr(GSimpleAction) quit = g_simple_action_new("quit", nullptr);
  g_signal_connect(quit, "activate", G_CALLBACK(request_quit), application);
  g_action_map_add_action(G_ACTION_MAP(application), G_ACTION(quit));
  const gchar* quit_accels[] = {"<Primary>q", nullptr};
  gtk_application_set_accels_for_action(GTK_APPLICATION(application), "app.quit",
                                        quit_accels);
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
  if (self->main_window != nullptr) {
    g_object_remove_weak_pointer(
        G_OBJECT(self->main_window), reinterpret_cast<gpointer*>(&self->main_window));
  }
  g_clear_object(&self->native_channel);
  g_clear_pointer(&self->dart_entrypoint_arguments, g_strfreev);
  G_OBJECT_CLASS(my_application_parent_class)->dispose(object);
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
  G_APPLICATION_CLASS(klass)->local_command_line = my_application_local_command_line;
  G_APPLICATION_CLASS(klass)->startup = my_application_startup;
  G_APPLICATION_CLASS(klass)->shutdown = my_application_shutdown;
  G_OBJECT_CLASS(klass)->dispose = my_application_dispose;
}

static void my_application_init(MyApplication* self) {}

MyApplication* my_application_new() {
  // A user's D-Bus may be shared by several desktop sessions. Scope uniqueness
  // to the display so a second launch restores the window on the same desktop.
  const gchar* display = g_getenv("WAYLAND_DISPLAY");
  const gchar* protocol = "wayland";
  if (display == nullptr || *display == '\0') {
    display = g_getenv("DISPLAY");
    protocol = "x11";
  }
  g_autofree gchar* identity =
      g_strdup_printf("%s:%s", protocol, display == nullptr ? "" : display);
  g_autofree gchar* digest =
      g_compute_checksum_for_string(G_CHECKSUM_SHA256, identity, -1);
  g_autofree gchar* application_id =
      g_strdup_printf("%s.session_%.16s", APPLICATION_ID, digest);
  return MY_APPLICATION(g_object_new(my_application_get_type(),
                                     "application-id", application_id,
                                     "flags", static_cast<GApplicationFlags>(0),
                                     nullptr));
}
