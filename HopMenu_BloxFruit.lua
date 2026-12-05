--[[
    ██  HOP MENU v6  •  BLOX FRUIT  ██

    Dòng 1 : Hop Server Ít Người        (tiêu đề, kéo được)
    Dòng 2 : Auto Hop Server Ít Người   (bật / tắt)
    Dòng 3 : List Server Ít Người       (xem + bấm để vào)
    Dòng 4 : Server Discord của tôi     (copy link)

    ► Tự dùng đúng sea đang chơi (game.PlaceId), không cần đổi tay.
    ► Tự chạy lại menu sau mỗi lần hop (không cần link GitHub).
]]

local __SOURCE = [====[
local Players          = game:GetService("Players")
local TeleportService  = game:GetService("TeleportService")
local HttpService      = game:GetService("HttpService")

if not game:IsLoaded() then game.Loaded:Wait() end
local LP = Players.LocalPlayer
while not LP do task.wait(0.2) LP = Players.LocalPlayer end

-- ================== CONFIG ==================
local CONFIG = {
    StopPlayers = 3,                                  -- server <= 3 người thì auto hop DỪNG
    MaxPages    = 8,                                  -- số trang quét (100 server / trang)
    MaxList     = 30,                                 -- số server hiện trong list
    Delay       = 4,                                  -- giây giữa các lần hop
    SkipSeconds = 90,                                 -- server vừa hop lỗi bị né trong bao lâu

    DiscordUrl  = "https://discord.gg/5vppsXWTqg",    -- link discord của bạn
    ScriptUrl   = "",                                 -- để trống = tự dùng code nhúng bên dưới

    -- ===== NỀN (BACKGROUND) =====
    BgImage        = "",        -- "rbxassetid://1234567890" hoặc "https://...jpg"
    BgTransparency = 0.30,      -- 0 = ảnh rõ nhất | 1 = trong suốt
    BgDark         = 0.45,      -- lớp tối phủ lên ảnh (ảnh sáng quá thì tăng 0.6-0.7)
}

local COL = {
    Bg     = Color3.fromRGB(18, 18, 27),
    Panel  = Color3.fromRGB(28, 28, 40),
    Row    = Color3.fromRGB(34, 34, 50),
    Text   = Color3.fromRGB(232, 232, 245),
    Dim    = Color3.fromRGB(150, 150, 172),
    Accent = Color3.fromRGB(120, 170, 255),
    Green  = Color3.fromRGB(110, 230, 160),
    Red    = Color3.fromRGB(255, 120, 120),
}

local genv = (getgenv and getgenv()) or _G

-- ================== HTTP ==================
local function httpGet(url)
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET" })
        if ok and type(res) == "table" and res.Body then return res.Body end
    end
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" then return body end
    return nil
end

-- ================== LẤY DANH SÁCH SERVER ==================
-- roproxy trước, roblox dự phòng (nhiều executor chặn games.roblox.com)
local function getPage(cursor)
    local suffix = cursor and ("&cursor=" .. cursor) or ""
    local urls = {
        "https://games.roproxy.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100" .. suffix,
        "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100" .. suffix,
    }
    for _, u in ipairs(urls) do
        local raw = httpGet(u)
        if raw and #raw > 10 then
            local ok, d = pcall(function() return HttpService:JSONDecode(raw) end)
            if ok and type(d) == "table" and d.data then return d end
        end
    end
    return nil
end

local tried = {}   -- jobId -> os.clock() lúc thử

local function canTry(sv)
    local p, mx = sv.playing, sv.maxPlayers
    if type(p) ~= "number" or type(mx) ~= "number" then return false end
    if not sv.id or sv.id == "" or sv.id == game.JobId then return false end
    if p <= 0 then return false end          -- server 0 người = server chết, teleport sẽ fail
    if p >= mx then return false end         -- server đầy = vào xong bị đá ra
    local t = tried[sv.id]
    if t and (os.clock() - t) < CONFIG.SkipSeconds then return false end
    return true
end

-- maxTarget: chỉ lấy server có số người < maxTarget
-- trả về danh sách đã sắp xếp ít người trước
local function scanServers(maxTarget, maxPages, onProgress)
    local found, seen = {}, {}
    local cursor, fails, page = nil, 0, 0

    while page < maxPages do
        page = page + 1
        if onProgress then pcall(onProgress, page, maxPages) end

        local d = getPage(cursor)
        if d then
            local sawHigher = false
            for _, sv in ipairs(d.data) do
                if type(sv.playing) == "number" and sv.playing >= maxTarget then
                    sawHigher = true
                elseif canTry(sv) and not seen[sv.id] then
                    seen[sv.id] = true
                    table.insert(found, sv)
                end
            end
            cursor = d.nextPageCursor
            -- list xếp tăng dần: gặp server >= maxTarget là phía sau không còn server ít người
            if not cursor or sawHigher then break end
        else
            fails = fails + 1
            page = page - 1
            if fails >= 3 then break end
            task.wait(1.5)
        end

        if #found >= 8 then break end
        task.wait(0.25)
    end

    table.sort(found, function(a, b)
        if a.playing ~= b.playing then return a.playing < b.playing end
        return (a.ping or 9999) < (b.ping or 9999)
    end)
    return found
end

-- ================== QUEUE AUTO EXECUTE ==================
local queued = false
local autoRunning = false

local function ensureQueue()
    if queued then return end
    local q = queue_on_teleport or (syn and syn.queue_on_teleport) or (fluxus and fluxus.queue_on_teleport)
    if not q then return end

    local code
    if CONFIG.ScriptUrl ~= "" then
        code = 'getgenv().HopMenuResume = true; loadstring(game:HttpGet("' .. CONFIG.ScriptUrl .. '"))()'
    else
        local src = genv.HopMenuSource
        if type(src) ~= "string" or #src < 100 then return end
        local OPEN  = "[" .. string.rep("=", 2) .. "["
        local CLOSE = "]" .. string.rep("=", 2) .. "]"
        code = "getgenv().HopMenuResume = true; getgenv().HopMenuAuto = " ..
            (autoRunning and "true" or "false") ..
            "; local f = loadstring(" .. OPEN .. "\n" .. src .. "\n" .. CLOSE .. "); if f then f() end"
    end

    if pcall(q, code) then queued = true end
end

-- ================== UI ==================
local oldGui = (genv.HopMenuGui)
if oldGui then pcall(function() oldGui:Destroy() end) end

local Gui = Instance.new("ScreenGui")
Gui.Name = "HopMenuBloxFruit"
Gui.ResetOnSpawn = false
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() Gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
if not Gui.Parent then Gui.Parent = LP:WaitForChild("PlayerGui") end
genv.HopMenuGui = Gui

local function new(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props or {}) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end

local function corner(r, parent)
    return new("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

-- ===== Nền ảnh =====
local function resolveBg(src)
    if not src or src == "" then return nil end
    if src:sub(1, 13) == "rbxassetid://" or src:sub(1, 10) == "rbxasset://" then return src end
    if src:sub(1, 7) == "http://" or src:sub(1, 8) == "https://" then
        local gca = getcustomasset or (syn and syn.getcustomasset)
        local wf  = writefile
        if not (gca and wf) then return nil end
        local name = "hopmenu_bg_" .. tostring(#src) .. ".png"
        if isfile and isfile(name) then
            local ok, a = pcall(gca, name)
            if ok then return a end
        end
        local body = httpGet(src)
        if not body then return nil end
        local ok1 = pcall(wf, name, body)
        if not ok1 then return nil end
        local ok2, a = pcall(gca, name)
        if ok2 then return a end
    end
    return nil
end

local Frame = new("Frame", {
    Size = UDim2.new(0, 300, 0, 224),
    Position = UDim2.new(0.5, -150, 1, -250),
    BackgroundColor3 = COL.Bg,
    BorderSizePixel = 0,
    Active = true,
}, Gui)
corner(10, Frame)
new("UIStroke", { Thickness = 1, Color = Color3.fromRGB(60, 60, 85) }, Frame)

do
    local asset = resolveBg(CONFIG.BgImage)
    if asset then
        local bg = new("ImageLabel", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundTransparency = 1,
            Image = asset,
            ImageTransparency = CONFIG.BgTransparency,
            ScaleType = Enum.ScaleType.Crop,
            ZIndex = 0,
        }, Frame)
        corner(10, bg)
        local dark = new("Frame", {
            Size = UDim2.new(1, 0, 1, 0),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = CONFIG.BgDark,
            BorderSizePixel = 0,
            ZIndex = 1,
        }, Frame)
        corner(10, dark)
    elseif CONFIG.BgImage ~= "" then
        local gr = new("UIGradient", {
            Color = ColorSequence.new(Color3.fromRGB(40, 40, 70), Color3.fromRGB(18, 18, 27)),
            Rotation = 120,
        }, Frame)
        gr.Enabled = true
    end
end

-- ===== Kéo menu =====
do
    local dragging, startPos, startInput = false, nil, nil
    local dragArea = new("TextButton", {
        Size = UDim2.new(1, 0, 0, 40),
        Position = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        Text = "",
        ZIndex = 6,
        AutoButtonColor = false,
    }, Frame)

    dragArea.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startInput = input.Position
            startPos = Frame.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    Frame.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startInput = input.Position
            startPos = Frame.Position
        end
    end)
    Gui.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            startInput = input.Position
            startPos = Frame.Position
        end
    end)
    game:GetService("UserInputService").InputChanged:Connect(function(input)
        if not dragging then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            local d = input.Position - startInput
            Frame.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y
            )
        end
    end)
    game:GetService("UserInputService").InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- ===== Tiêu đề =====
