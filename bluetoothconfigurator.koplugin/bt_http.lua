-- Called only in the worker. Use KOReader's bundled CA store and LuaSec,
-- including on redirects to GitHub's release asset storage.
local M = {}
local hosts = {
    ["api.github.com"] = true, ["github.com"] = true,
    ["release-assets.githubusercontent.com"] = true,
    ["objects.githubusercontent.com"] = true,
}

local function create()
    local conn = require("ssl.https").tcp{
        verify = "peer", cafile = "data/ca-bundle.crt", protocol = "any",
        options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1", "no_tlsv1_1" },
    }()
    local connect = conn.connect
    function conn:close() return self.sock:close() end
    function conn:connect(host, port)
        if not hosts[host] or tonumber(port) ~= 443 then return nil, "Unexpected host" end
        local ok, err = connect(self, host, port)
        if not ok then return nil, err end
        local cert = self.sock:getpeercertificate()
        local extensions = cert and cert:extensions()
        local names = extensions and extensions["2.5.29.17"]
        local wildcard = host:match("^[^.]+(%.[^.]+%..+)$")
        for _, name in ipairs(names and names.dNSName or {}) do
            if name:lower() == host or (wildcard and name:lower() == "*" .. wildcard) then return 1 end
        end
        self:close()
        return nil, "Certificate hostname mismatch"
    end
    return conn
end

function M.get(url, limit, version)
    local http = require("socket.http")
    if http.PROXY then return nil, "Proxy not supported" end
    require("ssl.https").TIMEOUT = 12
    local chunks, total = {}, 0
    local ok, status = http.request{
        url = url, method = "GET", create = create, maxredirects = 3,
        headers = { ["User-Agent"] = "KOReader-BluetoothConfigurator/" .. version, connection = "close" },
        sink = function(chunk)
            if chunk then
                total = total + #chunk
                if total > limit then return nil, "Response too large" end
                chunks[#chunks + 1] = chunk
            end
            return 1
        end,
    }
    if ok and status == 200 then return table.concat(chunks) end
    return nil, type(status) == "number" and "HTTP " .. status or "Connection failed"
end
return M
