namespace XimperShellLauncher {

    public class ConfigManager : Object {

        public SidebarConfig sidebar = new SidebarConfig ();
        public AnimationProfile animation_open = AnimationProfile.opening ();
        public AnimationProfile animation_hide = AnimationProfile.hiding ();

        public int max_columns { get; set; default = 0; }
        public int cell_size { get; set; default = 0; }
        public int tile_icon_size { get; set; default = 0; }
        public bool tile_square_labels { get; set; default = false; }
        public string layer { get; set; default = "overlay"; }
        public LauncherMode launcher_mode { get; set; default = LauncherMode.TILES; }
        public TileMode tile_mode { get; set; default = TileMode.ALL; }
        public GroupLayout group_layout { get; set; default = GroupLayout.VERTICAL; }
        public bool groups_enabled { get; set; default = true; }
        public AppListSide app_list_side { get; set; default = AppListSide.LEFT; }
        public AppListSort app_list_sort { get; set; default = AppListSort.ALPHABETICAL; }
        public AppListSort search_sort { get; set; default = AppListSort.RELEVANCE; }
        public WindowMode window_mode { get; set; default = WindowMode.FLOATING; }
        public bool close_on_focus_loss { get; set; default = true; }
        private bool? outside_click_override;
        private bool apply_outside_click_preset;
        public bool close_on_outside_click {
            get { return outside_click_override != null && (bool) outside_click_override; }
        }
        public FloatingPosition floating_position { get; set; default = FloatingPosition.CUSTOM; }
        public int floating_margin { get; set; default = 16; }
        public int floating_x { get; set; default = 0; }
        public int floating_y { get; set; default = 24; }
        public int floating_width { get; set; default = 1120; }
        public int floating_height { get; set; default = 880; }
        public int floating_x_percent { get; set; default = 50; }
        public int floating_y_percent { get; set; default = 50; }
        // Empty means the compositor-selected active output.
        public GenericArray<string> output;
        public string wallpaper_path { get; set; default = ""; }
        public int wallpaper_fit { get; set; default = 2; }
        public int wallpaper_opacity { get; set; default = 100; }
        public int wallpaper_dim { get; set; default = 0; }
        public int background_opacity { get; set; default = 100; }
        public bool search_providers_enabled { get; set; default = true; }
        // Ordered list: its position controls result-section order.
        public GenericArray<SearchProviderConfig> search_providers;
        public GenericArray<GroupConfig> groups;

        internal Ximper.ConfigSource source_file = new Ximper.ConfigSource.user_file ("ximper-shell/launcher/config.json");
        private Json.Object? baseline;
        private Json.Object? legacy_document;
        private int pending_monitor_index = -1;
        public string config_file { owned get { return source_file.user_path (); } }

        public signal void output_changed ();
        public signal void launcher_layout_changed ();

        public ConfigManager () {
            output = new GenericArray<string> ();
            search_providers = new GenericArray<SearchProviderConfig> ();
            groups = new GenericArray<GroupConfig> ();

        }

        public void load () {
            try {
                load_config (true);
            } catch (Error e) {
                warning ("Failed to load config: %s", e.message);
            }
        }

        public void load_config (bool persist, string? path = null) throws Error {
            // Parse and migrate privately: failures must not mutate the live object.
            var candidate = new ConfigManager ();
            candidate.read_config (persist, path);
            replace_with (candidate);
        }

        public void replace_with (ConfigManager candidate) {
            freeze_notify ();
            foreach (var property in ((ObjectClass) get_class ()).list_properties ()) {
                if ((property.flags & ParamFlags.WRITABLE) == 0) continue;
                var value = Value (property.value_type);
                candidate.get_property (property.name, ref value);
                set_property (property.name, value);
            }
            outside_click_override = candidate.outside_click_override;
            sidebar = candidate.sidebar;
            animation_open = candidate.animation_open;
            animation_hide = candidate.animation_hide;
            output = candidate.output;
            search_providers = candidate.search_providers;
            groups = candidate.groups;
            baseline = candidate.baseline;
            legacy_document = candidate.legacy_document;
            pending_monitor_index = candidate.pending_monitor_index;
            thaw_notify ();
        }