local title = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 36),
    Position = UDim2.fromOffset(14, 8),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 16,
    TextColor3 = COL.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Hop Server Ít Người",
    ZIndex = 7,
}, Frame)

-- ===== Status =====
local status = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 16),
    Position = UDim2.fromOffset(14, 200),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    TextSize = 11,
    TextColor3 = COL.Dim,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextTruncate = Enum.TextTruncate.AtEnd,
    Text = "",
    ZIndex = 7,
}, Frame)

local function setStatus(txt, color)
    status.Text = tostring(txt)
    status.TextColor3 = color or COL.Dim
end

-- ===== Nút =====
local function makeButton(text, y, height)
    local b = new("TextButton", {
        Size = UDim2.new(1, -20, 0, height or 34),
        Position = UDim2.fromOffset(10, y),
        BackgroundColor3 = COL.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamSemibold,
        TextSize = 13,
        TextColor3 = COL.Text,
        Text = text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 7,
    }, Frame)
    corner(8, b)

    local pad = new("UIPadding", { PaddingLeft = UDim.new(0, 10) }, b)
    pad.PaddingLeft = UDim.new(0, 10)

    b.MouseEnter:Connect(function()
        b.BackgroundColor3 = Color3.fromRGB(44, 44, 66)
    end)
    b.MouseLeave:Connect(function()
        b.BackgroundColor3 = COL.Row
    end)
    return b
