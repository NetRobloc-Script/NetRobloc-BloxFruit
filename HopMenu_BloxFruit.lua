Được, "tìm thấy server mà không nhảy" là đúng bệnh mình nghi: lệnh teleport bị chặn hoặc fail âm thầm  script cũ gọi xong không kiểm tra lại nên bạn thấy im ru. Bản v5 này sửa đúng chỗ đó 👇

4 chỗ sửa so với bản trước:

1. Gọi teleport theo 3 cách lần lượt (TeleportAsync → TeleportToPlaceInstance → Teleport random). Cách nào chạy được thì thôi, fail hết thì in lỗi thật lên menu
2. Sau khi gọi, đợi 8 giây kiểm tra JobId có đổi không  nếu không đổi nghĩa là "gọi thành công nhưng game chặn", script biết và thử server khác (đây chính là ca của bạn)
3. Thử tối đa 5 server liên tiếp trong 1 lần hop (id server trên API hay bị hết hạn → server đầu fail là bình thường)
4. Nghe TeleportInitFailed để báo đúng lý do: server đầy / không tìm thấy / bị chặn

--[[
    ██  HOP MENU v5  •  BLOX FRUIT  ██

    Dòng 1 : Hop Server Ít Người        (tiêu đề, kéo được)
    Dòng 2 : Auto Hop Server Ít Người   (bật / tắt)
    Dòng 3 : List Server Ít Người       (xem + bấm để vào)
    Dòng 4 : Server Discord của tôi     (copy link)

    Sea 1: 2753915549 | Sea 2: 4442272183 | Sea 3: 7449423635
]]

local Players          = game:GetService("Players")
local TeleportService  = game:GetService("TeleportService")
local HttpService      = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

-- ================== CONFIG ==================
local CONFIG = {
    PlaceId        = 2753915549,                      -- Sea 1 | Sea 2 = 4442272183 | Sea 3 = 7449423635
    MinPlayers     = 0,
    MaxPlayers     = 3,                               -- "ít người" = 0 - 3
    Delay          = 4,                               -- giây giữa các vòng auto hop
    MaxList        = 30,                              -- số server hiện trong list
    MaxTryPerHop   = 5,                               -- thử tối đa bao nhiêu server mỗi lần hop
    RandomFallback = true,                            -- fail hết thì nhảy server random
    CheckAfter     = 8,                               -- giây chờ xem có thật sự chuyển server
    DiscordUrl     = "https://discord.gg/5vppsXWTqg", -- link discord của bạn
    ScriptUrl      = "",                              -- link raw script này (tự chạy lại sau khi hop)

    BgImage        = "",                              -- "rbxassetid://1234567890" hoặc "https://..."
    BgTransparency = 0.30,
    BgDark         = 0.45,
}

local COLOR = {
    Bg     = Color3.fromRGB(18, 18, 27),
    Panel  = Color3.fromRGB(28, 28, 40),
    Row    = Color3.fromRGB(34, 34, 50),
    Text   = Color3.fromRGB(232, 232, 245),
    Dim    = Color3.fromRGB(150, 150, 172),
    Accent = Color3.fromRGB(120, 170, 255),
    Green  = Color3.fromRGB(110, 230, 160),
    Red    = Color3.fromRGB(255, 120, 120),
}

-- ================== HELPERS ==================
local function new(class, props, parent)
    local obj = Instance.new(class)
    for k, v in pairs(props or {}) do obj[k] = v end
    if parent then obj.Parent = parent end
    return obj
end