        private void read_config (bool persist, string? path) throws Error {
            reset_to_defaults ();
            legacy_document = null;
            string source = path ?? config_file;
            if (!FileUtils.test (source, FileTest.EXISTS | FileTest.IS_SYMLINK)) {
                var legacy = Path.build_filename (Environment.get_user_config_dir (), "ximper-shell", "tile-menu", "config.json");
                if (FileUtils.test (legacy, FileTest.EXISTS)) source = legacy;
            }
            if (!FileUtils.test (source, FileTest.EXISTS | FileTest.IS_SYMLINK)) {
                // Keep historical fallbacks for fields missing from existing configs.
                apply_wofi_preset_settings ();
                floating_height = 550;
                baseline = null;
                create_default (persist);
                return;
            }

            {
                var document = source_file.read (source);
                var root = document.get_object ();
                var shape = new ConfigManager ().snapshot ();
                var collections = Json.from_string ("""{"output":[""],"groups":[{"name":"","tiles":[{"desktop_id":"","size":"","folder_name":"","folder_items":[""]}]}],"search":{"providers":[{"id":"","enabled":false}]},"monitor_index":0,"wofi_width":0,"wofi_height":0}""").get_object ();
                foreach (var key in collections.get_members ())
                    shape.get_object ().set_member (key, collections.get_member (key).copy ());
                if (root.has_member ("layer") && root.get_member ("layer").get_value_type () == typeof (int64))
                    shape.get_object ().set_int_member ("layer", 0);
                Ximper.ConfigSource.check_shape (document, shape);
                if (source != config_file) legacy_document = root;
                bool config_migrated = source != config_file;
                sidebar = SidebarConfig.read (SidebarConfig.member (root, "sidebar"));
                var opening = AnimationProfile.object_member (root, "animation_open");
                if (opening != null) animation_open.read (opening);
                var hiding = AnimationProfile.object_member (root, "animation_hide");
                if (hiding != null) animation_hide.read (hiding);

                if (root.has_member ("max_columns"))
                    max_columns = (int) root.get_int_member ("max_columns");
                if (root.has_member ("cell_size"))
                    cell_size = (int) root.get_int_member ("cell_size").clamp (0, 512);
                if (root.has_member ("tile_icon_size"))
                    tile_icon_size = int.min (128, int.max (0, (int) root.get_int_member ("tile_icon_size")));
                if (root.has_member ("tile_square_labels"))
                    tile_square_labels = root.get_boolean_member ("tile_square_labels");
                if (root.has_member ("layer")) {
                    var layer_node = root.get_member ("layer");
                    if (layer_node.get_value_type () == typeof (string))
                        layer = XimperGtk.Display.layer_name (layer_node.get_string (), "overlay");
                    else {
                        layer = XimperGtk.Display.layer_from_index ((int) layer_node.get_int ());
                        config_migrated = true;
                    }
                }
                if (root.has_member ("launcher_mode"))
                    launcher_mode = LauncherMode.from_string (root.get_string_member ("launcher_mode"));
                if (root.has_member ("tile_mode"))
                    tile_mode = TileMode.from_string (root.get_string_member ("tile_mode"));
                if (root.has_member ("group_layout"))
                    group_layout = GroupLayout.from_string (root.get_string_member ("group_layout"));
                if (root.has_member ("groups_enabled"))
                    groups_enabled = root.get_boolean_member ("groups_enabled");
                if (root.has_member ("app_list_side"))
                    app_list_side = AppListSide.from_string (root.get_string_member ("app_list_side"));
                if (root.has_member ("app_list_sort"))
                    app_list_sort = AppListSort.from_string (root.get_string_member ("app_list_sort"));
                if (root.has_member ("search_sort"))
                    search_sort = AppListSort.from_string (root.get_string_member ("search_sort"));
                if (root.has_member ("window_mode"))
                    window_mode = WindowMode.from_string (root.get_string_member ("window_mode"));
                if (root.has_member ("close_on_focus_loss"))
                    close_on_focus_loss = root.get_boolean_member ("close_on_focus_loss");
                if (root.has_member ("close_on_outside_click"))
                    outside_click_override = root.get_boolean_member ("close_on_outside_click");
                if (root.has_member ("floating_position"))
                    floating_position = FloatingPosition.from_string (root.get_string_member ("floating_position"));
                if (root.has_member ("floating_margin"))
                    floating_margin = (int) root.get_int_member ("floating_margin");
                if (root.has_member ("floating_x"))
                    floating_x = (int) root.get_int_member ("floating_x");
                if (root.has_member ("floating_y"))
                    floating_y = (int) root.get_int_member ("floating_y");
                if (root.has_member ("floating_width"))
                    floating_width = (int) root.get_int_member ("floating_width");
                else if (root.has_member ("wofi_width")) {
                    floating_width = (int) root.get_int_member ("wofi_width");
                    config_migrated = true;
                }
                if (root.has_member ("floating_height"))
                    floating_height = (int) root.get_int_member ("floating_height");
                else if (root.has_member ("wofi_height")) {
                    floating_height = (int) root.get_int_member ("wofi_height");
                    config_migrated = true;
                }
                if (root.has_member ("floating_x_percent"))
                    floating_x_percent = (int) root.get_int_member ("floating_x_percent");
                if (root.has_member ("floating_y_percent"))
                    floating_y_percent = (int) root.get_int_member ("floating_y_percent");
                if (root.has_member ("output")) {
                    output = new GenericArray<string> ();
                    var outputs = root.get_array_member ("output");
                    outputs.foreach_element ((array, i, node) => {
                        var connector = node.get_string ();
                        if (connector != null && connector.length > 0) output.add (connector);
                    });
                } else if (root.has_member ("monitor_index")) {
                    int legacy_index = (int) root.get_int_member ("monitor_index");
                    var display = Gdk.Display.get_default ();
                    if (display == null) pending_monitor_index = legacy_index;
                    if (display != null) {
                        var monitors = display.get_monitors ();
                        if (legacy_index >= 0 && legacy_index < (int) monitors.get_n_items ()) {
                            var monitor = (Gdk.Monitor) monitors.get_item ((uint) legacy_index);
                            var connector = monitor.get_connector ();
                            if (connector != null && connector.length > 0) output.add (connector);
                        }
                    }
                    config_migrated = true;
                }
                if (root.has_member ("wallpaper_path"))
                    wallpaper_path = root.get_string_member ("wallpaper_path");
                if (root.has_member ("wallpaper_fit"))
                    wallpaper_fit = (int) root.get_int_member ("wallpaper_fit");
                if (root.has_member ("wallpaper_opacity"))
                    wallpaper_opacity = (int) root.get_int_member ("wallpaper_opacity");
                if (root.has_member ("wallpaper_dim"))
                    wallpaper_dim = (int) root.get_int_member ("wallpaper_dim");
                if (root.has_member ("background_opacity"))
                    background_opacity = (int) root.get_int_member ("background_opacity");
                if (root.has_member ("search_providers_enabled"))
                    search_providers_enabled = root.get_boolean_member ("search_providers_enabled");
                if (root.has_member ("search")) {
                    var search = root.get_object_member ("search");
                    if (search.has_member ("providers")) {
                        search_providers = new GenericArray<SearchProviderConfig> ();
                        search.get_array_member ("providers").foreach_element ((array, i, node) => {
                            var provider = node.get_object ();
                            if (!provider.has_member ("id")) return;
                            var id = provider.get_string_member ("id");
                            if (id == null || id.length == 0) return;
                            bool enabled = !provider.has_member ("enabled") ||
                                provider.get_boolean_member ("enabled");
                            set_search_provider_enabled (id, enabled);
                        });
                    }
                }

                if (root.has_member ("groups")) {
                    groups = new GenericArray<GroupConfig> ();
                    var arr = root.get_array_member ("groups");
                    arr.foreach_element ((array, i, node) => {
                        var gobj = node.get_object ();
                        var group = new GroupConfig (gobj.get_string_member ("name"));

                        if (gobj.has_member ("tiles")) {
                            gobj.get_array_member ("tiles").foreach_element ((a2, j, tnode) => {
                                var tobj = tnode.get_object ();
                                var size = TileSize.from_string (tobj.get_string_member ("size"));
                                var tile = new TileConfig (
                                    tobj.get_string_member ("desktop_id"), size
                                );
                                if (tobj.has_member ("folder_name")) {
                                    tile.folder_name = tobj.get_string_member ("folder_name");
                                }
                                if (tobj.has_member ("folder_items")) {
                                    tile.folder_items = new GenericArray<string> ();
                                    tobj.get_array_member ("folder_items").foreach_element ((a3, k, fnode) => {
                                        tile.folder_items.add (fnode.get_string ());
                                    });
                                }
                                group.tiles.add (tile);
                            });
                        }

                        groups.add (group);
                    });
                }
                baseline = snapshot ().get_object ();
                if (persist && config_migrated) {
                    // Only migrate fields that still match this read under the lock.
                    baseline = root;
                    save_changes (true);
                }
            }
        }

