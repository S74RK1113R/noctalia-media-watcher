local logic = require("./media_watcher_logic.luau")

local configHome = noctalia.getenv("XDG_CONFIG_HOME")
if configHome == nil or configHome == "" then
    configHome = noctalia.expandPath("~/.config")
end

local dataDirectory = configHome .. "/noctalia-media-watcher"
local configPath = dataDirectory .. "/media-watcher.conf"
local statePath = dataDirectory .. "/media-watcher-state.json"

local foldersByName = {}
local knownWindows = {}
local pendingTitles = {}
local lookupsInFlight = {}
local activeWindowIsLuciole = nil

local function log_error(message)
    noctalia.log("Media Watcher: " .. message)
end

local function data_home()
    local directory = noctalia.getenv("XDG_DATA_HOME")
    if directory == nil or directory == "" then
        directory = noctalia.expandPath("~/.local/share")
    end
    return directory
end

local function install_vlc_integration()
    local pluginDirectory = noctalia.pluginDir()
    if type(pluginDirectory) ~= "string" or pluginDirectory == "" then
        log_error("could not locate the plugin directory; VLC integration was not installed")
        return
    end

    local launched = noctalia.runAsync(
        { "bash", pluginDirectory .. "/plugin_lifecycle.sh", "install" },
        function(result)
            if result.exitCode ~= 0 then
                log_error("could not install the VLC integration: " .. tostring(result.stderr))
            end
        end
    )
    if not launched then
        log_error("could not start the VLC integration installer")
    end
end

local function configured_folders()
    local folders = {}
    local seen = {}
    local legacyFolders = noctalia.getConfig("folders")

    local function add_folder(path)
        if path == nil or (type(path) == "string" and path == "") then
            return
        end
        local normalized = logic.normalize_path(path)
        local identity = normalized or path
        if not seen[identity] then
            seen[identity] = true
            table.insert(folders, normalized or path)
        end
    end

    if type(legacyFolders) == "table" then
        for _, path in ipairs(legacyFolders) do
            add_folder(path)
        end
    end

    for index = 1, 10 do
        add_folder(noctalia.getConfig("folder_" .. index))
    end
    return folders
end

local function atomic_write(path, contents)
    local temporaryPath = path .. ".tmp"
    local written, writeError = noctalia.writeFile(temporaryPath, contents)
    if not written then
        return false, writeError or "temporary file write failed"
    end

    local renamed, renameError = noctalia.renameFile(temporaryPath, path)
    if not renamed then
        noctalia.removeFile(temporaryPath)
        return false, renameError or "temporary file rename failed"
    end
    return true
end

local function save_configuration(folders)
    local index, validationError, normalized = logic.index_folders(folders)
    if index == nil then
        log_error(validationError)
        return false
    end

    local encodedSuccessfully, contents = pcall(noctalia.json.encode, {
        schema_version = 2,
        folders = normalized,
    })
    if not encodedSuccessfully then
        log_error("could not encode the configured folders: " .. tostring(contents))
        return false
    end

    local directoryCreated, directoryError = noctalia.mkdirAll(dataDirectory)
    if not directoryCreated then
        log_error("could not create the configuration directory: " .. tostring(directoryError))
        return false
    end

    local written, writeError = atomic_write(configPath, contents)
    if not written then
        log_error("could not save " .. configPath .. ": " .. tostring(writeError))
        return false
    end

    foldersByName = index
    return true
end

local function load_saved_configuration()
    local contents = noctalia.readFile(configPath)
    if contents == nil then
        foldersByName = {}
        return true
    end

    local decodedSuccessfully, settings = pcall(noctalia.json.decode, contents)
    if not decodedSuccessfully or type(settings) ~= "table" or type(settings.folders) ~= "table" then
        log_error("the folder configuration is invalid JSON")
        return false
    end

    local index, validationError = logic.index_folders(settings.folders)
    if index == nil then
        log_error(validationError)
        return false
    end
    foldersByName = index
    return true
end

local function load_configuration(useSettings)
    local selectedFolders = configured_folders()
    if #selectedFolders > 0 or useSettings then
        return save_configuration(selectedFolders)
    end
    return load_saved_configuration()
end

local function read_state()
    local contents = noctalia.readFile(statePath)
    if contents == nil then
        return {}
    end

    local decodedSuccessfully, state = pcall(noctalia.json.decode, contents)
    if not decodedSuccessfully or type(state) ~= "table" then
        log_error("the state file is invalid JSON; no notification was sent")
        return nil
    end
    return state
end

