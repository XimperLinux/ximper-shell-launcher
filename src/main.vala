int main (string[] args) {
    Intl.setlocale (LocaleCategory.ALL, "");
    string locale_dir = BuildConfig.LOCALEDIR;
    try {
        string self_path = FileUtils.read_link ("/proc/self/exe");
        string build_locale_dir = Path.build_filename (
            Path.get_dirname (self_path), "..", "po"
        );
        string translation = Path.build_filename (
            build_locale_dir, "ru", "LC_MESSAGES", BuildConfig.GETTEXT_PACKAGE + ".mo"
        );
        if (FileUtils.test (translation, FileTest.EXISTS)) locale_dir = build_locale_dir;
    } catch (FileError e) {}
    Intl.bindtextdomain (BuildConfig.GETTEXT_PACKAGE, locale_dir);
    Intl.bind_textdomain_codeset (BuildConfig.GETTEXT_PACKAGE, "UTF-8");
    Intl.textdomain (BuildConfig.GETTEXT_PACKAGE);

    if (args.length == 3 && args[1] == "--validate" && args[2] == "-") {
        try { new XimperShellLauncher.ConfigManager ().load_config (false, "/dev/stdin"); return 0; }
        catch (Error e) { printerr ("%s\n", e.message); return 1; }
    }
    if (args.length == 2 && args[1] == "--describe") {
        var config = new XimperShellLauncher.ConfigManager ();
        string? error = null;
        try { config.load_config (false); }
        catch (Error e) { error = e.message; }
        bool running = Ximper.SessionBus.is_running ("ru.ximperlinux.shell.Launcher");
        stdout.printf ("%s", XimperShellLauncher.describe_json (config, running, error));
        return 0;
    }

    var app = new XimperShellLauncher.Application ();
    return app.run (args);
}