        internal void apply_wofi_preset_settings (bool explicit_preset = false) {
            launcher_mode = LauncherMode.WOFI;
            if (explicit_preset || outside_click_override == null) outside_click_override = true;
            apply_outside_click_preset = explicit_preset;
            window_mode = WindowMode.FLOATING;
            floating_position = FloatingPosition.CENTER;
            floating_width = 640;
            floating_height = 520;
            floating_margin = 16;
            floating_x = 0;
            floating_y = 0;
            floating_x_percent = 50;
            floating_y_percent = 50;
        }

        private void reset_to_defaults () {
            pending_monitor_index = -1;
            sidebar = new SidebarConfig ();
            animation_open = AnimationProfile.opening ();
            animation_hide = AnimationProfile.hiding ();
            max_columns = 0;
            cell_size = 0;
            tile_icon_size = 0;
            tile_square_labels = false;
            layer = "overlay";
            launcher_mode = LauncherMode.TILES;
            tile_mode = TileMode.ALL;
            group_layout = GroupLayout.VERTICAL;
            groups_enabled = true;
            app_list_side = AppListSide.LEFT;
            app_list_sort = AppListSort.ALPHABETICAL;
            search_sort = AppListSort.RELEVANCE;
            window_mode = WindowMode.FLOATING;
            close_on_focus_loss = true;
            outside_click_override = null;
            floating_position = FloatingPosition.CUSTOM;
            floating_margin = 16;
            floating_x = 0;
            floating_y = 24;
            floating_width = 1120;
            floating_height = 880;
            floating_x_percent = 50;
            floating_y_percent = 50;
            output = new GenericArray<string> ();
            wallpaper_path = "";
            wallpaper_fit = 2;
            wallpaper_opacity = 100;
            wallpaper_dim = 0;
            background_opacity = 100;
            search_providers_enabled = true;
            search_providers = new GenericArray<SearchProviderConfig> ();
            groups = new GenericArray<GroupConfig> ();
        }