local function corner(radius, parent)
    return new("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local setStatus = function() end   -- gán lại sau khi có UI

-- ================== HTTP ==================
local function httpGet(url)
    local req = (syn and syn.request) or (http and http.request) or http_request or request
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET" })
        if ok and type(res) == "table" then
            if res.Body then return res.Body end
            if res.body then return res.body end
        end
    end
    local ok2, body = pcall(function() return game:HttpGet(url) end)
    if ok2 and type(body) == "string" then return body end
    return nil
end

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
        for _, s in ipairs(data.data) do table.insert(list, s) end
        cursor = data.nextPageCursor
        if not cursor or cursor == "" then break end
    end
    return list
end

-- server hợp lệ: không phải server hiện tại, không đầy, <= limit người
local function pickCandidates(limit)
    local out = {}
    for _, s in ipairs(getServers()) do
        local p  = s.playing or 0
        local mx = s.maxPlayers or 0
        local full = (mx > 0 and p >= mx)
        if s.id and s.id ~= "" and s.id ~= game.JobId and not full and p <= limit then
            table.insert(out, s)
        end
    end
    table.sort(out, function(a, b) return (a.playing or 0) < (b.playing or 0) end)
    return out
end

-- ================== TELEPORT (3 cách) ==================
local function tryTeleport(placeId, jobId)
    local errors = {}

    -- Cách 1: TeleportAsync + ServerInstanceId (Roblox khuyến nghị)
    local ok1, err1 = pcall(function()
        assert(type(TeleportService.TeleportAsync) == "function", "no TeleportAsync")
        local opts = Instance.new("TeleportOptions")
        opts.ServerInstanceId = jobId
        TeleportService:TeleportAsync(placeId, { player }, opts)
    end)
    if ok1 then return true, "TeleportAsync" end
    table.insert(errors, "Async[" .. tostring(err1) .. "]")

    -- Cách 2: TeleportToPlaceInstance
    local ok2, err2 = pcall(function()
        TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
    end)
    if ok2 then return true, "PlaceInstance" end
    table.insert(errors, "Instance[" .. tostring(err2) .. "]")

    -- Cách 3: Teleport random (được server nào hay server đó)
    if CONFIG.RandomFallback then
        local ok3, err3 = pcall(function()
            TeleportService:Teleport(placeId, player)
        end)
        if ok3 then return true, "Random" end
        table.insert(errors, "Random[" .. tostring(err3) .. "]")
    end

    return false, table.concat(errors, " ")
end

local hopping = false

local function doHopTo(target)
    if hopping then return false, "đang chuyển server" end
    hopping = true

    local oldJob = tostring(game.JobId)
    setStatus(string.format("Đang vào server %d/%s người...",
        target.playing or 0, tostring(target.maxPlayers or "?")), COLOR.Accent)

    local ok, info = tryTeleport(CONFIG.PlaceId, target.id)
    if not ok then
        hopping = false
        setStatus("Teleport bị chặn: " .. tostring(info):sub(1, 90), COLOR.Red)
        return false, info
    end

    -- gọi xong chưa chắc đã chuyển → đợi kiểm tra JobId
    local waited = 0
    while waited < CONFIG.CheckAfter do
        task.wait(1)
        waited = waited + 1
        if tostring(game.JobId) ~= oldJob then
            hopping = false
            return true, "đã chuyển"
        end
    end

    hopping = false
    return false, "gọi " .. tostring(info) .. " nhưng không chuyển server"
end

-- ================== UI ==================
local parentGui
do
    local ok, hui = pcall(function() return gethui and gethui() end)
    if ok and hui then parentGui = hui end
    if not parentGui then
        local ok2, cg = pcall(function() return game:GetService("CoreGui") end)
        if ok2 and cg then parentGui = cg end
    end
    if not parentGui then parentGui = player:WaitForChild("PlayerGui") end
end

local gui = new("ScreenGui", {
    Name = "HopMenuV5",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
    ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    DisplayOrder = 999,
}, parentGui)

local main = new("Frame", {
    Size = UDim2.fromOffset(232, 196),
    Position = UDim2.new(1, -252, 0, 90),
    BackgroundColor3 = COLOR.Bg,
    BorderSizePixel = 0,
    Active = true,
}, gui)
corner(12, main)
new("UIStroke", { Color = Color3.fromRGB(60, 60, 88), Thickness = 1 }, main)

-- nền ảnh (nếu có)
do
    local src = CONFIG.BgImage
    if src and src ~= "" then
        local img = src
        if src:sub(1, 7) == "http://" or src:sub(1, 8) == "https://" then
            local gca = getcustomasset or (syn and syn.getcustomasset)
            local wf  = writefile
            if gca and wf then
                local body = httpGet(src)
                if body then
                    local fname = "hopbg_" .. tostring(#body) .. ".png"
                    pcall(wf, fname, body)
                    local okc, path = pcall(gca, fname)
                    if okc and path then img = path end
                end
            else
                img = ""
            end
        end
        if img ~= "" then
            local bg = new("ImageLabel", {
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                Image = img,
                ImageTransparency = CONFIG.BgTransparency,
                ScaleType = Enum.ScaleType.Crop,
                ZIndex = 1,
            }, main)
            corner(12, bg)
        end
    end
    new("Frame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = CONFIG.BgDark,
        BorderSizePixel = 0,
        ZIndex = 2,
    }, main)
end

-- dòng 1: tiêu đề (kéo được)
local title = new("TextButton", {
    Size = UDim2.new(1, 0, 0, 40),
    BackgroundColor3 = COLOR.Panel,
    BackgroundTransparency = 0.15,
    AutoButtonColor = false,
    Text = "",
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 3,
}, main)
corner(12, title)

new("TextLabel", {
    Size = UDim2.new(1, -34, 1, 0),
    Position = UDim2.fromOffset(14, 0),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 13.5,
    TextColor3 = COLOR.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Hop Server Ít Người",
    ZIndex = 4,
}, title)

local dot = new("Frame", {
    Size = UDim2.fromOffset(9, 9),
    Position = UDim2.new(1, -20, 0.5, -4.5),
    BackgroundColor3 = COLOR.Dim,
    BorderSizePixel = 0,
    ZIndex = 4,
}, title)
corner(9, dot)

-- kéo menu
do
    local dragging, dragStart, startPos = false, nil, nil
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = main.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then dragging = false end
            end)
        end
    end)
    UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch) then
            local d = input.Position - dragStart
            main.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X,
                startPos.Y.Scale, startPos.Y.Offset + d.Y
            )
        end
    end)
