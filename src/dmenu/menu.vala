namespace XimperShellLauncher {
    internal class Dmenu : Object {
        public GenericArray<MenuItem> items { get; private set; }
        public signal void selected (string title);

        public Dmenu () throws Error {
            var input = new DataInputStream (new UnixInputStream (0, false));
            input.set_newline_type (DataStreamNewlineType.ANY);
            items = new GenericArray<MenuItem> ();
            size_t length;
            string? line;
            while ((line = input.read_line (out length)) != null)
                if (line != "") items.add (new MenuItem (line, length));
        }
    }

    internal class MenuItem : Object {
        public string title;
        public Icon? icon;
        public string? description;
        public string search_text;

        public MenuItem (string line, size_t length) throws Error {
            title = line;
            if (!title.validate ())
                throw new IOError.INVALID_DATA ("Invalid UTF-8 menu title");

            if (title.length < length) {
                size_t offset = title.length + 1;
                unowned string metadata = (string) ((char*) line + offset);
                if (!metadata.validate ((ssize_t) (length - offset)))
                    throw new IOError.INVALID_DATA ("Invalid menu metadata");

                var fields = metadata.split ("\x1f");
                for (int i = 0; i + 1 < fields.length; i += 2) {
                    if (fields[i + 1] == "") continue;
                    switch (fields[i]) {
                        case "icon":
                            string value = fields[i + 1];
                            icon = Path.is_absolute (value) ? (Icon) new FileIcon (File.new_for_path (value)) :
                                new ThemedIcon (value);
                            break;
                        case "description": description = fields[i + 1]; break;
                    }
                }
            }

            search_text = title.casefold ();
            if (description != null) search_text += "\n" + description.casefold ();
        }
    }
}