        public Json.Node initial_document () {
            var node = snapshot ();
            if (outside_click_override == null) node.get_object ().remove_member ("close_on_outside_click");
            if (legacy_document != null) {
                foreach (var key in legacy_document.get_members ()) {
                    if (!node.get_object ().has_member (key))
                        node.get_object ().set_member (key, legacy_document.get_member (key).copy ());
                }
            }
            return node;
        }

        public void set_output (string? connector) {
            pending_monitor_index = -1;
            output = new GenericArray<string> ();
            if (connector != null && connector.length > 0) output.add (connector);
            output_changed ();
        }

        // Group membership is launcher pinning, independent of Dock pins.
        public bool is_pinned_in_launcher (string desktop_id) {
            for (uint i = 0; i < groups.length; i++) {
                for (uint j = 0; j < groups[i].tiles.length; j++) {
                    var tile = groups[i].tiles[j];
                    if (tile.size != TileSize.FOLDER && tile.desktop_id == desktop_id) return true;
                    if (tile.folder_items != null) {
                        for (uint k = 0; k < tile.folder_items.length; k++)
                            if (tile.folder_items[k] == desktop_id) return true;
                    }
                }
            }
            return false;
        }

        public void pin_in_launcher (string desktop_id) {
            if (is_pinned_in_launcher (desktop_id)) return;
            if (groups.length == 0) groups.add (new GroupConfig (""));
            groups[0].tiles.add (new TileConfig (desktop_id, TileSize.SMALL));
            save ();
            launcher_layout_changed ();
        }

        public void unpin_from_launcher (string desktop_id) {
            bool changed = false;
            for (uint i = 0; i < groups.length; i++) {
                var tiles = groups[i].tiles;
                for (int j = (int) tiles.length - 1; j >= 0; j--) {
                    var tile = tiles[j];
                    if (tile.size != TileSize.FOLDER && tile.desktop_id == desktop_id) {
                        tiles.remove_index (j);
                        changed = true;
                    } else if (tile.folder_items != null) {
                        for (int k = (int) tile.folder_items.length - 1; k >= 0; k--) {
                            if (tile.folder_items[k] == desktop_id) {
                                tile.folder_items.remove_index (k);
                                changed = true;
                            }
                        }
                    }
                }
            }
            if (!changed) return;
            save ();
            launcher_layout_changed ();
        }

