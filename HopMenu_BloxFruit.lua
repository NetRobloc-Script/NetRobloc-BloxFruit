--[[
    ██  HOP MENU v5  •  BLOX FRUIT  ██

    Dòng 1 : Hop Server Ít Người        (tiêu đề, kéo được)
    Dòng 2 : Auto Hop Server Ít Người   (bật / tắt)
    Dòng 3 : List Server Ít Người       (xem + bấm để vào)
    Dòng 4 : Server Discord của tôi     (copy link)

    Sea 1: 2753915549 | Sea 2: 4442272183 | Sea 3: 7449423635

    --- v5 sửa gì ---
    1. LỖI CHÍNH CỦA v4: gọi teleport xong pcall trả true là báo "đã vào",
       nhưng thực tế game không nhúc nhích. v5 KIỂM TRA THẬT: sau khi gọi
       mà vẫn đứng nguyên server cũ -> tự thử cách khác.
    2. Thử lần lượt 4 kiểu teleport, kiểu nào chạy được thì thôi:
       TeleportToPlaceInstance -> TeleportAsync -> không truyền player -> Teleport.
    3. PlaceId = 0 -> tự lấy đúng sea đang chơi (game.PlaceId). Đặt sai sea
       là lấy list server của sea khác -> bấm vào không được.
    4. Lỗi hiện ngay trên menu, kèm lý do Roblox trả về.
]]

local Players          = game:GetService("Players")
local TeleportService  = game:GetService("TeleportService")
local HttpService      = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")
local CoreGui          = game:GetService("CoreGui")

-- ================== CONFIG ==================
local CONFIG = {
    PlaceId    = 0,                                 -- 0 = tự lấy sea đang chơi (khuyên dùng) | Sea 1 = 2753915549 | Sea 2 = 4442272183 | Sea 3 = 7449423635
    MinPlayers = 0,
    MaxPlayers = 3,                                 -- "ít người" = 0 -> 3
    Delay      = 5,                                 -- giây giữa mỗi lần hop
    MaxList    = 30,                                -- số server hiện trong danh sách
    DiscordUrl = "https://discord.gg/5vppsXWTqg",   -- link discord của bạn
    ScriptUrl  = "",                                -- link raw script này (để tự chạy lại sau khi hop)

    -- ===== NỀN (BACKGROUND) =====
    BgImage        = "",        -- "rbxassetid://1234567890" hoặc "https://..."
    BgTransparency = 0.30,      -- 0 = ảnh rõ nhất | 1 = trong suốt
    BgDark         = 0.45,      -- lớp tối phủ lên ảnh
}

-- Sea đang chơi: PlaceId = 0 thì tự lấy game.PlaceId (tránh đặt sai sea)
local PLACE_ID = (CONFIG.PlaceId ~= 0) and CONFIG.PlaceId or game.PlaceId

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
    Yellow = Color3.fromRGB(255, 205, 110),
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

