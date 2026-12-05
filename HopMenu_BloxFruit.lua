--[[
    ██  HOP MENU v3  •  BLOX FRUIT  ██

    Dòng 1 : Hop Server Ít Người        (tiêu đề, kéo được)
    Dòng 2 : Auto Hop Server Ít Người   (bật / tắt)
    Dòng 3 : List Server Ít Người       (xem + bấm để vào)
    Dòng 4 : Server Discord của tôi     (copy link)

    Sea 1: 2753915549 | Sea 2: 4442272183 | Sea 3: 7449423635

    ► Nhớ đổi CONFIG.DiscordUrl và CONFIG.PlaceId cho khớp với bạn.
    ► Điền CONFIG.ScriptUrl = link RAW GitHub của chính file này
      để script tự chạy lại sau mỗi lần teleport.
]]

local Players          = game:GetService("Players")
local TeleportService  = game:GetService("TeleportService")
local HttpService      = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")

-- ================== CONFIG ==================
local CONFIG = {
    PlaceId    = 2753915549,                        -- Sea 1 | Sea 2 = 4442272183 | Sea 3 = 7449423635
    MinPlayers = 0,
    MaxPlayers = 3,                                 -- "ít người" = 0 - 3
    Delay      = 4,                                 -- giây giữa mỗi lần hop
    MaxList    = 30,                                -- số server hiện trong danh sách
    DiscordUrl = "https://discord.gg/5vppsXWTqg",   -- link discord của bạn
    ScriptUrl  = "",                                -- link RAW GitHub của chính script này

    -- ===== NỀN (BACKGROUND) =====
    BgImage        = "",        -- "rbxassetid://1234567890" hoặc "https://..."
    BgTransparency = 0.30,      -- 0 = ảnh rõ nhất | 1 = trong suốt
    BgDark         = 0.45,      -- lớp tối phủ lên ảnh
}

local COLOR = {
    Bg     = Color3.fromRGB(18, 18, 27),
    Panel  = Color3.fromRGB(28, 28, 40),
    Row    = Color3.fromRGB(34, 34, 50),
    Hover  = Color3.fromRGB(46, 46, 68),
    Text   = Color3.fromRGB(232, 232, 245),
    Dim    = Color3.fromRGB(150, 150, 172),
    Accent = Color3.fromRGB(120, 170, 255),
    Green  = Color3.fromRGB(110, 230, 160),
    Red    = Color3.fromRGB(255, 120, 120),
}

-- ================== HELPERS ==================
local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do
        obj[k] = v
    end
    if parent then obj.Parent = parent end
    return obj
end

local function corner(radius, parent)
    return new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function stroke(color, thickness, transparency, parent)
    return new("UIStroke", {
        Color = color or Color3.fromRGB(60, 60, 85),
        Thickness = thickness or 1,
        Transparency = transparency or 0.4,
    }, parent)
end

-- ================== HTTP ==================
local function httpGet(url)
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET" })
        if ok and type(res) == "table" and res.Body then
            return res.Body
        end
    end
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok then return body end
    return nil
end