        public Json.Node snapshot (bool for_describe = false) {
            var builder = new Json.Builder ();

            builder.begin_object ();

            builder.set_member_name ("max_columns");
            builder.add_int_value (max_columns);
            builder.set_member_name ("cell_size");
            builder.add_int_value (cell_size);
            builder.set_member_name ("tile_icon_size");
            builder.add_int_value (tile_icon_size);
            builder.set_member_name ("tile_square_labels");
            builder.add_boolean_value (tile_square_labels);
            builder.set_member_name ("layer");
            builder.add_string_value (XimperGtk.Display.layer_name (layer, "overlay"));
            builder.set_member_name ("launcher_mode");
            builder.add_string_value (launcher_mode.to_string ());
            builder.set_member_name ("tile_mode");
            builder.add_string_value (tile_mode.to_string ());
            builder.set_member_name ("group_layout");
            builder.add_string_value (group_layout.to_string ());
            builder.set_member_name ("groups_enabled");
            builder.add_boolean_value (groups_enabled);
            builder.set_member_name ("app_list_side");
            builder.add_string_value (app_list_side.to_string ());
            builder.set_member_name ("app_list_sort");
            builder.add_string_value (app_list_sort.to_string ());
            builder.set_member_name ("search_sort");
            builder.add_string_value (search_sort.to_string ());
            builder.set_member_name ("window_mode");
            builder.add_string_value (window_mode.to_string ());
            builder.set_member_name ("close_on_focus_loss");
            builder.add_boolean_value (close_on_focus_loss);
            builder.set_member_name ("close_on_outside_click");
            builder.add_boolean_value (close_on_outside_click);
            builder.set_member_name ("floating_position");
            builder.add_string_value (floating_position.to_string ());
            builder.set_member_name ("floating_margin");
            builder.add_int_value (floating_margin);
            builder.set_member_name ("floating_x");
            builder.add_int_value (floating_x);
            builder.set_member_name ("floating_y");
            builder.add_int_value (floating_y);
            builder.set_member_name ("floating_width");
            builder.add_int_value (floating_width);
            builder.set_member_name ("floating_height");
            builder.add_int_value (floating_height);
            builder.set_member_name ("floating_x_percent");
            builder.add_int_value (floating_x_percent);
            builder.set_member_name ("floating_y_percent");
            builder.add_int_value (floating_y_percent);
            if (!for_describe && pending_monitor_index >= 0 && output.length == 0) {
                // An offline writer must not shadow an unresolved legacy selection.
                builder.set_member_name ("monitor_index");
                builder.add_int_value (pending_monitor_index);
            } else {
                builder.set_member_name ("output");
                builder.begin_array ();
                for (uint i = 0; i < output.length; i++) builder.add_string_value (output[i]);
                builder.end_array ();
            }
            builder.set_member_name ("wallpaper_path");
            builder.add_string_value (wallpaper_path);
            builder.set_member_name ("wallpaper_fit");
            builder.add_int_value (wallpaper_fit);
            builder.set_member_name ("wallpaper_opacity");
            builder.add_int_value (wallpaper_opacity);
            builder.set_member_name ("wallpaper_dim");
            builder.add_int_value (wallpaper_dim);
            builder.set_member_name ("background_opacity");
            builder.add_int_value (background_opacity);
            builder.set_member_name ("animation_open");
            animation_open.serialize (builder);
            builder.set_member_name ("animation_hide");
            animation_hide.serialize (builder);
            builder.set_member_name ("search_providers_enabled");
            builder.add_boolean_value (search_providers_enabled);
            if (for_describe) {
                builder.set_member_name ("search_providers");
            } else {
                builder.set_member_name ("search");
                builder.begin_object ();
                builder.set_member_name ("providers");
            }
            builder.begin_array ();
            for (uint i = 0; i < search_providers.length; i++) {
                builder.begin_object ();
                builder.set_member_name ("id");
                builder.add_string_value (search_providers[i].id);
                builder.set_member_name ("enabled");
                builder.add_boolean_value (search_providers[i].enabled);
                builder.end_object ();
            }
            builder.end_array ();
            if (!for_describe) builder.end_object ();
            builder.set_member_name ("sidebar");
            sidebar.serialize (builder, !for_describe);
            builder.set_member_name ("groups");
            builder.begin_array ();
            if (groups == null) groups = new GenericArray<GroupConfig> ();
            for (uint i = 0; i < groups.length; i++) {
                var group = groups[i];
                builder.begin_object ();
                builder.set_member_name ("name");
                builder.add_string_value (group.name);
                builder.set_member_name ("tiles");
                builder.begin_array ();
                for (uint j = 0; j < group.tiles.length; j++) {
                    var tile = group.tiles[j];
                    builder.begin_object ();
                    builder.set_member_name ("desktop_id");
                    builder.add_string_value (tile.desktop_id);
                    builder.set_member_name ("size");
                    builder.add_string_value (tile.size.to_string ());
                    if (tile.folder_name != null) {
                        builder.set_member_name ("folder_name");
                        builder.add_string_value (tile.folder_name);
                    }
                    if (tile.folder_items != null) {
                        builder.set_member_name ("folder_items");
                        builder.begin_array ();
                        for (uint k = 0; k < tile.folder_items.length; k++) {
                            builder.add_string_value (tile.folder_items[k]);
                        }
                        builder.end_array ();
                    }
                    builder.end_object ();
                }
                builder.end_array ();
                builder.end_object ();
            }
            builder.end_array ();

            builder.end_object ();

            return builder.get_root ();
        }