local function stroke(color, thickness, parent)
    return new("UIStroke", {
        Color = color or COLOR.Row,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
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
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok then return body end
    return nil
end

local function resolveBg(src)
    if not src or src == "" then return nil end
    if src:sub(1, 13) == "rbxassetid://" or src:sub(1, 10) == "rbxasset://" then
        return src
    end
    if src:sub(1, 7) == "http://" or src:sub(1, 8) == "https://" then
        local gca = getcustomasset or (syn and syn.getcustomasset)
        local wf  = writefile
        if not (gca and wf) then return nil end
        local body = httpGet(src)
        if not body then return nil end
        local name = "hopmenu_bg.png"
        local ok = pcall(wf, name, body)
        if not ok then return nil end
        local ok2, path = pcall(gca, name)
        if ok2 and path then return path end
        return nil
    end
    return nil
end

-- ================== SERVER LIST ==================
-- Trả về: list, errMessage
local function getServers()
    local list, cursor = {}, nil
    local lastErr = nil

    for _ = 1, 10 do
        local url = string.format(
            "https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Asc&limit=100%s",
            PLACE_ID, cursor and ("&cursor=" .. cursor) or ""
        )

        local body = httpGet(url)
        if not body then
            lastErr = "Không gọi được API Roblox (executor chặn http?)"
            break
        end

        local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
        if not ok or type(data) ~= "table" then
            lastErr = "API trả dữ liệu lạ: " .. tostring(body):sub(1, 80)
            break
        end

        if data.errors then
            lastErr = "Roblox báo lỗi: " .. tostring(data.errors[1] and data.errors[1].message or "unknown")
            break
        end

        local arr = data.data or {}
        if #arr == 0 and #list == 0 then
            lastErr = "API trả 0 server (placeId sai hoặc server đang ẩn)"
        end

        for _, s in ipairs(arr) do
            if type(s) == "table" and s.id then
                table.insert(list, s)
            end
        end

        cursor = data.nextPageCursor
        if not cursor or cursor == "" then break end
    end

    return list, lastErr
end

-- server vừa hop lỗi -> nhớ 90 giây để không thử lại mãi 1 server
local badServers = {}

local function isBad(id)
    local t = badServers[id]
    if not t then return false end
    if os.time() - t > 90 then
        badServers[id] = nil
        return false
    end
    return true
end

local function pickBest(maxN)
    maxN = maxN or CONFIG.MaxPlayers
    local servers = getServers()
    if #servers == 0 then return nil end

    local good = {}
    for _, s in ipairs(servers) do
        local p = s.playing or 0
        local mx = s.maxPlayers or 0
        local id = s.id

        if id and id ~= ""
            and id ~= game.JobId                    -- bỏ server đang ở
            and not isBad(id)                       -- bỏ server vừa hop lỗi
            and p >= CONFIG.MinPlayers
            and p <= maxN
            and (mx == 0 or p < mx)                 -- bỏ server đầy
        then
            table.insert(good, { data = s, playing = p })
        end
    end

    if #good == 0 then return nil end

    table.sort(good, function(a, b)
        if a.playing == b.playing then
            return (a.data.id or "") < (b.data.id or "")
        end
        return a.playing < b.playing
    end)

    return good[1].data
end

-- ================== TELEPORT ==================
local teleportFailMsg = nil

pcall(function()
    TeleportService.TeleportInitFailed:Connect(function(plr, result, err)
        if plr == Players.LocalPlayer then
            teleportFailMsg = string.format("%s (%s)", tostring(err), tostring(result))
        end
    end)
end)

local function queueReload()
    local q = queue_on_teleport or (syn and syn.queue_on_teleport) or queueonteleport
    if q and CONFIG.ScriptUrl ~= "" then
        pcall(q, string.format('loadstring(game:HttpGet("%s"))()', CONFIG.ScriptUrl))
    end
end

-- Trả về ok, errMessage
local function doHop(target)
    local player = Players.LocalPlayer
    if not player then
        return false, "Chưa vào game"
    end

    if target.id == game.JobId then
        return false, "Đang ở server này rồi"
    end

    -- nhân vật chưa load xong thì teleport hay bị nuốt lệnh
    if not player.Character or not player.Character:FindFirstChild("HumanoidRootPart") then
        task.wait(1.5)
    end

    queueReload()

    local startJob = game.JobId

    local attempts = {
        {
            name = "TeleportToPlaceInstance",
            fn = function()
                TeleportService:TeleportToPlaceInstance(PLACE_ID, target.id, player)
            end,
        },
        {
            name = "TeleportAsync",
            fn = function()
                local opts = Instance.new("TeleportOptions")
                opts.ServerInstanceId = target.id
                TeleportService:TeleportAsync(PLACE_ID, { player }, opts)
            end,
        },
        {
            name = "TeleportToPlaceInstance (không player)",
            fn = function()
                TeleportService:TeleportToPlaceInstance(PLACE_ID, target.id)
            end,
        },
        {
            name = "Teleport (server ngẫu nhiên)",
            fn = function()
                TeleportService:Teleport(PLACE_ID, player)
            end,
        },
    }

    local errs = {}

    for _, a in ipairs(attempts) do
        teleportFailMsg = nil
        local ok, err = pcall(a.fn)

        if not ok then
            table.insert(errs, a.name .. ": " .. tostring(err))
        else
            -- KIỂM TRA THẬT: teleport bắt đầu thì client chuyển sang màn hình load,
            -- script bị treo -> task.wait không chạy tiếp được. Còn nếu vẫn chạy
            -- tiếp bình thường nghĩa là lệnh bị nuốt -> thử cách khác.
            task.wait(2.5)

            if teleportFailMsg then
                table.insert(errs, a.name .. ": " .. teleportFailMsg)
            elseif game.JobId ~= startJob then
                return true, a.name
            else
                table.insert(errs, a.name .. ": không phản hồi")
            end
        end
    end

    return false, table.concat(errs, " | ")
end

-- ================== GUI ==================
local function getGuiParent()
    local ok, hui = pcall(function()
        if gethui then return gethui() end
        return nil
    end)
    if ok and hui then return hui end

    local lp = Players.LocalPlayer
    if lp then
        local pg = lp:FindFirstChild("PlayerGui")
        if pg then return pg end
    end

    if CoreGui then return CoreGui end
    return nil
end

local parentGui = getGuiParent()
if not parentGui then
    return warn("[HopMenu] Không lấy được GUI parent")
end

-- Xoá menu cũ nếu chạy lại
pcall(function()
    local old = parentGui:FindFirstChild("HopMenuBloxFruit")
    if old then old:Destroy() end
end)

local screen = new("ScreenGui", {
    Name = "HopMenuBloxFruit",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    DisplayOrder = 999,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, parentGui)

-- ===== Khung chính =====
local main = new("Frame", {
    Name = "Main",
    Size = UDim2.fromOffset(230, 210),
    Position = UDim2.new(0, 40, 0, 120),
    BackgroundColor3 = COLOR.Bg,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Active = true,
    ZIndex = 10,
}, screen)
corner(10, main)
stroke(COLOR.Row, 1, main)

-- ===== Nền ảnh =====
local bgAsset = resolveBg(CONFIG.BgImage)
if bgAsset then
    local holder = new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        ZIndex = 11,
        ClipsDescendants = true,
    }, main)
    corner(10, holder)

    new("ImageLabel", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Image = bgAsset,
        ImageTransparency = CONFIG.BgTransparency,
        ScaleType = Enum.ScaleType.Crop,
        ZIndex = 11,
    }, holder)

    new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = CONFIG.BgDark,
        BorderSizePixel = 0,
        ZIndex = 12,
    }, holder)