end

-- ===== DÒNG 2: AUTO HOP =====
local autoBtn = makeButton("Auto Hop Server Ít Người", 50, 36)
local autoDot = new("Frame", {
    Size = UDim2.new(0, 9, 0, 9),
    Position = UDim2.new(1, -22, 0.5, -4.5),
    BackgroundColor3 = COL.Dim,
    BorderSizePixel = 0,
    ZIndex = 8,
}, autoBtn)
corner(9, autoDot)

-- ===== DÒNG 3: LIST SERVER =====
local listBtn = makeButton("List Server Ít Người", 92, 34)

-- ===== DÒNG 4: DISCORD =====
local discordBtn = makeButton("Server Discord của tôi", 132, 34)

-- ===== PANEL LIST =====
local listPanel = new("Frame", {
    Size = UDim2.new(0, 300, 0, 300),
    Position = UDim2.new(1, 10, 0, 0),
    BackgroundColor3 = COL.Panel,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 10,
}, Frame)
corner(10, listPanel)
new("UIStroke", { Thickness = 1, Color = Color3.fromRGB(60, 60, 85) }, listPanel)

local listTitle = new("TextLabel", {
    Size = UDim2.new(1, -70, 0, 32),
    Position = UDim2.fromOffset(12, 4),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = COL.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Server ít người",
    ZIndex = 12,
}, listPanel)