        public void save () {
            try {
                save_checked ();
            } catch (Error e) {
                warning ("Failed to save config: %s", e.message);
            }
        }

        public void save_checked () throws Error {
            save_changes (false);
        }

        private void save_changes (bool migrating) throws Error {
            Json.Object? current = null;
            Ximper.ConfigTransaction.update_with_initial (source_file, Json.from_string ("{}"), (latest) => {
                bool exists = FileUtils.test (config_file, FileTest.EXISTS);
                current = (exists ? snapshot () : initial_document ()).get_object ();
                // Persist the Wofi preset value, but not the general fallback.
                if (outside_click_override == null) current.remove_member ("close_on_outside_click");
                foreach (var key in current.get_members ()) {
                    var value = current.get_member (key);
                    if (key == "close_on_outside_click") {
                        // Only an explicit Wofi preset may replace the on-disk value.
                        if (apply_outside_click_preset) {
                            latest.set_member (key, value.copy ());
                            continue;
                        }
                        if (latest.has_member (key)) continue;
                    }
                    // On concurrent first launch, retain fields already initialized on disk.
                    if (baseline == null && latest.has_member (key)) continue;
                    if (migrating && latest.has_member (key) &&
                        (!baseline.has_member (key) ||
                         !latest.get_member (key).equal (baseline.get_member (key)))) continue;
                    Ximper.ConfigTransaction.merge_member (latest, key, value, exists ? baseline : null);
                }
            });
            baseline = current;
            apply_outside_click_preset = false;
        }

        public bool is_search_provider_enabled (string id) {
            for (uint i = 0; i < search_providers.length; i++) {
                if (search_providers[i].id == id) return search_providers[i].enabled;
            }
            return true;
        }

        public int search_provider_position (string id) {
            for (uint i = 0; i < search_providers.length; i++) {
                if (search_providers[i].id == id) return (int) i;
            }
            return -1;
        }

        public void set_search_provider_enabled (string id, bool enabled) {
            for (uint i = 0; i < search_providers.length; i++) {
                if (search_providers[i].id == id) {
                    search_providers[i].enabled = enabled;
                    return;
                }
            }
            search_providers.add (new SearchProviderConfig (id, enabled));
        }

        // Makes configuration order match the visible provider list. Keep entries
        // for currently unavailable providers so their preferences survive updates.
        public void sync_search_provider_order (GenericArray<string> ids) {
            var reordered = new GenericArray<SearchProviderConfig> ();
            for (uint i = 0; i < ids.length; i++) {
                bool exists = false;
                for (uint j = 0; j < search_providers.length; j++) {
                    if (search_providers[j].id == ids[i]) {
                        reordered.add (new SearchProviderConfig (
                            search_providers[j].id, search_providers[j].enabled
                        ));
                        exists = true;
                        break;
                    }
                }
                if (!exists) reordered.add (new SearchProviderConfig (ids[i]));
            }
            for (uint i = 0; i < search_providers.length; i++) {
                bool visible = false;
                for (uint j = 0; j < ids.length; j++) {
                    if (search_providers[i].id == ids[j]) {
                        visible = true;
                        break;
                    }
                }
                if (!visible) reordered.add (new SearchProviderConfig (
                    search_providers[i].id, search_providers[i].enabled
                ));
            }
            search_providers = reordered;
        }