end

-- nút
local function makeButton(text, y)
    local b = new("TextButton", {
        Size = UDim2.new(1, -20, 0, 32),
        Position = UDim2.fromOffset(10, y),
        BackgroundColor3 = COLOR.Row,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Enum.Font.GothamMedium,
        TextSize = 12.5,
        TextColor3 = COLOR.Text,
        Text = text,
        ZIndex = 3,
    }, main)
    corner(8, b)
    return b
end

-- dòng 2: auto hop
local autoBtn = makeButton("Auto Hop Server Ít Người", 48)
local autoDot = new("Frame", {
    Size = UDim2.fromOffset(8, 8),
    Position = UDim2.new(1, -18, 0.5, -4),
    BackgroundColor3 = COLOR.Dim,
    BorderSizePixel = 0,
    ZIndex = 4,
}, autoBtn)
corner(8, autoDot)

-- dòng 3: list server
local listBtn = makeButton("List Server Ít Người", 86)

-- dòng 4: discord
local discordBtn = makeButton("Server Discord của tôi", 124)

-- status
local statusLabel = new("TextLabel", {
    Size = UDim2.new(1, -20, 0, 34),
    Position = UDim2.fromOffset(10, 158),
    BackgroundTransparency = 1,
    Font = Enum.Font.Gotham,
    TextSize = 11,
    TextWrapped = true,
    TextXAlignment = Enum.TextXAlignment.Left,
    TextYAlignment = Enum.TextYAlignment.Top,
    TextColor3 = COLOR.Dim,
    Text = "Sẵn sàng.",
    ZIndex = 3,
}, main)

setStatus = function(text, color)
    statusLabel.Text = tostring(text)
    statusLabel.TextColor3 = color or COLOR.Dim
end

-- job info nhỏ (debug)
task.spawn(function()
    while gui.Parent do
        task.wait(3)
        pcall(function()
            statusLabel.Text = statusLabel.Text -- giữ nguyên
        end)
    end
end)

-- ================== LIST PANEL ==================
local listPanel = new("Frame", {
    Size = UDim2.fromOffset(232, 300),
    Position = UDim2.new(1, -252, 0, 300),
    BackgroundColor3 = COLOR.Bg,
    BorderSizePixel = 0,
    Visible = false,
    ZIndex = 10,
}, gui)
corner(12, listPanel)
new("UIStroke", { Color = Color3.fromRGB(60, 60, 88), Thickness = 1 }, listPanel)

new("TextLabel", {
    Size = UDim2.new(1, -40, 0, 32),
    Position = UDim2.fromOffset(12, 4),
    BackgroundTransparency = 1,
    Font = Enum.Font.GothamBold,
    TextSize = 12.5,
    TextColor3 = COLOR.Text,
    TextXAlignment = Enum.TextXAlignment.Left,
    Text = "Server ít người",
    ZIndex = 11,
}, listPanel)

local listClose = new("TextButton", {
    Size = UDim2.fromOffset(26, 26),
    Position = UDim2.new(1, -32, 0, 6),
    BackgroundColor3 = Color3.fromRGB(48, 48, 66),
    BorderSizePixel = 0,
    Font = Enum.Font.GothamBold,
    TextSize = 14,
    TextColor3 = COLOR.Text,
    Text = "×",
    ZIndex = 11,
}, listPanel)
corner(6, listClose)