local refreshBtn = new("TextButton", {
    Size = UDim2.new(0, 44, 0, 22),
    Position = UDim2.new(1, -96, 0, 7),
    BackgroundColor3 = COL.Row,
    BorderSizePixel = 0,
    Font = Enum.Font.GothamSemibold,
    TextSize = 11,
    TextColor3 = COL.Accent,
    Text = "Quét",
    AutoButtonColor = false,
    ZIndex = 12,
}, listPanel)
corner(6, refreshBtn)

local closeBtn = new("TextButton", {
    Size = UDim2.new(0, 22, 0, 22),
    Position = UDim2.new(1, -44, 0, 7),
    BackgroundColor3 = Color3.fromRGB(60, 34, 44),
    BorderSizePixel = 0,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextColor3 = COL.Red,
    Text = "X",
    AutoButtonColor = false,
    ZIndex = 12,
}, listPanel)
corner(6, closeBtn)

local scroll = new("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -44),
    Position = UDim2.fromOffset(8, 38),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COL.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 12,
}, listPanel)

local layout = new("UIListLayout", {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, scroll)

local function clearScroll()
    for _, v in ipairs(scroll:GetChildren()) do
        if v:IsA("GuiObject") then v:Destroy() end
    end
end

local function syncCanvas()
    scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
end

-- ================== HOP ==================
local function doHop(jobId)
    ensureQueue()
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(game.PlaceId, jobId, LP)
    end)
    if not ok then return false, tostring(err) end
    return true
end

local lastTeleportFail = 0
local startJobTick = 0

TeleportService.TeleportInitFailed:Connect(function(_, result, msg)
    lastTeleportFail = os.clock()
    setStatus("Hop lỗi: " .. tostring(msg or result), COL.Red)
end)

-- Đợi teleport diễn ra THẬT. Teleport của Roblox mất 5-15s, không được bắn
-- lệnh thứ 2 trong lúc đang chờ (bắn thêm = huỷ lệnh trước = không đi đâu cả).
local function waitTeleport(startJob, timeout)
    local t = 0
    while t < timeout do
        if game.JobId ~= startJob then return true end
        if lastTeleportFail > startJobTick then return false end
        task.wait(0.5)
        t = t + 0.5
    end
    return false
end

-- ================== BUILD LIST ==================
local building = false

local function buildList()
    if building then return end
    building = true
    clearScroll()

    new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 50),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = COL.Dim,
        Text = "Đang quét server...",
        LayoutOrder = 1,
        ZIndex = 13,
    }, scroll)

    task.spawn(function()
        local servers = scanServers(CONFIG.MaxList + 1, CONFIG.MaxPages, function(p, m)
            if listTitle.Parent then
                listTitle.Text = "Đang quét " .. p .. "/" .. m .. "..."
            end
        end)
        clearScroll()

        listTitle.Text = "Server ≤" .. CONFIG.StopPlayers .. " người (" .. #servers .. ")"

        if #servers == 0 then
            new("TextLabel", {
                Size = UDim2.new(1, 0, 0, 70),
                BackgroundTransparency = 1,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextColor3 = COL.Red,
                TextWrapped = true,
                Text = "Không thấy server nào. Bấm Quét lại, hoặc thử đổi executor (Delta / Wave bản mới).",
                LayoutOrder = 1,
                ZIndex = 13,
            }, scroll)
            building = false
            syncCanvas()
            return
        end

        for i, sv in ipairs(servers) do
            if i > CONFIG.MaxList then break end
            local p, mx = sv.playing, sv.maxPlayers

            local row = new("TextButton", {
                Size = UDim2.new(1, -8, 0, 34),
                BackgroundColor3 = COL.Row,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Font = Enum.Font.GothamMedium,
                TextSize = 11.5,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = (p <= 3) and COL.Green or COL.Text,
                Text = string.format("  %d/%d người   •   %s", p, mx, tostring(sv.id):sub(1, 10)),
                LayoutOrder = i,
                ZIndex = 13,
            }, scroll)
            corner(6, row)

            row.MouseButton1Click:Connect(function()
                row.Text = "  Đang vào server..."
                tried[sv.id] = os.clock()
                setStatus(string.format("→ %d/%d người", p, mx), COL.Accent)
                local ok = doHop(sv.id)
                if not ok then
                    row.Text = string.format("  %d/%d người   •   %s", p, mx, tostring(sv.id):sub(1, 10))
                    setStatus("Lệnh teleport bị chặn, thử server khác.", COL.Red)
                end
            end)
        end

        building = false
        syncCanvas()
    end)