        public void move_search_provider (string id, string target_id, bool after) {
            int source = search_provider_position (id);
            if (source < 0) {
                search_providers.add (new SearchProviderConfig (id));
                source = (int) search_providers.length - 1;
            }
            int target = search_provider_position (target_id);
            if (target < 0) {
                search_providers.add (new SearchProviderConfig (target_id));
                target = (int) search_providers.length - 1;
            }
            if (source == target) return;

            var provider = search_providers.steal_index ((uint) source);
            if (source < target) target--;
            if (after) target++;
            search_providers.insert (target, (owned) provider);
        }

        private void create_default (bool persist) throws Error {
            groups = new GenericArray<GroupConfig> ();

            var category_map = new HashTable<string, string> (str_hash, str_equal);
            category_map.insert ("Game", _("Games"));
            category_map.insert ("Network", _("Internet"));
            category_map.insert ("WebBrowser", _("Internet"));
            category_map.insert ("Email", _("Internet"));
            category_map.insert ("Chat", _("Internet"));
            category_map.insert ("InstantMessaging", _("Internet"));
            category_map.insert ("Graphics", _("Graphics"));
            category_map.insert ("Photography", _("Graphics"));
            category_map.insert ("Audio", _("Multimedia"));
            category_map.insert ("Video", _("Multimedia"));
            category_map.insert ("AudioVideo", _("Multimedia"));
            category_map.insert ("Music", _("Multimedia"));
            category_map.insert ("Player", _("Multimedia"));
            category_map.insert ("Development", _("Development"));
            category_map.insert ("IDE", _("Development"));
            category_map.insert ("TextEditor", _("Development"));
            category_map.insert ("Office", _("Office"));
            category_map.insert ("WordProcessor", _("Office"));
            category_map.insert ("Spreadsheet", _("Office"));
            category_map.insert ("Presentation", _("Office"));
            category_map.insert ("System", _("System"));
            category_map.insert ("Settings", _("System"));
            category_map.insert ("Monitor", _("System"));
            category_map.insert ("TerminalEmulator", _("System"));
            category_map.insert ("FileManager", _("System"));
            category_map.insert ("Utility", _("Utilities"));
            category_map.insert ("Accessibility", _("Utilities"));
            category_map.insert ("Calculator", _("Utilities"));
            category_map.insert ("Archiving", _("Utilities"));
            category_map.insert ("Education", _("Education"));
            category_map.insert ("Science", _("Education"));

            var folders = new HashTable<string, GenericArray<string>> (str_hash, str_equal);
            var assigned = new HashTable<string, bool> (str_hash, str_equal);

            var installed = Ximper.AppCatalog.installed ();
            for (uint i = 0; i < installed.get_n_items (); i++) {
                var entry = (Ximper.DesktopEntry) installed.get_item (i);
                var id = entry.desktop_id;
                if (assigned.contains (id)) continue;

                var cats = entry.categories;
                if (cats == null) continue;

                var cat_list = cats.split (";");
                foreach (var cat in cat_list) {
                    var trimmed = cat.strip ();
                    if (trimmed.length == 0) continue;

                    var folder_name = category_map.lookup (trimmed);
                    if (folder_name != null) {
                        if (!folders.contains (folder_name)) {
                            folders.insert (folder_name, new GenericArray<string> ());
                        }
                        folders.lookup (folder_name).add (id);
                        assigned.insert (id, true);
                        break;
                    }
                }
            }

            var main_group = new GroupConfig (_("Apps"));

            var folder_names = new GenericArray<string> ();
            folders.foreach ((name, items) => {
                if (items.length >= 2) {
                    folder_names.add (name);
                }
            });

            for (uint i = 0; i < folder_names.length; i++) {
                var fname = folder_names[i];
                var items = folders.lookup (fname);
                var tc = new TileConfig.folder (fname, items);
                main_group.tiles.add (tc);
            }

            groups.add (main_group);

            if (persist) save_checked ();
        }
    }
}