local function resolveBg(src)
    if not src or src == "" then return nil end
    if src:sub(1, 13) == "rbxassetid://" or src:sub(1, 11) == "rbxasset://" then
        return src
    end
    if src:match("^https?://") then
        local gca = getcustomasset or (syn and syn.getcustomasset)
        local wf  = writefile or (syn and syn.writefile)
        if not (gca and wf) then return nil end
        local body = httpGet(src)
        if not body then return nil end
        local name = "hopmenu_bg_" .. tostring(#body) .. ".png"
        if not pcall(wf, name, body) then return nil end
        local ok, asset = pcall(gca, name)
        if ok and asset then return asset end
    end
    return nil
end

-- ================== SERVER LIST ==================
local function getServers()
    local list, cursor = {}, nil
    for _ = 1, 10 do
        local url = string.format(
            "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
            CONFIG.PlaceId, cursor and ("&cursor=" .. cursor) or ""
        )
        local body = httpGet(url)
        if not body then break end

        local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok or not data or not data.data then break end

        for _, s in ipairs(data.data) do
            table.insert(list, s)
        end

        cursor = data.nextPageCursor
        if not cursor or cursor == "" then break end
    end
    return list
end

local function pickBest()
    local servers = getServers()
    if #servers == 0 then return nil end

    local good = {}
    for _, s in ipairs(servers) do
        local p = s.playing or 0
        if s.id and s.id ~= ""
            and s.id ~= game.JobId
            and p >= CONFIG.MinPlayers
            and p <= CONFIG.MaxPlayers then
            table.insert(good, s)
        end
    end

    if #good == 0 then return nil end
    table.sort(good, function(a, b)
        return (a.playing or 0) < (b.playing or 0)
    end)
    return good[1]
end

local function doHop(target)
    local q = queue_on_teleport or (syn and syn.queue_on_teleport) or queueonteleport
    if q and CONFIG.ScriptUrl ~= "" then
        pcall(q, string.format('loadstring(game:HttpGet("%s"))()', CONFIG.ScriptUrl))
    end
    return pcall(function()
        TeleportService:TeleportToPlaceInstance(CONFIG.PlaceId, target.id, Players.LocalPlayer)
    end)
end

-- ================== GUI ==================
local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")

local old = pg:FindFirstChild("HopMenuBloxFruit")
if old then old:Destroy() end

local gui = new("ScreenGui", {
    Name = "HopMenuBloxFruit",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
}, pg)

local cam = workspace.CurrentCamera
local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)

-- ---------- MAIN ----------
local main = new("Frame", {
    Name = "Main",
    Size = UDim2.fromOffset(252, 200),
    Position = UDim2.fromOffset(
        math.clamp(vp.X * 0.5 - 126, 10, math.max(10, vp.X - 262)),
        math.clamp(vp.Y * 0.35 - 100, 10, math.max(10, vp.Y - 210))
    ),
    BackgroundColor3 = COLOR.Panel,
    BorderSizePixel = 0,
    ClipsDescendants = true,
    Active = true,
}, gui)
corner(12, main)
stroke(Color3.fromRGB(70, 70, 100), 1, 0.35, main)

-- nền gradient mặc định
local baseGradient = new("UIGradient", {
    Color = ColorSequence.new(COLOR.Bg, COLOR.Panel),
    Rotation = 90,
}, main)

-- ảnh nền (nếu có)
local bgAsset = resolveBg(CONFIG.BgImage)
if bgAsset then
    local bgImage = new("ImageLabel", {
        Name = "BgImage",
        Size = UDim2.new(1, 0, 1, 0),
        BackgroundTransparency = 1,
        Image = bgAsset,
        ImageTransparency = CONFIG.BgTransparency,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 1,
    }, main)
    baseGradient.Enabled = false
end

-- lớp tối phủ lên ảnh
local darkOverlay = new("Frame", {
    Name = "DarkOverlay",
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundColor3 = Color3.fromRGB(10, 10, 16),
    BackgroundTransparency = bgAsset and CONFIG.BgDark or 0.35,
    BorderSizePixel = 0,
    ZIndex = 2,
}, main)

-- ---------- DÒNG 1: TITLE ----------
local titleBar = new("Frame", {
    Name = "TitleBar",
    Size = UDim2.new(1, 0, 0, 36),
    BackgroundColor3 = Color3.fromRGB(14, 14, 20),
    BackgroundTransparency = 0.15,
    BorderSizePixel = 0,
    ZIndex = 10,
}, main)