end

-- ===== Dòng 1: tiêu đề (kéo được) =====
local titleBar = new("TextButton", {
    Name = "TitleBar",
    Size = UDim2.new(1, 0, 0, 34),
    BackgroundColor3 = COLOR.Panel,
    BackgroundTransparency = 0.35,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Text = "  Hop Server Ít Người",
    Font = Enum.Font.GothamBold,
    TextSize = 13,
    TextColor3 = COLOR.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 20,
}, main)
corner(10, titleBar)

-- che 2 góc dưới của title cho phẳng
new("Frame", {
    Size = UDim2.new(1, 0, 0, 10),
    Position = UDim2.new(0, 0, 1, -10),
    BackgroundColor3 = COLOR.Panel,
    BackgroundTransparency = 0.35,
    BorderSizePixel = 0,
    ZIndex = 20,
}, titleBar)

-- nút thu nhỏ
local minBtn = new("TextButton", {
    Size = UDim2.fromOffset(24, 24),
    Position = UDim2.new(1, -28, 0, 5),
    BackgroundColor3 = COLOR.Row,
    BackgroundTransparency = 0.2,
    Text = "—",
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextColor3 = COLOR.Text,
    AutoButtonColor = false,
    ZIndex = 21,
}, titleBar)
corner(6, minBtn)

-- ===== Dòng 2: Auto =====
local function makeButton(text, y)
    local btn = new("TextButton", {
        Size = UDim2.new(1, -20, 0, 34),
        Position = UDim2.fromOffset(10, y),
        BackgroundColor3 = COLOR.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "  " .. text,
        Font = Enum.Font.GothamMedium,
        TextSize = 12,
        TextColor3 = COLOR.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 20,
    }, main)
    corner(8, btn)

    btn.MouseEnter:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = COLOR.Hover }):Play()
    end)
    btn.MouseLeave:Connect(function()
        TweenService:Create(btn, TweenInfo.new(0.15), { BackgroundColor3 = COLOR.Row }):Play()
    end)

    return btn