end

refreshBtn.MouseButton1Click:Connect(function()
    if building then return end
    buildList()
end)

closeBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = false
end)

listBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = not listPanel.Visible
    if listPanel.Visible then
        listPanel.Position = UDim2.new(1, 10, 0, 0)
        buildList()
    end
end)

discordBtn.MouseButton1Click:Connect(function()
    local fn = setclipboard or toclipboard or (syn and syn.setclipboard) or set_clipboard
    local ok = false
    if fn then ok = pcall(fn, CONFIG.DiscordUrl) end
    if ok then
        setStatus("Đã copy link Discord", COL.Green)
    else
        setStatus(CONFIG.DiscordUrl, COL.Accent)
    end
end)

-- ================== AUTO HOP ==================
local autoParked = false

local function setAutoState(on)
    autoRunning = on
    autoDot.BackgroundColor3 = on and COL.Green or COL.Dim
end

local function autoLoop()
    -- chờ danh sách người chơi load xong (tránh tưởng server trống ngay khi vừa vào)
    task.wait(5)
    while autoRunning do
        -- đang ở server đủ ít người thì dừng
        local n = #Players:GetPlayers()
        if n > 0 and n <= CONFIG.StopPlayers then
            setStatus("Đang ở server " .. n .. " người — dừng auto.", COL.Green)
            autoParked = true
            setAutoState(false)
            return
        end

        setStatus("Đang tìm server ít người...", COL.Accent)
        local servers = scanServers(CONFIG.StopPlayers + 1, CONFIG.MaxPages, function(p, m)
            if autoRunning then setStatus("Quét server " .. p .. "/" .. m .. "...", COL.Accent) end
        end)

        if not autoRunning then return end

        if #servers == 0 then
            setStatus("Không thấy server ≤" .. CONFIG.StopPlayers .. " người, thử lại...", COL.Red)
            task.wait(CONFIG.Delay + 3)
        else
            -- chọn ngẫu nhiên trong 5 server ít người nhất (tránh kẹt 1 server chết)
            local pool = math.min(5, #servers)
            local target = servers[math.random(1, pool)]
            tried[target.id] = os.clock()

            setStatus(string.format("→ %d/%d người, đang vào...", target.playing, target.maxPlayers), COL.Accent)

            local startJob = game.JobId
            startJobTick = os.clock()
            local ok = doHop(target.id)

            if ok then
                if waitTeleport(startJob, 20) then
                    task.wait(3)          -- đã teleport, client đang chuyển
                else
                    setStatus("Server không phản hồi, thử server khác...", COL.Red)
                end
            else
                setStatus("Teleport bị chặn, thử server khác...", COL.Red)
            end
            task.wait(CONFIG.Delay)
        end
    end
end

autoBtn.MouseButton1Click:Connect(function()
    if autoRunning then
        setAutoState(false)
        setStatus("Đã tắt Auto Hop.", COL.Dim)
        return
    end
    autoParked = false
    setAutoState(true)
    task.spawn(autoLoop)
end)

-- ================== KHỞI ĐỘNG ==================
setStatus("Sẵn sàng. Bấm Auto để săn server trống.")

-- vừa hop xong quay lại: nếu trước đó auto đang bật thì chạy tiếp
if genv.HopMenuAuto == true then
    genv.HopMenuAuto = nil
    task.delay(6, function()
        if not autoRunning then
            setAutoState(true)
            task.spawn(autoLoop)
        end
    end)
end
]====]

-- ================== LOADER ==================
local genv = (getgenv and getgenv()) or _G
genv.HopMenuSource = __SOURCE
if genv.HopMenuResume ~= true then genv.HopMenuResume = nil end

local loader = loadstring or load
if type(loader) ~= "function" then
    warn("[HopMenu] Executor này không có loadstring. Dùng file HopMenu_BloxFruit_v6_plain.lua thay thế.")
    return
end
local fn, err = loader(__SOURCE)
if not fn then
    warn("[HopMenu] Không load được script: " .. tostring(err))
    return
end
fn()