new("TextLabel", {
    Size = UDim2.new(1, -44, 1, 0),
    Position = UDim2.fromOffset(12, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = COLOR.Text,
    Text = "Hop Server Ít Người",
    ZIndex = 11,
}, titleBar)

local closeBtn = new("TextButton", {
    Size = UDim2.fromOffset(28, 28),
    Position = UDim2.new(1, -34, 0.5, -14),
    BackgroundColor3 = Color3.fromRGB(70, 40, 46),
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = Color3.fromRGB(255, 150, 150),
    Text = "×",
    ZIndex = 12,
}, titleBar)
corner(6, closeBtn)
closeBtn.MouseButton1Click:Connect(function()
    gui:Destroy()
end)

-- ---------- NÚT ----------
local function makeButton(text, yOffset, withDot)
    local btn = new("TextButton", {
        Size = UDim2.new(1, -20, 0, 32),
        Position = UDim2.fromOffset(10, yOffset),
        BackgroundColor3 = COLOR.Row,
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = COLOR.Text,
        Text = "   " .. text,
        ZIndex = 10,
    }, main)
    corner(8, btn)
    stroke(Color3.fromRGB(62, 62, 88), 1, 0.55, btn)

    local dot
    if withDot then
        dot = new("Frame", {
            Size = UDim2.fromOffset(8, 8),
            Position = UDim2.new(1, -22, 0.5, -4),
            BackgroundColor3 = COLOR.Dim,
            BorderSizePixel = 0,
            ZIndex = 12,
        }, btn)
        new("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
    end

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = COLOR.Hover }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.12), { BackgroundColor3 = COLOR.Row }):Play()
    end)

    return btn, dot
end

local autoBtn, autoDot = makeButton("Auto Hop Server Ít Người", 44, true)
local listBtn          = makeButton("List Server Ít Người", 84, false)
local discordBtn       = makeButton("Server Discord của tôi", 124, false)

-- status
local statusLabel = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 34),
    Position = UDim2.fromOffset(10, 160),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    TextSize = 11,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Center,
    TextColor3 = COLOR.Dim,
    Text = "",
    ZIndex = 11,
}, main)

local function setStatus(text, color)
    statusLabel.Text = text
    statusLabel.TextColor3 = color or COLOR.Dim
end

setStatus("Sẵn sàng. Bấm Auto để săn server trống.")

-- ---------- DRAG ----------
local dragging, dragStart, startPos, dragInput = false, nil, nil, nil

titleBar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end)

titleBar.InputChanged:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch then
        dragInput = input
    end
end)

