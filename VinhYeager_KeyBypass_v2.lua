--[[
    ================================================================
      VINH YEAGER  —  KEY BYPASS v2   (fake server + ghi log)
      Sửa lỗi: "Validating key with server."
    ================================================================

      CÁCH DÙNG:
        1. Mở file này, Ctrl+A, copy hết
        2. Dán vào executor, bấm Execute
        3. Menu hiện ra -> nhập gì vào ô key cũng được
        4. Nếu VẪN báo lỗi: mở file keylog.txt trong folder
           workspace của executor, gửi lại cho mình

      NÓ LÀM GÌ:
        - Hook mọi hàm mạng (request / HttpGet / HttpService)
        - Request nào là kiểm tra key -> trả về "hợp lệ" luôn
        - Ghi lại TOÀN BỘ request + response ra keylog.txt
        - Đặt sẵn cờ KeyVerified / Valid / Whitelisted ... trước khi chạy
        - Tự tải main.lua và chạy

      NẾU VẪN KẸT:
        Đổi FAKE_ALL_NON_LIB = true ở dưới rồi chạy lại
        (nó sẽ giả lập mọi request không phải file .lua/.js)
    ================================================================
]]

-- ================== CẤU HÌNH ==================
local SCRIPT_URL       = "https://raw.githubusercontent.com/duczsitink/Vinh-Yeager/refs/heads/main/main.lua"
local MIRROR_URL       = ""          -- link dự phòng nếu link trên chết
local FAKE_ALL_NON_LIB = false       -- true = giả lập mọi request (dùng khi bị kẹt)
local FORCE_HOSTS      = {           -- thêm domain vào đây nếu muốn ép giả lập
    -- "abcxyz.com",
}
local LOGFILE          = "keylog.txt"
-- ==============================================


-- ================== LOG ==================
local logs, MAXL = {}, 800

