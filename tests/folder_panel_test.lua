local savedConfig = { schema_version = 2, folders = {} }
local encodedConfig = "INITIAL"
local legacyFolders = {}
local files = {
    ["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] = encodedConfig,
}
local currentTree = nil
local nextPickerResult = {
    exitCode = 0,
    stdout = "/home/test/Series/Drama\n",
    stderr = "",
    timedOut = false,
}
local pickerLaunches = 0
local pickerAvailable = true
local writes = 0
local writeFails = false
local renameFails = false
local pendingPickerCallback = nil
local panelCloseCount = 0
local panelReopenCount = 0

package.preload["./media_watcher_logic.luau"] = function()
    return dofile("media-watcher/media_watcher_logic.luau")
end

noctalia = {
    getenv = function() return nil end,
    expandPath = function() return "/home/test/.config" end,
    getConfig = function(key)
        if key == "folders" then
            return legacyFolders
        end
    end,
    json = {
        encode = function(value)
            savedConfig = value
            encodedConfig = "SAVED"
            return encodedConfig
        end,
        decode = function(contents)
            if contents == "INITIAL" or contents == "SAVED" then
                return savedConfig
            end
            error("unexpected JSON fixture")
        end,
    },
    readFile = function(path)
        return files[path]
    end,
    mkdirAll = function()
        return true
    end,
    writeFile = function(path, contents)
        if writeFails then
            return false, "simulated write failure"
        end
        files[path] = contents
        writes = writes + 1
        return true
    end,
    renameFile = function(from, to)
        if renameFails then
            return false, "simulated rename failure"
        end
        files[to] = files[from]
        files[from] = nil
        return true
    end,
    removeFile = function(path)
        files[path] = nil
        return true
    end,
    log = function() end,
    runAsync = function(argv, callback, timeout)
        pickerLaunches = pickerLaunches + 1
        assert(argv[1] == "zenity", "folder picker uses the configured helper")
        assert(argv[2] == "--file-selection", "folder picker opens a selection dialog")
        assert(argv[3] == "--directory", "folder picker selects directories")
        assert(argv[4] == "--modal", "folder picker requests modal foreground presentation")
        assert(timeout == 60000, "picker gets the documented maximum timeout")
        if not pickerAvailable then
            return false
        end
        pendingPickerCallback = callback
        return true
    end,
    togglePanel = function(panelId)
        assert(panelId == "s74rk1113r/media-watcher:folder-manager", "picker completion reopens the folder manager")
        panelReopenCount = panelReopenCount + 1
    end,
}

local function make_node(kind)
    return function(props, children)
        return { kind = kind, props = props or {}, children = children or {} }
    end
end

ui = {
    column = make_node("column"),
    row = make_node("row"),
    scroll = make_node("scroll"),
    label = make_node("label"),
    input = make_node("input"),
    button = make_node("button"),
}

panel = {
    render = function(tree)
        currentTree = tree
    end,
    close = function()
        panelCloseCount = panelCloseCount + 1
    end,
}

local function collect(tree, predicate, found)
    found = found or {}
    if predicate(tree) then
        table.insert(found, tree)
    end
    for _, child in ipairs(tree.children or {}) do
        collect(child, predicate, found)
    end
    return found
end

local function buttons_named(name)
    return collect(currentTree, function(node)
        return node.kind == "button" and node.props.text == name
    end)
end

local function click(name, index)
    local buttons = buttons_named(name)
    assert(buttons[index], "expected button " .. name .. " at index " .. tostring(index))
    buttons[index].props.onClick()
end

local function finish_picker()
    assert(pendingPickerCallback ~= nil, "launched picker has a completion callback")
    local callback = pendingPickerCallback
    pendingPickerCallback = nil
    callback(nextPickerResult)
end

dofile("media-watcher/folder_panel.luau")
onOpen()
assert(#buttons_named("Add another folder") == 1, "folder manager offers an add-row button")

click("Add another folder", 1)
assert(#buttons_named("Choose folder") == 1, "new folder row offers a picker button")
click("Choose folder", 1)
assert(pickerLaunches == 1, "picker launches when its row button is clicked")
assert(panelCloseCount == 1, "folder manager closes while the picker is open")
finish_picker()
assert(#savedConfig.folders == 1, "selected folder is saved")
assert(savedConfig.folders[1] == "/home/test/Series/Drama", "selected path is normalized and stored")
assert(panelReopenCount == 1, "folder manager reopens when picker selection completes")

click("Add another folder", 1)
nextPickerResult = {
    exitCode = 0,
    stdout = "/home/test/Series/Comedy\n",
    stderr = "",
    timedOut = false,
}
click("Choose folder", 2)
finish_picker()
assert(#savedConfig.folders == 2, "adding another row preserves prior folders")
assert(savedConfig.folders[2] == "/home/test/Series/Comedy", "second selection is stored")

click("Add another folder", 1)
nextPickerResult = {
    exitCode = 0,
    stdout = "/mnt/archive/Drama\n",
    stderr = "",
    timedOut = false,
}
local writesBeforeDuplicate = writes
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeDuplicate, "duplicate final names do not overwrite saved config")
assert(#savedConfig.folders == 2, "duplicate selection leaves saved folders unchanged")
assert(#collect(currentTree, function(node)
    return node.kind == "label" and node.props.text:find("unique final names", 1, true) ~= nil
end) == 1, "duplicate validation is shown in the panel")

local writesBeforeCancel = writes
nextPickerResult = { exitCode = 1, stdout = "", stderr = "", timedOut = false }
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeCancel, "canceling the picker does not change saved config")

pickerAvailable = false
click("Choose folder", 3)
assert(writes == writesBeforeCancel, "a missing picker helper does not change saved config")
assert(#collect(currentTree, function(node)
    return node.kind == "label" and node.props.text:find("Zenity", 1, true) ~= nil
end) == 1, "missing helper shows an actionable message")

pickerAvailable = true
local savedBytes = files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"]
nextPickerResult = { exitCode = 2, stdout = "/not/saved", stderr = "picker error", timedOut = false }
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeCancel, "picker errors do not write config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedBytes, "picker errors preserve saved config bytes")

nextPickerResult = { exitCode = 0, stdout = "/home/test/Series/Documentary\n", stderr = "", timedOut = true }
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeCancel, "picker timeouts do not write config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedBytes, "picker timeouts preserve saved config bytes")

nextPickerResult = { exitCode = 0, stdout = "/home/test/Series/Documentary\n", stderr = "", timedOut = false }
writeFails = true
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeCancel, "write failures do not replace config")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedBytes, "write failures preserve saved config bytes")
writeFails = false

renameFails = true
click("Choose folder", 3)
finish_picker()
assert(writes == writesBeforeCancel + 1, "rename failure does not count as a config replacement")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] == savedBytes, "rename failures preserve saved config bytes")
assert(files["/home/test/.config/noctalia-media-watcher/media-watcher.conf.tmp"] == nil, "rename failures clean up the temporary file")
renameFails = false

click("Remove", 3)
assert(#savedConfig.folders == 2, "removing an empty row preserves the saved folder list")
assert(#buttons_named("Choose folder") == 2, "the removed row disappears")

files["/home/test/.config/noctalia-media-watcher/media-watcher.conf"] = nil
legacyFolders = { "/home/test/Legacy/Series" }
onOpen()
assert(#buttons_named("Choose folder") == 1, "legacy configured folders are shown for migration")
assert(#collect(currentTree, function(node)
    return node.kind == "label" and node.props.text == "/home/test/Legacy/Series"
end) == 1, "legacy folder paths remain visible")

print("folder panel test passed")
