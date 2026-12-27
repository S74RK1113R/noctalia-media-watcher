local logic = dofile("media-watcher/media_watcher_logic.luau")

local function equal(actual, expected, label)
    if actual ~= expected then
        error(label .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
end

local function truthy(value, label)
    if not value then
        error(label .. ": expected a truthy value")
    end
end

local function falsy(value, label)
    if value then
        error(label .. ": expected a falsy value")
    end
end

local folders, _, normalized = logic.index_folders({
    "/home/user/Series/Drama/",
    "/home/user/Series/Comedy",
})
truthy(folders, "unique folder names are accepted")
equal(folders.Drama, "/home/user/Series/Drama", "trailing slash is normalized")
equal(normalized[2], "/home/user/Series/Comedy", "normalized path is preserved")

local duplicate, duplicate_error = logic.index_folders({
    "/home/user/Series/Drama",
    "/mnt/archive/Drama",
})
falsy(duplicate, "duplicate final folder names are rejected")
truthy(duplicate_error, "duplicate validation explains its failure")

local open = logic.parse_openwindow("0x123,1,Luciole,Drama - Luciole,1")
equal(open.address, "0x123", "openwindow address")
equal(open.class, "Luciole", "openwindow class")
equal(open.title, "Drama - Luciole,1", "openwindow title keeps commas")

local title = logic.parse_windowtitlev2("0x123,Comedy - Luciole")
equal(title.address, "0x123", "windowtitlev2 address")
equal(title.title, "Comedy - Luciole", "windowtitlev2 title")
equal(logic.folder_for_title(title.title, folders), "/home/user/Series/Comedy", "title maps to configured path")
falsy(logic.folder_for_title("Other - Luciole", folders), "unconfigured title is ignored")

local active = logic.parse_activewindow("Luciole,Drama - Luciole,Episode 01")
equal(active.class, "Luciole", "activewindow class")
equal(active.title, "Drama - Luciole,Episode 01", "activewindow title keeps commas")

truthy(logic.is_luciole_class("luciole"), "Luciole class is recognized")
falsy(logic.is_luciole_class("firefox"), "unrelated class is ignored")
equal(logic.last_chapter({ ["/home/user/Series/Drama"] = { last_chapter = "Episode 01.mkv" } }, "/home/user/Series/Drama"), "Episode 01.mkv", "recorded chapter is returned")
falsy(logic.last_chapter({}, "/home/user/Series/Drama"), "missing chapter stays empty")

print("media watcher logic tests passed")
