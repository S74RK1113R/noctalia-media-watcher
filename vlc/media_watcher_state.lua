local M = {}

local function normalize_path(path)
    if type(path) ~= "string" or path == "" or path:sub(1, 1) ~= "/" then
        return nil
    end

    local parts = {}
    for part in path:gmatch("[^/]+") do
        if part == ".." then
            if #parts > 0 then
                table.remove(parts)
            end
        elseif part ~= "." then
            table.insert(parts, part)
        end
    end
    return "/" .. table.concat(parts, "/")
end

local function decode_uri_path(path)
    local position = 1
    while true do
        local percent = path:find("%%", position)
        if not percent then
            break
        end
        local digits = path:sub(percent + 1, percent + 2)
        if not digits:match("^%x%x$") then
            return nil, "invalid percent escape in file URI"
        end
        position = percent + 3
    end

    local decoded = path:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
    end)
    if decoded:find("%z") then
        return nil, "file URI contains a NUL byte"
    end
    return decoded
end

function M.uri_to_path(uri)
    if type(uri) ~= "string" then
        return nil, "media URI is not a string"
    end

    local host, encodedPath = uri:match("^file://([^/]*)(/.*)$")
    if not encodedPath then
        return nil, "only local file URIs are supported"
    end
    if host ~= "" and host:lower() ~= "localhost" then
        return nil, "remote file URIs are not supported"
    end
    if encodedPath:find("[?#]") then
        return nil, "file URI contains an unsupported query or fragment"
    end

    local decoded, decodeError = decode_uri_path(encodedPath)
    if not decoded then
        return nil, decodeError
    end
    local normalized = normalize_path(decoded)
    if not normalized then
        return nil, "file URI does not contain an absolute path"
    end
    return normalized
end

function M.is_within_folder(mediaPath, folderPath)
    local media = normalize_path(mediaPath)
    local folder = normalize_path(folderPath)
    if not media or not folder or media == folder then
        return false
    end

    local prefix = folder == "/" and "/" or folder .. "/"
    return media:sub(1, #prefix) == prefix
end

function M.normalize_folders(folders)
    if type(folders) ~= "table" then
        return nil, "configured folders must be a list"
    end

    local normalized = {}
    local names = {}
    for _, folderPath in ipairs(folders) do
        local folder = normalize_path(folderPath)
        if not folder then
            return nil, "configured folder paths must be absolute"
        end
        if folder == "/" then
            return nil, "the filesystem root cannot be a series folder"
        end

        local name = folder:match("([^/]+)$")
        if names[name] then
            return nil, "configured folders must have unique final names: " .. name
        end
        names[name] = true
        table.insert(normalized, folder)
    end
    return normalized
end

function M.record_path(history, mediaPath, folders)
    if type(history) ~= "table" then
        return nil, "state must be a table"
    end
    local normalizedFolders, foldersError = M.normalize_folders(folders)
    if not normalizedFolders then
        return nil, foldersError
    end

    local normalizedMediaPath = normalize_path(mediaPath)
    if not normalizedMediaPath then
        return nil, "media path must be absolute"
    end

    local matchedFolder = nil
    for _, folderPath in ipairs(normalizedFolders) do
        if M.is_within_folder(normalizedMediaPath, folderPath) then
            if matchedFolder == nil or #folderPath > #matchedFolder then
                matchedFolder = folderPath
            end
        end
    end
    if matchedFolder == nil then
        return nil, "media file is outside configured series folders"
    end

    local filename = normalizedMediaPath:match("([^/]+)$")
    if not filename or filename == "" then
        return nil, "media path does not identify a file"
    end

    history[matchedFolder] = { last_chapter = filename }
    return history, matchedFolder, filename
end

function M.record_uri(history, uri, folders)
    if type(history) ~= "table" then
        return nil, "state must be a table"
    end
    local mediaPath, uriError = M.uri_to_path(uri)
    if not mediaPath then
        return nil, uriError
    end
    return M.record_path(history, mediaPath, folders)
end

return M
