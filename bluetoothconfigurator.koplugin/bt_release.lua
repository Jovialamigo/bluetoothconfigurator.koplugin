-- Release policy kept separate from network and UI for offline testing.
local M = { directory = "bluetoothconfigurator.koplugin", limit = 2 * 1024 * 1024 }
local required = {
    "_meta.lua", "main.lua", "input_android_patched.lua", "bt_bindings.lua", "bt_navigation.lua", "bt_dialogs.lua", "bt_pages.lua",
    "bluetooth_updater.lua", "bt_release.lua", "bt_http.lua", "bt_onyx.lua",
}

local function parts(v)
    if type(v) ~= "string" then return end
    local x, y, z = v:match("^v?(%d+)%.(%d+)%.(%d+)$")
    if x and #v <= 22 then return { tonumber(x), tonumber(y), tonumber(z) } end
end

function M.newer(tag, installed)
    local a, b = parts(tag), parts(installed)
    if not a or not b then return nil end
    for i = 1, 3 do
        if a[i] ~= b[i] then return a[i] > b[i] end
    end
    return false
end

function M.describe(release, installed, repo)
    if type(release) ~= "table" or release.prerelease or release.draft then return nil, "Invalid release" end
    local tag = release.tag_name
    local newer = M.newer(tag, installed)
    if newer == nil then return nil, "Invalid version" end
    local version = tag:gsub("^v", "")
    if not newer then return { version = version } end
    local name = M.directory .. "-v" .. version .. ".zip"
    local url = "https://github.com/" .. repo .. "/releases/download/" .. tag .. "/" .. name
    local match
    for _, asset in ipairs(release.assets or {}) do
        if asset.name == name then
            if match then return nil, "Duplicate release ZIP" end
            match = asset
        end
    end
    if not match or match.browser_download_url ~= url then return nil, "Missing release ZIP" end
    local digest = type(match.digest) == "string" and match.digest:match("^sha256:(%x+)$")
    if not digest or #digest ~= 64 then return nil, "Missing SHA-256 digest" end
    local notes = type(release.body) == "string" and release.body or ""
    if #notes > 1400 then notes = notes:sub(1, 1400):gsub("[\192-\255][\128-\191]*$", "") .. "…" end
    return { version = version, url = url, digest = digest:lower(), notes = notes }
end

function M.verify(bytes, digest)
    return type(bytes) == "string" and #bytes > 0 and #bytes <= M.limit
        and require("ffi/sha2").sha256(bytes) == digest
end

-- Read regular files into a bounded buffer. Never execute downloaded metadata,
-- follow paths supplied by the ZIP, or let the archive create links on disk.
function M.readArchive(archive, expected)
    local files, prefix, total, count = {}, M.directory .. "/", 0, 0
    for entry in archive:iterate() do
        local name = entry.path:sub(#prefix + 1)
        local size = tonumber(entry.size)
        count = count + 1
        if count > 64 or entry.path:sub(1, #prefix) ~= prefix or entry.mode ~= "file"
            or not name:match("^[%w_%-]+%.lua$") or files[name]
            or not size or size < 1 or total + size > 4 * M.limit then
            return nil, "Invalid ZIP entry"
        end
        local bytes = archive:extractToMemory(entry.index)
        if not bytes or #bytes ~= size or bytes:byte() == 27 or not loadstring(bytes, "@" .. name) then
            return nil, "Invalid Lua source"
        end
        total = total + size
        files[name] = bytes
    end
    if archive.err then return nil, "Damaged ZIP" end
    for _, name in ipairs(required) do
        if not files[name] then return nil, "Missing " .. name end
    end
    if files["_meta.lua"]:match('%s+version%s*=%s*"([%d%.]+)"') ~= expected then
        return nil, "Version mismatch"
    end
    return files
end

-- KOReader discovers plugins by main.lua. Keep that entry point available
-- during the entire update, even on storage without directory exchange.
local function copy(from, to)
    local f = io.open(from, "rb")
    if not f then return false end
    local bytes = f:read("*a")
    f:close()
    return bytes and M.write(to, bytes)
end

function M.write(path, bytes)
    local f = io.open(path, "wb")
    if not f then return false end
    local ok = f:write(bytes)
    return f:close() and ok
end

-- Re-running rollback after a second interruption is safe. The old main
-- goes back last. Nothing is imported from the partly updated directory.
function M.restore(folder, backup, added, lfs)
    local temp = folder .. "/.bt-restore"
    local function restore(name)
        return copy(backup .. "/" .. name, temp) and os.rename(temp, folder .. "/" .. name)
    end
    for name in lfs.dir(backup) do
        if name:match("%.lua$") and name ~= "main.lua" and not restore(name) then return false end
    end
    for name in added:gmatch("[^/]+") do
        local path = folder .. "/" .. name
        if lfs.attributes(path) and not os.remove(path) then return false end
    end
    return restore("main.lua")
end

-- The temporary entry point uses only the saved version of this module.
-- Paths are quoted as Lua literals. No downloaded text is interpolated.
local recovery = [[
local folder, backup, added = %q, %q, %q
local release = dofile(backup .. "/bt_release.lua")
assert(release.restore(folder, backup, added, require("libs/libkoreader-lfs")),
    "Could not restore Bluetooth Configurator from " .. backup)
return dofile(folder .. "/main.lua")
]]

function M.replace(folder, stage, backup, files, lfs)
    local old, added = {}, {}
    local snapshot = stage .. "/previous"
    if not lfs.mkdir(snapshot) then return nil, "Cannot stage backup" end
    for name in lfs.dir(folder) do
        if name:match("%.lua$") then
            local path = folder .. "/" .. name
            if lfs.attributes(path, "mode") ~= "file" or not copy(path, snapshot .. "/" .. name) then
                return nil, "Cannot back up " .. name
            end
            old[name] = true
        end
    end
    for _, name in ipairs(required) do
        if not old[name] then return nil, "Incomplete installation: " .. name end
    end
    for name in pairs(files) do
        if not old[name] then added[#added + 1] = name end
    end
    local extra = table.concat(added, "/")
    local guard = stage .. "/recovery"
    if not M.write(guard, recovery:format(folder, backup, extra))
        or lfs.attributes(backup) or not os.rename(snapshot, backup) then
        return nil, "Cannot prepare recovery"
    end
    if not os.rename(guard, folder .. "/main.lua") then return nil, "Cannot install recovery entry point" end

    local function rollback()
        if M.restore(folder, backup, extra, lfs) then return nil, "Install failed. Previous version restored" end
        return nil, "Recovery pending. Restart KOReader or restore from " .. backup
    end
    for name in pairs(files) do
        if name ~= "main.lua" and not os.rename(stage .. "/" .. name, folder .. "/" .. name) then
            return rollback()
        end
    end
    if not os.rename(stage .. "/main.lua", folder .. "/main.lua") then return rollback() end
    return true
end

return M
