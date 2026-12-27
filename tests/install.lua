-- Real file writes and renames. Only the small LuaFileSystem interface is
-- stubbed, so the suite can run with standalone LuaJIT on macOS and Linux.
local ffi = require("ffi")
local release = require("bt_release")
ffi.cdef[[ int mkdir(const char *path, unsigned int mode); int rmdir(const char *path); ]]

local function read(path)
    local f = io.open(path, "rb")
    if not f then return end
    local bytes = f:read("*a")
    f:close()
    return bytes
end

local function simulate(interrupt, fail, interrupt_restore)
    local root = os.tmpname()
    assert(os.remove(root))
    local folder, backup, stage = root .. "/active", root .. "/backup", root .. "/stage"
    local old, new = {}, {}
    local names = {"main.lua", "_meta.lua", "bt_release.lua", "bt_bindings.lua", "bt_navigation.lua", "bt_dialogs.lua", "bt_pages.lua", "bt_http.lua",
        "bt_onyx.lua", "input_android_patched.lua", "bluetooth_updater.lua", "extra.lua"}
    local lfs = {}
    function lfs.mkdir(path) return ffi.C.mkdir(path, 448) == 0 end
    function lfs.attributes(path)
        if read(path) then return "file" end
    end
    function lfs.dir(path)
        local i = 0
        return function()
            repeat i = i + 1 until not names[i] or read(path .. "/" .. names[i])
            return names[i]
        end
    end
    assert(lfs.mkdir(root) and lfs.mkdir(folder) and lfs.mkdir(stage))
    for _, name in ipairs(names) do
        if name ~= "extra.lua" then
            old[name] = name == "bt_release.lua" and assert(read(release.directory .. "/" .. name)) or 'return "old"'
            assert(release.write(folder .. "/" .. name, old[name]))
        end
        new[name] = 'return "new"'
        assert(release.write(stage .. "/" .. name, new[name]))
    end
    local entry = folder .. "/main.lua"
    local function verify(expected)
        assert(dofile(entry) == (expected == old and "old" or "new"))
        for _, name in ipairs(names) do assert(read(folder .. "/" .. name) == expected[name], name) end
    end
    local previous_lfs = package.loaded["libs/libkoreader-lfs"]
    local fs = setmetatable({}, { __index = os })
    local loader = assert(loadfile(release.directory .. "/bt_release.lua"))
    local installer = setfenv(loader, setmetatable({ os = fs }, { __index = _G }))()
    package.loaded["libs/libkoreader-lfs"] = lfs
    local n = 0
    local stop = {}
    fs.rename = function(from, to)
        n = n + 1
        if n == fail then return nil, "simulated write error" end
        local ok, err = os.rename(from, to)
        assert(read(entry), "entry point disappeared")
        if n == interrupt or n == interrupt_restore then error(stop) end
        return ok, err
    end
    local ok, result = pcall(installer.replace, folder, stage, backup, new, lfs)
    local success, err = pcall(function()
        if interrupt or interrupt_restore then
            assert(not ok and result == stop)
        elseif fail then
            assert(ok and not result)
        else
            assert(ok and result)
        end
        verify((not fail and (not interrupt or interrupt == #names + 2)) and new or old)
        if read(backup .. "/main.lua") then
            for name, bytes in pairs(old) do assert(read(backup .. "/" .. name) == bytes) end
        end
    end)
    package.loaded["libs/libkoreader-lfs"] = previous_lfs
    for _, dir in ipairs{folder, backup, stage .. "/previous", stage} do
        for _, name in ipairs(names) do os.remove(dir .. "/" .. name) end
        os.remove(dir .. "/recovery")
        os.remove(dir .. "/.bt-restore")
        ffi.C.rmdir(dir)
    end
    assert(ffi.C.rmdir(root) == 0)
    assert(success, err)
    return n
end

return function(test)
    test("a complete update keeps the old plugin in a separate backup", function()
        assert(simulate() > 2)
    end)
    test("every interrupted rename leaves a bootable entry point", function()
        for i = 1, simulate() do simulate(i) end
    end)
    test("failed renames restore the original files, including after interrupted rollback", function()
        local count = simulate()
        for i = 1, count do simulate(nil, i) end
        simulate(nil, count, count + 2)
    end)
end
