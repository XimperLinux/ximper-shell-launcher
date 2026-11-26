namespace XimperShellLauncher {

    public string describe_json (ConfigManager config, bool running = true) {
        var provider_manager = new SearchProviderManager (config);
        provider_manager.scan_providers (true);

        var description = new Ximper.ComponentDescription (1, config.source_file);
        description.use_locked_json ();
        description.runtime.set_boolean_member ("running", running);
        description.document.set_member ("config", config.snapshot (true));
        description.set_initial_config (config.initial_document ());
        var builder = new Json.Builder ();
        builder.begin_object ();
        builder.set_member_name ("search_providers");
        add_search_provider_array (builder, provider_manager.providers);
        builder.set_member_name ("storage_paths");
        builder.begin_object ();
        builder.set_member_name ("search_providers");
        builder.begin_array (); builder.add_string_value ("search"); builder.add_string_value ("providers"); builder.end_array ();
        builder.end_object ();
        // Additive schema namespace: existing flat property consumers are unchanged.
        builder.set_member_name ("object_properties");
        builder.begin_object ();
        add_animation_schema (builder, "animation_open", AnimationProfile.opening ());
        add_animation_schema (builder, "animation_hide", AnimationProfile.hiding ());
        add_sidebar_schema (builder);
        builder.end_object ();
        builder.set_member_name ("properties");
        builder.begin_object ();
        builder.set_member_name ("output");
        builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("array");
        builder.set_member_name ("items"); builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("string"); builder.end_object ();
        builder.end_object ();
        builder.set_member_name ("groups");
        builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("array");
        builder.set_member_name ("items"); builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("object"); builder.end_object ();
        builder.set_member_name ("readOnly"); builder.add_boolean_value (true);
        builder.end_object ();
        builder.set_member_name ("search_providers");
        builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("array");
        builder.set_member_name ("items"); builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("object"); builder.end_object ();
        builder.end_object ();
        add_integer_property (
            builder, "max_columns", "Maximum columns (0 = automatic)", 0, 0, 20
        );
        add_integer_property (
            builder, "cell_size", "Tile cell size (0 = automatic)", 0, 0, 512
        );
        add_integer_property (builder, "tile_icon_size", "Tile icon size (0 = automatic)", 0, 0, 128);
        add_boolean_property (builder, "tile_square_labels", "Show names on square tiles", false);
        add_boolean_property (builder, "groups_enabled", "Show tile groups", true);
        add_enum_property (
            builder, "layer", "Layer-shell layer", "overlay",
            { "background", "bottom", "top", "overlay" }
        );
        add_enum_property (
            builder, "launcher_mode", "Launcher mode", "tiles", { "tiles", "wofi", "combined" }
        );
        add_enum_property (
            builder, "tile_mode", "Tile mode", "all", { "all", "pinned" }
        );
        add_enum_property (
            builder, "group_layout", "Group layout", "vertical", { "vertical", "horizontal" }
        );
        add_enum_property (
            builder, "app_list_side", "Application list side", "left", { "left", "right" }
        );
        add_enum_property (
            builder, "app_list_sort", "Application list sorting", "alphabetical", { "relevance", "alphabetical" }
        );
        add_enum_property (
            builder, "search_sort", "Local search sorting", "relevance", { "relevance", "alphabetical" }
        );
        add_enum_property (
            builder, "window_mode", "Window mode", "floating", { "floating", "fullscreen" }
        );
        add_boolean_property (builder, "close_on_focus_loss", "Close on focus loss", true);
        add_enum_property (
            builder, "floating_position", "Floating window position", "custom",
            { "custom", "top-left", "top", "top-right", "left", "center", "right",
              "bottom-left", "bottom", "bottom-right" }
        );
        add_integer_property (builder, "floating_margin", "Floating edge margin", 16, 0, 512);
        // Legacy pixel offsets remain readable for compatibility, not writable controls.
        foreach (string name in new string[] { "floating_x", "floating_y" }) {
            add_property (builder, name, "Legacy pixel offset (unused; use percent position)", "integer");
            builder.set_member_name ("readOnly"); builder.add_boolean_value (true);
            builder.set_member_name ("deprecated"); builder.add_boolean_value (true);
            builder.end_object ();
        }
        add_integer_property (builder, "floating_width", "Floating width", 1120, 320, 4096);
        add_integer_property (builder, "floating_height", "Floating height", 880, 240, 4096);
        add_integer_property (
            builder, "floating_x_percent", "Floating horizontal position", 50, 0, 100
        );
        add_integer_property (
            builder, "floating_y_percent", "Floating vertical position", 50, 0, 100
        );
        add_integer_property (builder, "wallpaper_fit", "Wallpaper fit", 2, 0, 3);
        add_integer_property (builder, "wallpaper_opacity", "Wallpaper opacity", 100, 0, 100);
        add_integer_property (builder, "wallpaper_dim", "Wallpaper dimming", 0, 0, 100);
        add_integer_property (builder, "background_opacity", "Background opacity", 100, 0, 100);
        add_boolean_property (
            builder, "search_providers_enabled", "Enable search providers", true
        );
        add_string_property (builder, "wallpaper_path", "Wallpaper path", "");
        builder.end_object ();
        builder.end_object ();
        var metadata = builder.get_root ().get_object ();
        foreach (var key in metadata.get_members ())
            description.metadata.set_member (key, metadata.get_member (key).copy ());
        return description.to_json () + "\n";
    }

    private void add_sidebar_schema (Json.Builder builder) {
        builder.set_member_name ("sidebar"); builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("object");
        builder.set_member_name ("consumer_compatibility"); builder.add_string_value ("unverified");
        builder.set_member_name ("default"); new SidebarConfig ().serialize (builder);
        builder.set_member_name ("properties"); builder.begin_object ();
        add_boolean_property (builder, "enabled", "Show action panel", false);
        add_enum_property (builder, "position", "Action panel position", "left",
            { "left", "right", "above-search", "below-search", "in-search" });
        add_boolean_property (builder, "show_labels", "Show action labels", false);
        add_integer_property (builder, "background_opacity", "Panel background opacity (%)", 0, 0, 100);
        add_integer_property (builder, "width", "Vertical panel width (0 = automatic)", 0, 0, 400);
        add_integer_property (builder, "height", "Horizontal panel height (0 = automatic)", 0, 0, 160);
        add_integer_property (builder, "icon_size", "Action icon size", 24, 8, 64);
        add_integer_property (builder, "button_height", "Button height", 44, 24, 96);
        add_integer_property (builder, "spacing", "Button spacing", 4, 0, 32);
        add_integer_property (builder, "padding", "Panel padding", 6, 0, 24);
        string[] sections = { "start", "end" };
        foreach (string section in sections) {
            builder.set_member_name (section); builder.begin_object ();
            builder.set_member_name ("type"); builder.add_string_value ("array");
            builder.set_member_name ("items"); builder.begin_object ();
            builder.set_member_name ("type"); builder.add_string_value ("object");
            builder.set_member_name ("action_types"); builder.begin_array ();
            foreach (string kind in new string[] { "command", "application", "folder", "menu", "separator" }) builder.add_string_value (kind);
            builder.end_array ();
            builder.set_member_name ("fields"); builder.begin_array ();
            foreach (string field in new string[] { "type", "label", "icon", "confirm", "close_launcher", "argv", "cwd", "desktop_id", "path", "items" }) builder.add_string_value (field);
            builder.end_array ();
            builder.set_member_name ("max_menu_depth"); builder.add_int_value (8);
            builder.set_member_name ("implicit_shell"); builder.add_boolean_value (false);
            builder.end_object (); builder.end_object ();
        }
        builder.end_object (); builder.end_object ();
    }

    private void add_animation_schema (Json.Builder builder, string name, AnimationProfile defaults) {
        builder.set_member_name (name);
        builder.begin_object ();
        builder.set_member_name ("type"); builder.add_string_value ("object");
        builder.set_member_name ("consumer_compatibility"); builder.add_string_value ("unverified");
        builder.set_member_name ("scope"); builder.add_string_value ("local-selected-monitor");
        builder.set_member_name ("default"); defaults.serialize (builder);
        builder.set_member_name ("properties"); builder.begin_object ();
        add_enum_property (builder, "effect", "Effect (none disables)", defaults.effect.to_string (),
            { "none", "fade", "slide", "zoom", "pop" });
        string[] sections = { "fade", "slide", "zoom", "pop" };
        foreach (var section in sections) {
            builder.set_member_name (section); builder.begin_object ();
            builder.set_member_name ("type"); builder.add_string_value ("object");
            builder.set_member_name ("properties"); builder.begin_object ();
            switch (section) {
            case "fade":
                add_integer_property (builder, "duration_ms", "Duration (ms)", defaults.fade_duration_ms, 0, 2000);
                break;
            case "slide":
                add_enum_property (builder, "direction", "Screen edge", defaults.slide_direction.to_string (), { "left", "right", "top", "bottom" });
                add_integer_property (builder, "duration_ms", "Flight duration (ms; opening spring settles afterwards)", defaults.slide_duration_ms, 0, 2000);
                break;
            case "zoom":
                add_integer_property (builder, "scale_percent", "Scale (%)", 85, 50, 100);
                add_integer_property (builder, "duration_ms", "Duration (ms)", 200, 0, 2000);
                break;
            case "pop":
                add_integer_property (builder, "scale_percent", "Scale (%)", 85, 50, 100);
                add_integer_property (builder, "damping_percent", "Damping (%)", 65, 30, 200);
                add_integer_property (builder, "stiffness", "Spring stiffness (mass fixed at 1)", 300, 50, 1200);
                break;
            }
            builder.end_object (); builder.end_object ();
        }
        builder.end_object (); builder.end_object ();
    }

    private void add_search_provider_array (
        Json.Builder builder,
        GenericArray<SearchProviderInfo> providers
    ) {
        builder.begin_array ();
        for (uint i = 0; i < providers.length; i++) {
            var provider = providers[i];
            builder.begin_object ();
            builder.set_member_name ("id");
            builder.add_string_value (provider.desktop_id);
            builder.set_member_name ("name");
            builder.add_string_value (provider.name ?? provider.desktop_id);
            builder.set_member_name ("bus_name");
            builder.add_string_value (provider.bus_name);
            builder.set_member_name ("object_path");
            builder.add_string_value (provider.object_path);
            builder.set_member_name ("icon");
            if (provider.icon != null) {
                builder.add_string_value (provider.icon.to_string ());
            } else {
                builder.add_null_value ();
            }
            builder.end_object ();
        }
        builder.end_array ();
    }

    private void add_property (Json.Builder builder, string name, string title, string type) {
        builder.set_member_name (name);
        builder.begin_object ();
        builder.set_member_name ("title");
        builder.add_string_value (title);
        builder.set_member_name ("type");
        builder.add_string_value (type);
    }

    private void add_boolean_property (
        Json.Builder builder,
        string name,
        string title,
        bool default_value
    ) {
        add_property (builder, name, title, "boolean");
        builder.set_member_name ("default");
        builder.add_boolean_value (default_value);
        builder.end_object ();
    }

    private void add_string_property (
        Json.Builder builder,
        string name,
        string title,
        string default_value
    ) {
        add_property (builder, name, title, "string");
        builder.set_member_name ("default");
        builder.add_string_value (default_value);
        builder.end_object ();
    }

    private void add_enum_property (
        Json.Builder builder,
        string name,
        string title,
        string default_value,
        string[] values
    ) {
        add_property (builder, name, title, "string");
        builder.set_member_name ("default");
        builder.add_string_value (default_value);
        builder.set_member_name ("enum");
        builder.begin_array ();
        foreach (var value in values) {
            builder.add_string_value (value);
        }
        builder.end_array ();
        builder.end_object ();
    }

    private void add_integer_property (
        Json.Builder builder,
        string name,
        string title,
        int default_value,
        int minimum,
        int maximum
    ) {
        add_property (builder, name, title, "integer");
        builder.set_member_name ("default");
        builder.add_int_value (default_value);
        builder.set_member_name ("minimum");
        builder.add_int_value (minimum);
        builder.set_member_name ("maximum");
        builder.add_int_value (maximum);
        if (name == "cell_size") {
            builder.set_member_name ("unit"); builder.add_string_value ("px");
            builder.set_member_name ("special_values"); builder.begin_object ();
            builder.set_member_name ("0"); builder.add_string_value ("automatic");
            builder.end_object ();
        }
        builder.end_object ();
    }
}
