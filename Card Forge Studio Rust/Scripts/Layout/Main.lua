-- Application presentation stays editable in Lua. Rust creates and renders controls.
return {
    Title = "Card Forge Studio Rust",
    Width = 760,
    Height = 940,
    Menus = {
        {Name = "File", Items = {{Name = "Open draw script...", Action = "open"}, {Name = "Export preview...", Action = "export"}, {Name = "Exit", Action = "exit"}}},
        {Name = "Game", Items = {{Name = "Open game...", Action = "openGame"}}},
        {Name = "Card Set", Items = {}},
        {Name = "Tools", Items = {}},
        {Name = "Window", Items = {{Name = "Base Data", Action = "baseData"}, {Name = "Final Data", Action = "finalData"}, {Name = "Source", Action = "source"}}},
        {Name = "Help", Items = {{Name = "Migration status", Action = "status"}}},
    },
    Controls = {
        {Name = "Front", Action = "front"},
        {Name = "Back", Action = "back"},
        {Name = "Reload", Action = "reload"},
    },
};
