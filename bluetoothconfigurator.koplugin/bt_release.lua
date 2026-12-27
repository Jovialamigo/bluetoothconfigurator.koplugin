-- Release policy kept separate from network and UI for offline testing.
local M = { directory = "bluetoothconfigurator.koplugin", limit = 2 * 1024 * 1024 }
local required = {
    "_meta.lua", "main.lua", "input_android_patched.lua", "bt_bindings.lua",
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

-- Only two same-filesystem renames touch the active installation. Keep the
-- previous version outside the plugin search path for manual recovery.
function M.replace(folder, stage, backup, rename)
    rename = rename or os.rename
    if not rename(folder, backup) then return nil, "Cannot back up the current plugin" end
    if rename(stage, folder) then return true end
    if rename(backup, folder) then return nil, "Install failed. Previous version restored" end
    return nil, "Restore the previous plugin from " .. backup
end

return M
