local logic = require("./media_watcher_logic.luau")

local configHome = noctalia.getenv("XDG_CONFIG_HOME")
if configHome == nil or configHome == "" then
    configHome = noctalia.expandPath("~/.config")
end

local dataDirectory = configHome .. "/noctalia-media-watcher"
local configPath = dataDirectory .. "/media-watcher.conf"
local panelId = "s74rk1113r/media-watcher:folder-manager"
local rows = {}
local nextRowId = 0
local pickerInFlight = false
local loadError = nil
local statusText = ""

local function new_row(path)
    nextRowId = nextRowId + 1
    return { id = nextRowId, path = path or "" }
end

local function legacy_folders()
    local folders = noctalia.getConfig("folders")
    if type(folders) == "table" then
        return folders
    end
    return {}
end

local function load_folders()
    local contents = noctalia.readFile(configPath)
    local savedFolders = {}
    local schemaVersion = nil

    if contents ~= nil then
        local decodedSuccessfully, settings = pcall(noctalia.json.decode, contents)
        if not decodedSuccessfully or type(settings) ~= "table" or type(settings.folders) ~= "table" then
            return nil, "The saved folder configuration is invalid JSON."
        end
        savedFolders = settings.folders
        schemaVersion = settings.schema_version
    end

    if schemaVersion ~= 2 and #savedFolders == 0 then
        local legacy = legacy_folders()
        if #legacy > 0 then
            savedFolders = legacy
        end
    end

    local _, validationError, normalized = logic.index_folders(savedFolders)
    if validationError ~= nil then
        return nil, validationError
    end
    return normalized
end

local function persist_folders()
    local selected = {}
    for _, row in ipairs(rows) do
        if row.path ~= "" then
            table.insert(selected, row.path)
        end
    end

    local _, validationError, normalized = logic.index_folders(selected)
    if validationError ~= nil then
        return false, validationError
    end

    local encodedSuccessfully, contents = pcall(noctalia.json.encode, {
        schema_version = 2,
        folders = normalized,
    })
    if not encodedSuccessfully then
        return false, "Could not encode the folder configuration: " .. tostring(contents)
    end

    local directoryCreated, directoryError = noctalia.mkdirAll(dataDirectory)
    if not directoryCreated then
        return false, "Could not create the configuration directory: " .. tostring(directoryError)
    end

    local temporaryPath = configPath .. ".tmp"
    local written, writeError = noctalia.writeFile(temporaryPath, contents)
    if not written then
        return false, "Could not write the folder configuration: " .. tostring(writeError)
    end

    local renamed, renameError = noctalia.renameFile(temporaryPath, configPath)
    if not renamed then
        noctalia.removeFile(temporaryPath)
        return false, "Could not replace the folder configuration: " .. tostring(renameError)
    end

    local normalizedIndex = 1
    for _, row in ipairs(rows) do
        if row.path ~= "" then
            row.path = normalized[normalizedIndex]
            normalizedIndex = normalizedIndex + 1
        end
    end
    return true
end

local render

local function choose_folder(row)
    if loadError ~= nil or pickerInFlight then
        return
    end

    pickerInFlight = true
    statusText = "Opening folder picker..."
    render()

    local launched = noctalia.runAsync({
        "zenity",
        "--file-selection",
        "--directory",
        "--modal",
        "--title=Choose a series folder",
    }, function(result)
        pickerInFlight = false
        if result.timedOut then
            statusText = "The folder picker timed out. Please try again."
        elseif result.exitCode == 0 then
            local selectedPath = (result.stdout or ""):gsub("[\r\n]+$", "")
            if selectedPath == "" then
                statusText = "The picker returned an empty folder path."
            else
                local previousPath = row.path
                row.path = selectedPath
                local saved, saveError = persist_folders()
                if saved then
                    statusText = "Folder saved."
                else
                    row.path = previousPath
                    statusText = saveError
                end
            end
        elseif result.exitCode == 1 then
            statusText = "Folder selection cancelled."
        else
            statusText = "The folder picker could not choose a folder."
        end
        noctalia.togglePanel(panelId)
        render()
    end, 60000)

    if launched then
        panel.close()
    else
        pickerInFlight = false
        statusText = "Zenity is unavailable. Install zenity to choose folders."
        render()
    end
end

local function remove_row(row)
    if loadError ~= nil then
        return
    end

    local index = nil
    for rowIndex, candidate in ipairs(rows) do
        if candidate == row then
            index = rowIndex
            break
        end
    end
    if index == nil then
        return
    end

    table.remove(rows, index)
    local saved, saveError = persist_folders()
    if not saved then
        table.insert(rows, index, row)
        statusText = saveError
    else
        statusText = "Folder removed."
    end
    render()
end

render = function()
    local folderRows = {}
    for _, row in ipairs(rows) do
        table.insert(folderRows, ui.row({ gap = 8, align = "center", key = "folder-row-" .. row.id }, {
            ui.label({
                text = row.path ~= "" and row.path or "Choose a folder for this row",
                flexGrow = 1,
            }),
            ui.button({
                text = "Choose folder",
                enabled = loadError == nil and not pickerInFlight,
                onClick = function()
                    choose_folder(row)
                end,
            }),
            ui.button({
                text = "Remove",
                variant = "ghost",
                enabled = loadError == nil and not pickerInFlight,
                onClick = function()
                    remove_row(row)
                end,
            }),
        }))
    end

    local statusChildren = {}
    if loadError ~= nil then
        table.insert(statusChildren, ui.label({ text = loadError }))
    elseif statusText ~= "" then
        table.insert(statusChildren, ui.label({ text = statusText }))
    end

    panel.render(ui.column({ gap = 12, padding = 20, fill = true }, {
        ui.label({ text = "Series folders", fontSize = 18 }),
        ui.label({ text = "Choose a folder for each series. Changes are saved immediately." }),
        ui.scroll({ gap = 8, flexGrow = 1 }, folderRows),
        ui.row({ gap = 8 }, {
            ui.button({
                text = "Add another folder",
                enabled = loadError == nil and not pickerInFlight,
                onClick = function()
                    table.insert(rows, new_row())
                    statusText = ""
                    render()
                end,
            }),
        }),
        ui.column({ gap = 4 }, statusChildren),
    }))
end

function onOpen()
    local folders, folderError = load_folders()
    rows = {}
    loadError = folderError
    statusText = ""

    if folders ~= nil then
        for _, folder in ipairs(folders) do
            table.insert(rows, new_row(folder))
        end
    end
    render()
end