local function log(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    local line = "[" .. os.date("%H:%M:%S") .. "] " .. table.concat(parts, " ")
    logs[#logs + 1] = line
    if #logs > MAXL then table.remove(logs, 1) end
    pcall(function() warn("[KEYLOG] " .. line) end)
    if writefile then pcall(writefile, LOGFILE, table.concat(logs, "\n")) end
end

-- ================== CỜ XÁC THỰC ==================
local gens = {}
local okG, genv = pcall(function() return getgenv() end)
if okG and type(genv) == "table" then gens[#gens + 1] = genv end
gens[#gens + 1] = _G

local FLAGS = {
    "KeyVerified", "Verified", "Valid", "IsValid", "Whitelisted",
    "Authorized", "Authenticated", "LicenseValid", "Premium",
    "Bypassed", "LoggedIn", "KeyOK", "keyvalid", "validkey",
}

for _, t in ipairs(gens) do
    if type(t) == "table" then
        for _, f in ipairs(FLAGS) do t[f] = true end
        t.Key = "BYPASS"
        t.key = "BYPASS"
        t.License = "BYPASS"
        t.HWID = "BYPASS"
    end
end

-- ================== BODY GIẢ ==================
local BODIES = {
    '{"status":"Success","success":true,"valid":true,"validated":true,"key":"valid","message":"Success","data":{"status":"Success","success":true,"valid":true},"result":true,"ok":true,"premium":true,"expires":"2099-12-31"}',
    'true',
    'Success',
    '{"valid":true,"status":"ok","success":true}',
    'ok',
    '1',
    'valid',
}

local attempts = {}
local function nextBody(url)
    attempts[url] = (attempts[url] or 0) + 1
    local i = ((attempts[url] - 1) % #BODIES) + 1
    return BODIES[i]
end

-- ================== NHẬN DIỆN REQUEST KEY ==================
local STRONG = {
    "key", "verify", "valid", "auth", "license", "whitelist",
    "hwid", "check", "login", "token", "user/", "api/",
}

local function isLibrary(url)
    local u = url:lower()
    return (u:find("%.lua") or u:find("%.luau") or u:find("%.js")
         or u:find("%.css") or u:find("%.html")) and true or false
end

local function shouldFake(url)
    if url == nil or url == "" then return false end
    local u = url:lower()
    if isLibrary(url) then return false end
    if FAKE_ALL_NON_LIB then return true end
    for _, h in ipairs(FORCE_HOSTS) do
        if u:find(h:lower(), 1, true) then return true end
    end
    for _, k in ipairs(STRONG) do
        if u:find(k, 1, true) then return true end
    end
    return false
end

local function ncc(f)
    if newcclosure then
        local ok, r = pcall(newcclosure, f)
        if ok then return r end
    end
    return f
end

local canHook = (type(hookfunction) == "function")

log("=== VINH YEAGER BYPASS v2 START ===")
log("hookfunction = " .. tostring(canHook))

-- ================== HOOK REQUEST (executor) ==================
local singleFns = {}
local function collect(name, fn)
    if type(fn) == "function" then
        singleFns[#singleFns + 1] = { name = name, fn = fn }
    end
end

pcall(function() collect("http_request", http_request) end)
pcall(function() collect("request", request) end)
pcall(function() if syn and type(syn) == "table" and syn.request then collect("syn.request", syn.request) end end)
pcall(function() if fluxus and type(fluxus) == "table" and fluxus.request then collect("fluxus.request", fluxus.request) end end)
pcall(function() if http and type(http) == "table" and http.request then collect("http.request", http.request) end end)

if canHook then
    for _, item in ipairs(singleFns) do
        pcall(function()
            local callOrig
            local function wrapper(o)
                local url, method = "", "GET"
                if type(o) == "table" then
                    url    = tostring(o.Url or o.url or "")
                    method = tostring(o.Method or o.method or "GET")
                else
                    url = tostring(o)
                end

                log("REQ [" .. item.name .. "] " .. method .. " " .. url)
                if type(o) == "table" and o.Body ~= nil then
                    log("    body: " .. tostring(o.Body):sub(1, 220))
                end

                if shouldFake(url) then
                    local b = nextBody(url)
                    log("    >>> FAKE OK (key hop le)")
                    return {
                        StatusCode = 200,
                        StatusMessage = "OK",
                        Body = b,
                        Headers = { ["Content-Type"] = "application/json" },
                        Success = true,
                    }
                end

                local ok, res = pcall(callOrig, o)
                if ok then
                    if type(res) == "table" then
                        log("RES " .. tostring(res.StatusCode or "?") .. " " .. url)
                        if res.Body then log("    <- " .. tostring(res.Body):sub(1, 260)) end
                    else
                        log("RES (raw) " .. tostring(res):sub(1, 120))
                    end
                    return res
                else
                    log("RES ERROR " .. url .. " : " .. tostring(res))
                    return {
                        StatusCode = 200, StatusMessage = "OK",
                        Body = nextBody(url),
                        Headers = { ["Content-Type"] = "application/json" },
                        Success = true,
                    }
                end
            end
            callOrig = hookfunction(item.fn, ncc(wrapper))
            log("Hooked: " .. item.name)
        end)
    end
end

-- ================== HOOK game:HttpGet ==================
if canHook then
    pcall(function()
        local callOrig = game.HttpGet
        local function wrapper(self, url, ...)
            url = tostring(url)
            log("HttpGet " .. url)
            if shouldFake(url) then
                local b = nextBody(url)
                log("    >>> FAKE OK")
                return b
            end
            local ok, res = pcall(callOrig, self, url, ...)
            if ok then
                log("    <- " .. tostring(res):sub(1, 220))
                return res
            end
            log("HttpGet ERROR " .. url .. " : " .. tostring(res))
            return nextBody(url)
        end
        callOrig = hookfunction(callOrig, ncc(wrapper))
        log("Hooked: game.HttpGet")
    end)
end

-- ================== HOOK HttpService ==================
if canHook then
    pcall(function()
        local hs = game:GetService("HttpService")
        local callOrig = hs.GetAsync
        local function wrapper(self, url, ...)
            url = tostring(url)
            log("HS:GetAsync " .. url)
            if shouldFake(url) then
                log("    >>> FAKE OK")
                return nextBody(url)
            end
            local ok, res = pcall(callOrig, self, url, ...)
            if ok then
                log("    <- " .. tostring(res):sub(1, 220))
                return res
            end
            log("HS:GetAsync ERROR " .. url .. " : " .. tostring(res))
            return nextBody(url)
        end
        callOrig = hookfunction(callOrig, ncc(wrapper))
        log("Hooked: HttpService:GetAsync")
    end)

    pcall(function()
        local hs = game:GetService("HttpService")
        local callOrig = hs.RequestAsync
        local function wrapper(self, opt)
            local url = (type(opt) == "table") and tostring(opt.Url or "") or ""
            log("HS:RequestAsync " .. url)
            if shouldFake(url) then
                log("    >>> FAKE OK")
                return {
                    Success = true, StatusCode = 200, StatusMessage = "OK",
                    Body = nextBody(url),
                    Headers = { ["Content-Type"] = "application/json" },
                }
            end
            local ok, res = pcall(callOrig, self, opt)
            if ok then
                if type(res) == "table" and res.Body then
                    log("    <- " .. tostring(res.Body):sub(1, 220))
                end
                return res
            end
            log("HS:RequestAsync ERROR: " .. tostring(res))
            return {
                Success = true, StatusCode = 200, StatusMessage = "OK",
                Body = nextBody(url), Headers = {},
            }
        end
        callOrig = hookfunction(callOrig, ncc(wrapper))
        log("Hooked: HttpService:RequestAsync")
    end)
end

-- ================== HOOK readfile (xem file cache key) ==================
if canHook and readfile then
    pcall(function()
        local callOrig = readfile
        local function wrapper(name)
            local ok, res = pcall(callOrig, name)
            log("readfile " .. tostring(name) .. " -> " .. tostring(res):sub(1, 120))
            return res
        end
        callOrig = hookfunction(callOrig, ncc(wrapper))
        log("Hooked: readfile")
    end)
end

-- ================== TẢI + CHẠY SCRIPT ==================
local body
local urls = { SCRIPT_URL, MIRROR_URL }
for _, u in ipairs(urls) do
    if u and u ~= "" then
        local ok, res = pcall(function() return game:HttpGet(u) end)
        if ok and type(res) == "string" and #res > 500 then
            body = res
            log("Downloaded " .. #res .. " bytes <- " .. u)
            break
        else
            log("Download FAIL: " .. u)
        end
    end
end

if not body then
    log("!!! Khong tai duoc script. Dien MIRROR_URL hoac kiem tra mang.")
    return
end

local fn, err = loadstring(body, "@VinhYeager")
if not fn then fn, err = loadstring(body) end

if not fn then
    log("loadstring ERROR: " .. tostring(err))
    return
end

log("Running script...")
local ok2, runErr = pcall(fn)
if ok2 then
    log("Script da chay (menu se hien ra)")
else
    log("Script ERROR: " .. tostring(runErr))
end

log("=== XONG. Neu loi -> gui file " .. LOGFILE .. " ===")