end

local autoBtn = makeButton("Auto Hop Server Ít Người", 42)
local autoDot = new("Frame", {
    Size = UDim2.fromOffset(8, 8),
    Position = UDim2.new(1, -18, 0.5, -4),
    BackgroundColor3 = COLOR.Dim,
    BorderSizePixel = 0,
    ZIndex = 21,
}, autoBtn)
corner(4, autoDot)

-- ===== Dòng 3: List =====
local listBtn = makeButton("List Server Ít Người", 84)

-- ===== Dòng 4: Discord =====
local discordBtn = makeButton("Server Discord của tôi", 126)

-- ===== Status =====
local status = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 30),
    Position = UDim2.fromOffset(10, 168),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    TextSize = 10.5,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextColor3 = COLOR.Dim,
    Text = "Sẵn sàng. Bấm Auto để săn server trống.",
    ZIndex = 20,
}, main)

local function setStatus(text, color)
    status.Text = text
    status.TextColor3 = color or COLOR.Dim
end

-- ================== PANEL LIST SERVER ==================
local listPanel = new("Frame", {
    Name = "ListPanel",
    Size = UDim2.fromOffset(250, 300),
    Position = UDim2.new(1, 10, 0, 0),
    BackgroundColor3 = COLOR.Bg,
    BackgroundTransparency = 0.05,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 25,
}, main)
corner(10, listPanel)
stroke(COLOR.Row, 1, listPanel)

local listTitle = new("TextLabel", {
    Size = UDim2.new(1, -60, 0, 32),
    Position = UDim2.fromOffset(10, 4),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextColor3 = COLOR.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Server ít người",
    ZIndex = 21,
}, listPanel)

local refreshBtn = new("TextButton", {
    Size = UDim2.fromOffset(46, 22),
    Position = UDim2.new(1, -54, 0, 6),
    BackgroundColor3 = COLOR.Row,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Font = Enum.Font.GothamMedium,
    TextSize = 10.5,
    TextColor3 = COLOR.Accent,
    Text = "Làm mới",
    ZIndex = 21,
}, listPanel)
corner(6, refreshBtn)

local closeBtn = new("TextButton", {
    Size = UDim2.fromOffset(22, 22),
    Position = UDim2.new(1, -78, 0, 6),
    BackgroundColor3 = COLOR.Row,
    BorderSizePixel = 0,
    AutoButtonColor = false,
    Font = Enum.Font.GothamBold,
    TextSize = 12,
    TextColor3 = COLOR.Red,
    Text = "×",
    ZIndex = 21,
}, listPanel)
corner(6, closeBtn)

local scroll = new("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -44),
    Position = UDim2.fromOffset(8, 36),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COLOR.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 21,
}, listPanel)

local layout = new("UIListLayout", {
    Padding = UDim.new(0, 6),
    SortOrder = Enum.SortOrder.LayoutOrder,
}, scroll)

local function clearScroll()
    for _, v in ipairs(scroll:GetChildren()) do
        if v:IsA("GuiObject") and not v:IsA("UIListLayout") then
            v:Destroy()
        end
    end
end

local function addRow(text, color, order, onClick)
    local row = new("TextButton", {
        Size = UDim2.new(1, -8, 0, 32),
        BackgroundColor3 = COLOR.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamMedium,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextColor3 = color or COLOR.Text,
        Text = text,
        LayoutOrder = order,
        ZIndex = 22,
    }, scroll)
    corner(6, row)
    if onClick then
        row.MouseButton1Click:Connect(function() onClick(row) end)
    end
    return row
end

local function syncCanvas()
    scroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 10)
end
layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncCanvas)

