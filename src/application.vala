namespace XimperShellLauncher {

    public class Application : Adw.Application {

        public ConfigManager config { get; private set; }
        public Ximper.AppCatalog app_provider { get; private set; }
        public LaunchHistory launch_history { get; private set; }
        public DockClient dock_client { get; private set; }
        public Ximper.Session session { get; private set; }

        private GridWindow? grid_window;
        private bool pending_toggle;
        private LauncherDBusService? dbus_service;
        private GamepadController? gamepad;

        private OptionEntry[] options;

        public Application () {
            Object (
                application_id: "ru.ximperlinux.shell.Launcher",
                flags: ApplicationFlags.HANDLES_COMMAND_LINE
            );
            options = {
                { "dmenu", 0, 0, OptionArg.NONE, null, _("Choose an item from standard input"), null },
                { "toggle", 't', 0, OptionArg.NONE, null, _("Toggle the application launcher"), null },
                { "reload", 0, 0, OptionArg.NONE, null, _("Reload configuration from disk"), null },
                {
                    "describe", 0, 0, OptionArg.NONE, null,
                    _("Print configuration and parameter metadata as JSON"), null
                },
                { "preset", 0, 0, OptionArg.STRING, null, _("Apply a preset, replacing the current tile layout"), "NAME" },
                { "list-presets", 0, 0, OptionArg.NONE, null, _("List available presets"), null },
                { null }
            };
            add_main_option_entries (options);
        }

        private static string? preset_option_error (VariantDict options) {
            string? name = null;
            if (!options.lookup ("preset", "s", out name)) return null;
            if (name == null || !Presets.is_valid (name))
                return _("Invalid preset. Expected exactly: 8.1, 10, ximper, wofi.\n");
            if (options.contains ("describe") || options.contains ("reload") || options.contains ("list-presets"))
                return _("--preset cannot be combined with --describe, --reload or --list-presets.\n");
            return null;
        }

        protected override int handle_local_options (VariantDict options) {
            if (options.contains ("dmenu")) return run_dmenu ();

            // Runs before registration/startup: invalid requests cannot create config.
            string? error = preset_option_error (options);
            if (error != null) {
                stderr.printf ("%s", error);
                return 1;
            }
            if (options.contains ("list-presets")) {
                stdout.printf ("%s", Presets.list_description ());
                return 0;
            }
            return -1;
        }

        private int run_dmenu () {
            Dmenu choices;
            config = new ConfigManager ();
            try {
                config.load_config (false);
                choices = new Dmenu ();
            } catch (Error error) {
                stderr.printf ("dmenu: %s\n", error.message);
                return 1;
            }
            if (choices.items.length == 0) return 1;
            if (!Gtk.init_check () || !GtkLayerShell.is_supported ()) {
                stderr.printf ("dmenu: %s\n", _("A Wayland display with layer-shell is required"));
                return 1;
            }
            Adw.init ();
            load_css ();
            var loop = new MainLoop ();
            session = new Ximper.Session ();
            var display = Gdk.Display.get_default ();
            if (display.get_monitors ().get_n_items () > 1 && session.supports (Ximper.Interest.OUTPUTS)) {
                ulong ready = session.changed.connect (() => loop.quit ());
                var timeout = new TimeoutSource (250);
                timeout.set_callback (() => { loop.quit (); return Source.REMOVE; });
                timeout.attach (null);
                session.start (Ximper.Interest.OUTPUTS);
                if (!(Ximper.Interest.OUTPUTS in session.snapshot.loaded)) loop.run ();
                timeout.destroy ();
                session.disconnect (ready);
            }
            var window = new GridWindow (this, choices);
            string? selected = null;
            choices.selected.connect (title => selected = title);
            ulong visibility_handler = window.notify["visible"].connect (() => {
                if (!window.visible) loop.quit ();
            });
            window.open_grid ();
            if (window.visible) loop.run ();
            window.disconnect (visibility_handler);
            window.destroy ();
            session.stop ();
            if (selected == null) return 1;
            stdout.printf ("%s\n", selected);
            return 0;
        }

        protected override void startup () {
            base.startup ();

            config = new ConfigManager ();
            config.load ();

            app_provider = new Ximper.AppCatalog ();

            launch_history = new LaunchHistory ();

            dock_client = new DockClient ();
            session = new Ximper.Session ();
            if (session.supports (Ximper.Interest.OUTPUTS)) {
                session.changed.connect (() => {
                    if (pending_toggle) {
                        pending_toggle = false;
                        grid_window.toggle_menu ();
                    }
                });
                session.start (Ximper.Interest.OUTPUTS);
            }

            load_css ();
        }

        protected override void shutdown () {
            session.stop ();
            base.shutdown ();
        }

        protected override bool dbus_register (DBusConnection conn, string object_path) throws Error {
            base.dbus_register (conn, object_path);
            dbus_service = new LauncherDBusService (this);
            conn.register_object ("/ru/ximperlinux/shell/Launcher", dbus_service);
            return true;
        }

        protected override int command_line (ApplicationCommandLine cmdline) {
            var options = cmdline.get_options_dict ();

            string? error = preset_option_error (options);
            if (error != null) {
                cmdline.printerr ("%s", error);
                return 1;
            }
            string? preset = null;
            if (options.lookup ("preset", "s", out preset)) {
                if (grid_window != null && grid_window.layout_busy) {
                    cmdline.printerr ("%s", _("Cannot apply a preset while a tile drag is active.\n"));
                    return 1;
                }
                // Preserve unrelated settings as currently saved on disk,
                // even if an external editor changed them since startup.
                try {
                    var candidate = new ConfigManager ();
                    candidate.load_config (false);
                    app_provider.scan ();
                    Presets.apply (preset, candidate, app_provider.apps);
                    candidate.save_checked ();
                    config.replace_with (candidate);
                } catch (Error e) {
                    cmdline.printerr ("%s\n", e.message);
                    return 1;
                }
                if (grid_window != null) {
                    grid_window.settle_transition ();
                    grid_window.reload_from_config ();
                }
                cmdline.print (_("Preset '%s' applied; the previous tile layout was replaced.\n"), preset);
                activate ();
                if (options.contains ("toggle")) toggle_grid ();
                return 0;
            }

            if (options.contains ("describe")) {
                cmdline.print ("%s", describe_json (config));
                return 0;
            }

            activate ();

            if (options.contains ("toggle")) {
                toggle_grid ();
                return 0;
            }

            if (options.contains ("reload")) {
                try {
                    reload_config ();
                    return 0;
                } catch (Error e) {
                    cmdline.printerr ("%s\n", e.message);
                    return 1;
                }
            }

            return 0;
        }

        public void toggle_grid () {
            if (grid_window == null) return;
            if (session.supports (Ximper.Interest.OUTPUTS) && session.error_message == null &&
                !(Ximper.Interest.OUTPUTS in session.snapshot.loaded)) {
                pending_toggle = !pending_toggle;
                return;
            }
            grid_window.toggle_menu ();
        }

        public void reload_config () throws Error {
            if (grid_window != null) grid_window.settle_transition ();
            config.load_config (true);
            app_provider.scan ();
            if (grid_window != null)
                grid_window.reload_from_config ();
        }

        protected override void activate () {
            if (grid_window != null) return;

            grid_window = new GridWindow (this);
            add_window (grid_window);

            gamepad = new GamepadController (grid_window);
            gamepad.device_connected_notify.connect ((name) => {
                grid_window.show_toast (_("Gamepad connected: ") + name);
            });
        }

        public void pin_to_dock (string desktop_id) {
            dock_client.pin (desktop_id);
        }

        public void unpin_from_dock (string desktop_id) {
            dock_client.unpin (desktop_id);
        }

        public bool is_dock_running () {
            return dock_client.is_available ();
        }

        public bool is_pinned_in_dock (string desktop_id) {
            return dock_client.is_pinned (desktop_id);
        }

        private XimperGtk.ComponentStyles styles;

        private void load_css () {
            if (styles == null) styles = new XimperGtk.ComponentStyles (Gdk.Display.get_default ());
            styles.load ("launcher", "tile-menu");
        }
    }
}
