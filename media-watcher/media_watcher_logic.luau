local M = {}

local function trim(value)
    return (value:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.normalize_path(path)
    if type(path) ~= "string" or path == "" or path:sub(1, 1) ~= "/" then
        return nil, "folder paths must be absolute"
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

    if #parts == 0 then
        return "/", nil
    end
    return "/" .. table.concat(parts, "/"), nil
end

function M.basename(path)
    local normalized = M.normalize_path(path)
    if not normalized or normalized == "/" then
        return nil
    end
    return normalized:match("([^/]+)$")
end

function M.index_folders(folders)
    if type(folders) ~= "table" then
        return nil, "folders must be a list"
    end

    local by_name = {}
    local normalized = {}
    for _, path in ipairs(folders) do
        local clean, err = M.normalize_path(path)
        if not clean then
            return nil, err
        end
        if clean == "/" then
            return nil, "the filesystem root cannot be a series folder"
        end

        local name = M.basename(clean)
        if by_name[name] then
            return nil, "configured folders must have unique final names: " .. name
        end
        by_name[name] = clean
        table.insert(normalized, clean)
    end

    return by_name, nil, normalized
end

function M.parse_openwindow(data)
    if type(data) ~= "string" then
        return nil
    end
    local address, workspace, class, title = data:match("^([^,]+),([^,]+),([^,]+),(.*)$")
    if not address then
        return nil
    end
    return { address = address, workspace = workspace, class = class, title = title }
end

function M.parse_windowtitlev2(data)
    if type(data) ~= "string" then
        return nil
    end
    local address, title = data:match("^([^,]+),(.+)$")
    if not address then
        return nil
    end
    return { address = address, title = title }
end

function M.parse_activewindow(data)
    if type(data) ~= "string" then
        return nil
    end
    local class, title = data:match("^([^,]+),(.*)$")
    if not class then
        return nil
    end
    return { class = class, title = title }
end

function M.is_luciole_class(class)
    return type(class) == "string" and class:lower():find("luciole", 1, true) ~= nil
end

function M.folder_for_title(title, folders_by_name)
    if type(title) ~= "string" or type(folders_by_name) ~= "table" then
        return nil
    end

    local clean_title = trim(title)
    local suffix = " - Luciole"
    if clean_title:sub(-#suffix):lower() == suffix:lower() then
        clean_title = trim(clean_title:sub(1, -#suffix - 1))
    end
    return folders_by_name[clean_title]
end

function M.last_chapter(state, folder)
    if type(state) ~= "table" then
        return nil
    end
    local record = state[folder]
    if type(record) ~= "table" or type(record.last_chapter) ~= "string" or record.last_chapter == "" then
        return nil
    end
    return record.last_chapter
end

return M