local function buildList()
    clearScroll()
    addRow("  Đang tải danh sách server...", COLOR.Dim, 1)

    task.spawn(function()
        local servers, errMsg = getServers()
        clearScroll()

        if #servers == 0 then
            addRow("  Không lấy được server", COLOR.Red, 1)
            addRow("  " .. tostring(errMsg or "thử lại sau"), COLOR.Dim, 2)
            syncCanvas()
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
            local idStr = tostring(s.id or "")
            local isHere = (s.id == game.JobId)

            local label = string.format("  %d/%s  •  %s", p, tostring(mx), idStr:sub(1, 8))
            if isHere then label = label .. "  (đang ở đây)" end

            local color = COLOR.Text
            if isHere then
                color = COLOR.Yellow
            elseif p <= 3 then
                color = COLOR.Green
            end

            addRow(label, color, count, function(row)
                if isHere then
                    setStatus("Đang ở server này rồi", COLOR.Yellow)
                    return
                end
                row.Text = "  Đang vào server..."
                row.TextColor3 = COLOR.Accent
                local ok, info = doHop(s)
                if ok then
                    setStatus("Đang vào server ✔ (" .. tostring(info) .. ")", COLOR.Green)
                else
                    badServers[s.id] = os.time()
                    row.TextColor3 = COLOR.Red
                    row.Text = "  Lỗi: " .. tostring(info):sub(1, 40)
                    setStatus("Không vào được: " .. tostring(info), COLOR.Red)
                end
            end)
        end

        syncCanvas()
    end)
end

-- ================== KÉO THẢ ==================
local dragging, dragStart, startPos = false, nil, nil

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

UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(
            startPos.X.Scale, startPos.X.Offset + delta.X,
            startPos.Y.Scale, startPos.Y.Offset + delta.Y
        )
    end
end)

-- ================== THU NHỎ ==================
local collapsed = false
local bodyParts = { autoBtn, listBtn, discordBtn, status }

local function setCollapsed(v)
    collapsed = v
    for _, obj in ipairs(bodyParts) do
        obj.Visible = not v
    end
    if v then
        listPanel.Visible = false
        main.Size = UDim2.fromOffset(230, 34)
        minBtn.Text = "+"
    else
        main.Size = UDim2.fromOffset(230, 210)
        minBtn.Text = "—"
    end
end

minBtn.MouseButton1Click:Connect(function()
    setCollapsed(not collapsed)
end)

-- ================== SỰ KIỆN NÚT ==================
listBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = not listPanel.Visible
    if listPanel.Visible then buildList() end
end)

refreshBtn.MouseButton1Click:Connect(function()
    buildList()
end)

closeBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = false
end)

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

-- ================== AUTO HOP ==================
local autoRunning = false

local function setAuto(on)
    autoRunning = on
    autoDot.BackgroundColor3 = on and COLOR.Green or COLOR.Dim
    autoBtn.TextColor3 = on and COLOR.Green or COLOR.Text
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
        local extra = 0          -- tự nới ngưỡng khi không tìm thấy
        local maxExtra = 15

        while autoRunning do
            local limit = CONFIG.MaxPlayers + extra
            local target = pickBest(limit)

            if not target then
                if extra < maxExtra then
                    extra = extra + 3
                    setStatus(string.format("Không thấy ≤%d người → thử ≤%d...", limit, CONFIG.MaxPlayers + extra), COLOR.Accent)
                    task.wait(1.5)
                else
                    setStatus("Không có server trống. Kiểm tra List Server.", COLOR.Red)
                    extra = 0
                    task.wait(CONFIG.Delay + 2)
                end
            else
                extra = 0
                setStatus(string.format("→ %d/%s người, đang vào...",
                    target.playing or 0, tostring(target.maxPlayers or "?")), COLOR.Accent)

                local ok, why = doHop(target)
                if ok then
                    setStatus("Đang vào server ✔ (" .. tostring(why) .. ")", COLOR.Green)
                    task.wait(CONFIG.Delay)
                else
                    badServers[target.id] = os.time()
                    setStatus("Không vào được, thử server khác...", COLOR.Red)
                    task.wait(2)
                end
            end
        end
    end)
end)

setStatus("Sẵn sàng. Bấm Auto để săn server trống.")
