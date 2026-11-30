namespace XimperShellLauncher {

    public string describe_json (ConfigManager config, bool running = true, string? error = null) {
        var provider_manager = new SearchProviderManager (config);
        provider_manager.scan_providers (true);

        var description = new Ximper.ComponentDescription (1, config.source_file);
        description.use_locked_json ();
        description.document.set_boolean_member ("validate_stdin", true);
        description.runtime.set_boolean_member ("running", running);
        if (error == null) {
            description.set_config (config.snapshot (true));
            description.set_initial_config (config.initial_document ());
        } else {
            description.config_error (error);
        }
        var providers = new Json.Builder ();
        add_search_provider_array (providers, provider_manager.providers);
        description.metadata.set_member ("search_providers", providers.get_root ());
        var paths = new Json.Object ();
        paths.set_array_member ("search_providers", strings ({ "search", "providers" }));
        description.metadata.set_object_member ("storage_paths", paths);

        var objects = new Json.Object ();
        objects.set_object_member ("animation_open", animation_schema (AnimationProfile.opening ()));
        objects.set_object_member ("animation_hide", animation_schema (AnimationProfile.hiding ()));
        objects.set_object_member ("sidebar", sidebar_schema ());
        description.metadata.set_object_member ("object_properties", objects);

        var schema = new Ximper.PropertySchema ();
        schema.array ("output", "string");
        schema.array ("groups", "object", true);
        schema.array ("search_providers", "object");
        schema.integer ("max_columns", "Maximum columns (0 = automatic)", 0, 0, 20
        );
        var cell = schema.integer ("cell_size", "Tile cell size (0 = automatic)", 0, 0, 512
        );
        cell.set_string_member ("unit", "px");
        var special = new Json.Object ();
        special.set_string_member ("0", "automatic");
        cell.set_object_member ("special_values", special);
        schema.integer ("tile_icon_size", "Tile icon size (0 = automatic)", 0, 0, 128);
        schema.boolean ("tile_square_labels", "Show names on square tiles", false);
        schema.boolean ("groups_enabled", "Show tile groups", true);
        schema.text ("layer", "Layer-shell layer", "overlay",
            { "background", "bottom", "top", "overlay" }
        );
        schema.text ("launcher_mode", "Launcher mode", "tiles", { "tiles", "wofi", "combined" }
        );
        schema.text ("tile_mode", "Tile mode", "all", { "all", "pinned" }
        );
        schema.text ("group_layout", "Group layout", "vertical", { "vertical", "horizontal" }
        );
        schema.text ("app_list_side", "Application list side", "left", { "left", "right" }
        );
        schema.text ("app_list_sort", "Application list sorting", "alphabetical", { "relevance", "alphabetical" }
        );
        schema.text ("search_sort", "Local search sorting", "relevance", { "relevance", "alphabetical" }
        );
        schema.text ("window_mode", "Window mode", "floating", { "floating", "fullscreen" }
        );
        schema.boolean ("close_on_focus_loss", "Close on focus loss", true);
        schema.boolean ("close_on_outside_click", "Close on outside click instead of focus loss", false);
        schema.text ("floating_position", "Floating window position", "custom",
            { "custom", "top-left", "top", "top-right", "left", "center", "right",
              "bottom-left", "bottom", "bottom-right" }
        );
        schema.integer ("floating_margin", "Floating edge margin", 16, 0, 512);
        // Legacy pixel offsets remain readable for compatibility, not writable controls.
        foreach (string name in new string[] { "floating_x", "floating_y" }) {
            var legacy = schema.field (name, "Legacy pixel offset (unused; use percent position)", "integer");
            legacy.set_boolean_member ("readOnly", true);
            legacy.set_boolean_member ("deprecated", true);
        }
        schema.integer ("floating_width", "Floating width", 1120, 320, 4096);
        schema.integer ("floating_height", "Floating height", 880, 240, 4096);
        schema.integer ("floating_x_percent", "Floating horizontal position", 50, 0, 100
        );
        schema.integer ("floating_y_percent", "Floating vertical position", 50, 0, 100
        );
        schema.integer ("wallpaper_fit", "Wallpaper fit", 2, 0, 3);
        schema.integer ("wallpaper_opacity", "Wallpaper opacity", 100, 0, 100);
        schema.integer ("wallpaper_dim", "Wallpaper dimming", 0, 0, 100);
        schema.integer ("background_opacity", "Background opacity", 100, 0, 100);
        schema.boolean ("search_providers_enabled", "Enable search providers", true
        );
        schema.text ("wallpaper_path", "Wallpaper path", "");
        description.set_properties (schema);
        return description.to_json () + "\n";
    }

    private Json.Array strings (string[] values) {
        var array = new Json.Array ();
        foreach (var value in values) array.add_string_element (value);
        return array;
    }

    private Json.Object object_schema (Ximper.PropertySchema fields, Json.Builder? defaults = null) {
        var obj = new Json.Object ();
        obj.set_string_member ("type", "object");
        obj.set_object_member ("properties", fields.properties);
        if (defaults != null) {
            obj.set_string_member ("consumer_compatibility", "unverified");
            obj.set_member ("default", defaults.get_root ());
        }
        return obj;
    }

    private Json.Object sidebar_schema () {
        var schema = new Ximper.PropertySchema ();
        schema.boolean ("enabled", "Show action panel", false);
        schema.text ("position", "Action panel position", "left",
            { "left", "right", "above-search", "below-search", "in-search" });
        schema.boolean ("show_labels", "Show action labels", false);
        schema.integer ("background_opacity", "Panel background opacity (%)", 0, 0, 100);
        schema.integer ("width", "Vertical panel width (0 = automatic)", 0, 0, 400);
        schema.integer ("height", "Horizontal panel height (0 = automatic)", 0, 0, 160);
        schema.integer ("icon_size", "Action icon size", 24, 8, 64);
        schema.integer ("button_height", "Button height", 44, 24, 96);
        schema.integer ("spacing", "Button spacing", 4, 0, 32);
        schema.integer ("padding", "Panel padding", 6, 0, 24);
        foreach (var section in new string[] { "start", "end" }) {
            var items = schema.array (section, "object").get_object_member ("items");
            items.set_array_member ("action_types", strings ({ "command", "application", "folder", "menu", "separator" }));
            items.set_array_member ("fields", strings ({ "type", "label", "icon", "confirm", "close_launcher", "argv", "cwd", "desktop_id", "path", "items" }));
            items.set_int_member ("max_menu_depth", 8);
            items.set_boolean_member ("implicit_shell", false);
        }
        var defaults = new Json.Builder ();
        new SidebarConfig ().serialize (defaults);
        return object_schema (schema, defaults);
    }

    private Json.Object animation_schema (AnimationProfile defaults) {
        var schema = new Ximper.PropertySchema ();
        schema.text ("effect", "Effect (none disables)", defaults.effect.to_string (),
            { "none", "fade", "slide", "zoom", "pop" });
        foreach (var section in new string[] { "fade", "slide", "zoom", "pop" }) {
            var fields = new Ximper.PropertySchema ();
            switch (section) {
            case "fade":
                fields.integer ("duration_ms", "Duration (ms)", defaults.fade_duration_ms, 0, 2000);
                break;
            case "slide":
                fields.text ("direction", "Screen edge", defaults.slide_direction.to_string (), { "left", "right", "top", "bottom" });
                fields.integer ("duration_ms", "Flight duration (ms; opening spring settles afterwards)", defaults.slide_duration_ms, 0, 2000);
                break;
            case "zoom":
                fields.integer ("scale_percent", "Scale (%)", 85, 50, 100);
                fields.integer ("duration_ms", "Duration (ms)", 200, 0, 2000);
                break;
            case "pop":
                fields.integer ("scale_percent", "Scale (%)", 85, 50, 100);
                fields.integer ("damping_percent", "Damping (%)", 65, 30, 200);
                fields.integer ("stiffness", "Spring stiffness (mass fixed at 1)", 300, 50, 1200);
                break;
            }
            schema.properties.set_object_member (section, object_schema (fields));
        }
        var values = new Json.Builder ();
        defaults.serialize (values);
        var animation = object_schema (schema, values);
        animation.set_string_member ("scope", "local-selected-monitor");
        return animation;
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
}
