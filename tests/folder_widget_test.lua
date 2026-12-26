local selectedGlyph = nil
local selectedText = nil
local toggledPanel = nil

barWidget = {
    setGlyph = function(value)
        selectedGlyph = value
    end,
    setText = function(value)
        selectedText = value
    end,
}

noctalia = {
    togglePanel = function(panelId)
        toggledPanel = panelId
    end,
}

dofile("media-watcher/folder_widget.luau")
update()

assert(selectedGlyph == "folder", "bar widget uses a folder glyph")
assert(selectedText == "Series", "bar widget has a concise label")
onClick()
assert(toggledPanel == "s74rk1113r/media-watcher:folder-manager", "bar widget opens the folder manager")

print("folder widget test passed")
