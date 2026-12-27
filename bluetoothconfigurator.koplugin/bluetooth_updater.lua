local UI = require("ui/uimanager")
local Info = require("ui/widget/infomessage")
local Device = require("device")
local Storage = require("datastorage")
local Release = require("bt_release")
local json = require("dkjson")
local lfs = require("libs/libkoreader-lfs")
local dir = assert(debug.getinfo(1, "S").source:match("^@(.+)/[^/]+$")):gsub("/+", "/")
local meta = dofile(dir .. "/_meta.lua")
local Updater = { repository = meta.update_repo }
local version = meta.version
local cache = Storage:getSettingsDir() .. "/bluetoothconfigurator_cache"
local last_check, notified, busy, pending

function Updater.getInstalledVersion() return version end

local function message(text)
    UI:show(Info:new{ text = text, timeout = 4 })
end

local function progress(text)
    local widget
    widget = Info:new{
        text = text, timeout = 3,
        dismiss_callback = function() widget = nil end,
    }
    UI:show(widget)
    return function()
        if widget then UI:close(widget) end
    end
end

-- Transfer only a small result envelope. Downloaded archives never go through
-- the pipe, so a child cannot fill it while the parent waits for completion.
local function worker(work, complete)
    local util = require("ffi/util")
    local pid, fd = util.runInSubProcess(function(_, out)
        local ok, result = pcall(work)
        local data = ok and result and json.encode(result)
        if not data or #data > 3500 then data = '{"error":"Update request failed"}' end
        util.writeToFD(out, data, true)
    end, true)
    if not pid then return complete({ error = "Cannot start update worker" }) end
    local deadline, expired = os.time() + 40, false
    local function poll()
        if util.isSubProcessDone(pid) then
            local raw = util.readAllFromFD(fd)
            local result = raw and json.decode(raw)
            if expired then return complete({ error = "Update request timed out" }) end
            return complete(result or { error = "Update worker failed" })
        end
        if not expired and os.time() >= deadline then
            expired = true
            util.terminateSubProcess(pid)
        end
        UI:scheduleIn(0.2, poll)
    end
    UI:scheduleIn(0.1, poll)
end

local function query()
    local get = require("bt_http").get
    local endpoint = "https://api.github.com/repos/" .. Updater.repository .. "/releases"
    local raw, err = get(endpoint .. "/latest", Release.limit, version)
    if err == "HTTP 404" then
        -- A new fork can have no stable releases yet.
        local list = get(endpoint .. "?per_page=1", Release.limit, version)
        if list and list:match("^%s*%[%s*%]%s*$") then return { empty = true } end
    end
    if not raw then return { error = err } end
    local release = json.decode(raw)
    local result, reason = Release.describe(release, version, Updater.repository)
    return result or { error = reason }
end

local function download(update, path)
    local bytes, err = require("bt_http").get(update.url, Release.limit, version)
    if not bytes then return { error = err } end
    if not Release.verify(bytes, update.digest) then return { error = "SHA-256 mismatch" } end
    if not Release.write(path, bytes) then return { error = "Could not save ZIP" } end
    return { saved = true }
end

local function install(update, path)
    local f = io.open(path, "rb")
    if not f then return nil, "Missing ZIP" end
    local bytes = f:read(Release.limit + 1)
    f:close()
    if not Release.verify(bytes, update.digest) then return nil, "SHA-256 mismatch" end
    local archive = require("ffi/archiver").Reader:new()
    if not archive:open(path) then archive:close(); return nil, "Cannot open ZIP" end
    local ok, files, err = pcall(Release.readArchive, archive, update.version)
    archive:close()
    if not ok or not files then return nil, err or "Invalid ZIP" end
    local stage = cache .. "/stage-" .. os.time()
    local backup = cache .. "/backup-" .. version
    if lfs.attributes(backup) then backup = backup .. "-" .. os.time() end
    if not lfs.mkdir(stage) then return nil, "Cannot create staging directory" end
    local function clean()
        for name in pairs(files) do os.remove(stage .. "/" .. name) end
        os.remove(stage .. "/recovery")
        local snapshot = stage .. "/previous"
        if lfs.attributes(snapshot, "mode") == "directory" then
            for name in lfs.dir(snapshot) do
                if name:match("%.lua$") then os.remove(snapshot .. "/" .. name) end
            end
            lfs.rmdir(snapshot)
        end
        lfs.rmdir(stage)
    end
    for name, content in pairs(files) do
        if not Release.write(stage .. "/" .. name, content) then
            clean()
            return nil, "Cannot write plugin files"
        end
    end
    local installed, reason = Release.replace(dir, stage, backup, files, lfs)
    clean()
    return installed, reason
end

local function updateNow(update)
    if busy or pending then return end
    if not lfs.attributes(cache) and not lfs.mkdir(cache) then return message("Cannot create update cache.") end
    local path = cache .. "/download-" .. os.time() .. ".zip"
    if lfs.attributes(path) then return message("Download already in progress.") end
    busy = true
    local finish = progress("Downloading Bluetooth Configurator…")
    worker(function() return download(update, path) end, function(result)
        busy = false
        finish()
        local ok, installed, err
        if result.saved then ok, installed, err = pcall(install, update, path) end
        os.remove(path)
        if not ok or not installed then return message(result.error or err or "Installation failed.") end
        pending = update.version
        if Device:canRestart() then
            message("Update installed. Restarting KOReader…")
            UI:scheduleIn(1, function() UI:restartKOReader() end)
        else
            message("Installed v" .. pending .. ". Exit and reopen KOReader to activate it.")
        end
    end)
end

local function offer(update)
    local viewer
    viewer = require("ui/widget/textviewer"):new{
        title = "Bluetooth Configurator update",
        text = "Installed: v" .. version .. "\nLatest: v" .. update.version .. "\n\n" .. update.notes,
        add_default_buttons = false,
        buttons_table = {{
            { text = "Close", callback = function() UI:close(viewer) end },
            { text = Device:canRestart() and "Update and restart" or "Install update", callback = function()
                UI:close(viewer)
                updateNow(update)
            end },
        }},
    }
    UI:show(viewer)
end

local function check(background, notify)
    if busy then
        if not background then message("An update request is in progress.") end
        return
    end
    if pending then
        if not background then message("Restart KOReader to activate v" .. pending .. ".") end
        return
    end
    busy, last_check = true, os.time()
    local finish = not background and progress("Checking for updates…")
    worker(query, function(result)
        busy = false
        if finish then finish() end
        if background then
            if result.url and notified ~= result.version and not G_reader_settings:isFalse("bt_configurator_auto_update") then
                notified = result.version
                notify(result.version)
            end
        elseif result.error then
            message("Could not check for updates. " .. result.error)
        elseif result.empty then
            message("Installed: v" .. version .. ". No releases published for this fork yet.")
        elseif result.url then
            offer(result)
        elseif result.version == version then
            message("Bluetooth Configurator is up to date.\n\nVersion: v" .. version)
        else
            message("Installed v" .. version .. " is newer than v" .. result.version .. ".")
        end
    end)
end

function Updater.checkBackground(notify)
    if last_check and os.time() - last_check < 3600 then return end
    if require("ui/network/manager"):isWifiOn() then check(true, notify) end
end

function Updater.check()
    require("ui/network/manager"):runWhenOnline(function() check(false) end)
end
return Updater