UserInputService.InputChanged:Connect(function(input)
    if dragging and input == dragInput and dragStart and startPos then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- ================== LIST PANEL ==================
local listW = math.clamp(vp.X - 40, 220, 280)
local listH = math.clamp(vp.Y - 80, 200, 400)

local listPanel = new("Frame", {
    Name = "ListPanel",
    Size = UDim2.fromOffset(listW, listH),
    Position = UDim2.fromOffset(
        math.clamp(vp.X * 0.5 - listW * 0.5 + 140, 8, math.max(8, vp.X - listW - 8)),
        math.clamp(vp.Y * 0.35 - listH * 0.5, 8, math.max(8, vp.Y - listH - 8))
    ),
    BackgroundColor3 = COLOR.Panel,
    BorderSizePixel = 0,
    Visible = false,
    ClipsDescendants = true,
    ZIndex = 10,
}, gui)
corner(12, listPanel)
stroke(Color3.fromRGB(80, 80, 115), 1, 0.25, listPanel)

new("UIGradient", {
    Color = ColorSequence.new(Color3.fromRGB(24, 24, 34), COLOR.Panel),
    Rotation = 90,
}, listPanel)

new("TextLabel", {
    Size = UDim2.new(1, -46, 0, 34),
    Position = UDim2.fromOffset(12, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextColor3 = COLOR.Text,
    Text = "List Server Ít Người",
    ZIndex = 21,
}, listPanel)

local listClose = new("TextButton", {
    Size = UDim2.fromOffset(26, 26),
    Position = UDim2.new(1, -32, 0, 4),
    BackgroundColor3 = Color3.fromRGB(70, 40, 46),
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = Color3.fromRGB(255, 150, 150),
    Text = "×",
    ZIndex = 22,
}, listPanel)
corner(6, listClose)
listClose.MouseButton1Click:Connect(function()
    listPanel.Visible = false
end)

local scroll = new("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -44),
    Position = UDim2.fromOffset(8, 38),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COLOR.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 20,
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

local function buildList()
    clearScroll()

    new("TextLabel", {
        Size = UDim2.new(1, 0, 0, 60),
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
        TextSize = 12,
        TextColor3 = COLOR.Dim,
        Text = "Đang tải danh sách server...",
        LayoutOrder = 1,
        ZIndex = 22,
    }, scroll)

    task.spawn(function()
        local servers = getServers()
        clearScroll()

        if #servers == 0 then
            new("TextLabel", {
                Size = UDim2.new(1, 0, 0, 70),
                BackgroundTransparency = 1,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextWrapped = true,
                TextColor3 = COLOR.Red,
                Text = "Không lấy được danh sách server.\nThử lại sau vài giây.",
                LayoutOrder = 1,
                ZIndex = 22,
            }, scroll)
            return
        end

        table.sort(servers, function(a, b)
            return (a.playing or 0) < (b.playing or 0)
        end)

        local count = 0
        for _, s in ipairs(servers) do
            if count >= CONFIG.MaxList then break end
            count = count + 1

            local p  = s.playing or 0
            local mx = s.maxPlayers or "?"

            local row = new("TextButton", {
                Size = UDim2.new(1, -8, 0, 32),
                BackgroundColor3 = COLOR.Row,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Font = Enum.Font.GothamMedium,
                TextSize = 11.5,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = (p <= 3) and COLOR.Green or COLOR.Text,
                Text = string.format("  %d/%s người   •   %s", p, tostring(mx), tostring(s.id):sub(1, 10)),
                LayoutOrder = count,
                ZIndex = 22,
            }, scroll)
            corner(6, row)

            row.MouseButton1Click:Connect(function()
                row.Text = "  Đang vào server..."
                local ok = doHop(s)
                if not ok then
                    setStatus("Vào server thất bại, thử lại.", COLOR.Red)
                end
            end)
        end

        local function syncCanvas()
            scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
        end
        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncCanvas)
        syncCanvas()
    end)
end

-- ---------- DÒNG 3: LIST SERVER ----------
listBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = not listPanel.Visible
    if listPanel.Visible then
        buildList()
    end
end)

-- ---------- DÒNG 4: DISCORD ----------
discordBtn.MouseButton1Click:Connect(function()
    local fn = setclipboard or toclipboard or (syn and syn.setclipboard) or set_clipboard
    local ok = false
    if fn then ok = pcall(fn, CONFIG.DiscordUrl) end
    if ok then
        setStatus("Đã copy link Discord ✔", COLOR.Green)
    else
        setStatus(CONFIG.DiscordUrl, COLOR.Accent)
    end
end)

-- ================== AUTO HOP LOGIC ==================
local autoRunning = false

local function setAuto(on)
    autoRunning = on
    autoDot.BackgroundColor3 = on and COLOR.Green or COLOR.Dim
end

autoBtn.MouseButton1Click:Connect(function()
    if autoRunning then
        setAuto(false)
        setStatus("Đã tắt Auto Hop.", COLOR.Dim)
        return
    end

    setAuto(true)
    setStatus("Đang tìm server ít người...", COLOR.Accent)

    task.spawn(function()
        while autoRunning do
            local target = pickBest()

            if not target then
                setStatus("Không thấy server ≤ " .. CONFIG.MaxPlayers .. " người, thử lại...", COLOR.Red)
                task.wait(CONFIG.Delay + 2)
            else
                setStatus(string.format("→ %d/%s người, đang hop...",
                    target.playing or 0, tostring(target.maxPlayers or "?")), COLOR.Accent)

                local ok = doHop(target)
                if not ok then
                    setStatus("Hop lỗi, thử lại...", COLOR.Red)
                end
                task.wait(CONFIG.Delay)
            end
        end
    end)
end)

setStatus("Sẵn sàng. Bấm Auto để săn server trống.")

print("[Hop Menu] Loaded ✔  PlaceId =", CONFIG.PlaceId)