local function notify_for_title(title)
    local folder = logic.folder_for_title(title, foldersByName)
    if folder == nil then
        return
    end

    local state = read_state()
    if state == nil then
        return
    end

    local chapter = logic.last_chapter(state, folder)
    if chapter ~= nil then
        noctalia.notify(noctalia.tr("notifications.lastWatchedEpisode"), chapter)
    end
end

local function is_luciole_client(client)
    return logic.is_luciole_class(client.class) or logic.is_luciole_class(client.initialClass)
end

local function refresh_clients()
    local launched = noctalia.runAsync({ "hyprctl", "-j", "clients" }, function(result)
        if result.exitCode ~= 0 then
            log_error("could not query existing Hyprland windows: " .. tostring(result.stderr))
            return
        end

        local decodedSuccessfully, clients = pcall(noctalia.json.decode, result.stdout)
        if not decodedSuccessfully or type(clients) ~= "table" then
            log_error("Hyprland returned an invalid client list")
            return
        end

        for _, client in ipairs(clients) do
            if type(client.address) == "string" then
                knownWindows[client.address] = is_luciole_client(client)
            end
        end
    end)

    if not launched then
        log_error("could not start hyprctl to query existing windows")
    end
end

local function resolve_unknown_window(address)
    if lookupsInFlight[address] then
        return
    end

    lookupsInFlight[address] = true
    local launched = noctalia.runAsync({ "hyprctl", "-j", "clients" }, function(result)
        lookupsInFlight[address] = nil
        if result.exitCode ~= 0 then
            log_error("could not classify a changed window: " .. tostring(result.stderr))
            pendingTitles[address] = nil
            return
        end

        local decodedSuccessfully, clients = pcall(noctalia.json.decode, result.stdout)
        if not decodedSuccessfully or type(clients) ~= "table" then
            log_error("Hyprland returned an invalid client list")
            pendingTitles[address] = nil
            return
        end

        local matchedClient = nil
        for _, client in ipairs(clients) do
            if client.address == address then
                matchedClient = client
                break
            end
        end
        if matchedClient == nil then
            pendingTitles[address] = nil
            return
        end

        local isLuciole = is_luciole_client(matchedClient)
        knownWindows[address] = isLuciole
        local latestTitle = pendingTitles[address]
        pendingTitles[address] = nil
        if isLuciole and latestTitle ~= nil then
            notify_for_title(latestTitle)
        end
    end)

    if not launched then
        lookupsInFlight[address] = nil
        pendingTitles[address] = nil
        log_error("could not start hyprctl to classify a changed window")
    end
end

local function handle_event(event, data)
    if event == "openwindow" then
        local opened = logic.parse_openwindow(data)
        if opened == nil then
            return
        end

        local isLuciole = logic.is_luciole_class(opened.class)
        knownWindows[opened.address] = isLuciole
        if isLuciole then
            notify_for_title(opened.title)
        end
    elseif event == "windowtitlev2" then
        local changed = logic.parse_windowtitlev2(data)
        if changed == nil then
            return
        end

        if knownWindows[changed.address] == true then
            notify_for_title(changed.title)
        elseif knownWindows[changed.address] == nil then
            pendingTitles[changed.address] = changed.title
            resolve_unknown_window(changed.address)
        end
    elseif event == "activewindow" then
        local active = logic.parse_activewindow(data)
        if active == nil then
            return
        end

        local isLuciole = logic.is_luciole_class(active.class)
        if isLuciole and activeWindowIsLuciole == false then
            notify_for_title(active.title)
        end
        activeWindowIsLuciole = isLuciole
    elseif event == "reset" then
        knownWindows = {}
        pendingTitles = {}
        lookupsInFlight = {}
        activeWindowIsLuciole = nil
        refresh_clients()
    elseif event == "error" then
        log_error(tostring(data))
    end
end

install_vlc_integration()
load_configuration(false)

if noctalia.compositor.name() ~= "hyprland" then
    log_error("Hyprland is required for Luciole folder detection")
    return
end

local subscription = noctalia.compositor.subscribe(nil, handle_event)
if subscription == nil then
    log_error("Hyprland event subscription is unavailable")
    return
end

refresh_clients()

function onConfigChanged()
    load_configuration(true)
end

function onExit(_signal, reason)
    if reason ~= "uninstall" then
        return
    end

    local helper = data_home() .. "/noctalia-media-watcher/plugin-integration/plugin_lifecycle.sh"
    local command = { "bash", helper, "uninstall" }
    if noctalia.getConfig("remove_data_on_uninstall") == true then
        table.insert(command, "--remove-data")
    end

    local launched = noctalia.runAsync(command)
    if not launched then
        log_error("could not start plugin-removal cleanup; run the installed plugin-integration/plugin_lifecycle.sh uninstall helper manually")
    end
end