local scroll = new("ScrollingFrame", {
    Size = UDim2.new(1, -16, 1, -46),
    Position = UDim2.fromOffset(8, 38),
    BackgroundTransparency = 1,
    BorderSizePixel = 0,
    ScrollBarThickness = 4,
    ScrollBarImageColor3 = COLOR.Accent,
    CanvasSize = UDim2.new(0, 0, 0, 0),
    ZIndex = 11,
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
        ZIndex = 12,
    }, scroll)

    task.spawn(function()
        local servers = getServers()
        clearScroll()

        if #servers == 0 then
            new("TextLabel", {
                Size = UDim2.new(1, 0, 0, 60),
                BackgroundTransparency = 1,
                Font = Enum.Font.Gotham,
                TextSize = 12,
                TextColor3 = COLOR.Red,
                Text = "Không lấy được danh sách server.",
                LayoutOrder = 1,
                ZIndex = 12,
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
            local full = (type(mx) == "number" and mx > 0 and p >= mx)

            local row = new("TextButton", {
                Size = UDim2.new(1, -8, 0, 32),
                BackgroundColor3 = COLOR.Row,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Font = Enum.Font.GothamMedium,
                TextSize = 11.5,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextColor3 = full and COLOR.Dim or ((p <= 3) and COLOR.Green or COLOR.Text),
                Text = string.format("  %d/%s người   •   %s",
                    p, tostring(mx), tostring(s.id):sub(1, 10)),
                LayoutOrder = count,
                ZIndex = 12,
            }, scroll)
            corner(6, row)

            row.MouseButton1Click:Connect(function()
                if full then
                    setStatus("Server này đầy rồi, chọn dòng khác.", COLOR.Red)
                    return
                end
                row.Text = "  Đang vào server..."
                local ok, info = doHopTo(s)
                if not ok then
                    row.Text = string.format("  %d/%s người   •   fail", p, tostring(mx))
                    setStatus("Không vào được: " .. tostring(info):sub(1, 90), COLOR.Red)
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

listClose.MouseButton1Click:Connect(function() listPanel.Visible = false end)
listBtn.MouseButton1Click:Connect(function()
    listPanel.Visible = not listPanel.Visible
    if listPanel.Visible then buildList() end
end)

-- ================== DISCORD ==================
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

-- ================== BẮT LỖI TELEPORT ==================
TeleportService.TeleportInitFailed:Connect(function(plr, result, message)
    if plr ~= player then return end
    hopping = false
    setStatus("Teleport fail: " .. tostring(result) .. " - " .. tostring(message):sub(1, 60), COLOR.Red)
end)

-- ================== AUTO HOP ==================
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
            local list = pickCandidates(CONFIG.MaxPlayers)
            if #list == 0 then list = pickCandidates(CONFIG.MaxPlayers + 4) end
            if #list == 0 then list = pickCandidates(CONFIG.MaxPlayers + 10) end

            if #list == 0 then
                setStatus("Không có server nào, thử lại sau " .. CONFIG.Delay .. "s", COLOR.Red)
                task.wait(CONFIG.Delay + 2)
            else
                local moved = false
                local n = math.min(#list, CONFIG.MaxTryPerHop)
                for i = 1, n do
                    if not autoRunning then return end
                    local ok, info = doHopTo(list[i])
                    if ok then
                        moved = true
                        break
                    end
                    setStatus("Thử " .. i .. "/" .. n .. " fail: " .. tostring(info):sub(1, 60), COLOR.Red)
                    task.wait(1.5)
                end
                if not moved then
                    setStatus("Thử " .. n .. " server đều fail. Thử lại sau " .. CONFIG.Delay .. "s", COLOR.Red)
                    task.wait(CONFIG.Delay)
                end
            end
        end
    end)
end)

setStatus("Sẵn sàng. Bấm Auto để săn server trống.")

Nếu vẫn không nhảy, dòng status sẽ nói rõ lý do  bạn gửi mình đúng câu đó là mình biết bệnh:

- Teleport bị chặn: Async[...] Instance[...] → executor của bạn chặn TeleportService → đổi executor (Delta bản mới / Solara / Wave)
- gọi TeleportAsync nhưng không chuyển server → gọi được nhưng game chặn, thường do anti-cheat Blox Fruit log hop quá nhanh → tăng Delay lên 8-10
- Teleport fail: GameFull → server đầy, script tự thử server khác là xong
- Teleport fail: Unauthorized / TeleportFailed → Blox Fruit chặn teleport từ script, phải dùng cách "rejoin random" (RandomFallback = true đã bật sẵn)

Thử rồi báo mình dòng status hiện gì nhé 👍