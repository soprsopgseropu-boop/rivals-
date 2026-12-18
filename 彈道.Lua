local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local lp = Players.LocalPlayer
local PlayerGui = lp:WaitForChild("PlayerGui")

pcall(function() local o = CoreGui:FindFirstChild("BulletTrailPanel") if o then o:Destroy() end end)
pcall(function() local o = PlayerGui:FindFirstChild("BulletTrailPanel") if o then o:Destroy() end end)

local T = {
    enabled = false,
    style = "gradient",
    lifetime = 1.0,
    opacity = 100,
    thickness = 0.12,
    colorA = Color3.fromRGB(56, 189, 248),
    colorB = Color3.fromRGB(232, 121, 249),
    colorRatio = 50,
    rp = RaycastParams.new(),
    lastAmmo = nil,
    lastItem = nil,
    fx = nil,
    lastShot = 0,
}
T.rp.FilterType = Enum.RaycastFilterType.Exclude
T.rp.RespectCanCollide = false

local FC
pcall(function()
    local ps = lp:FindFirstChild("PlayerScripts")
    local ctrls = ps and ps:FindFirstChild("Controllers")
    local mod = ctrls and ctrls:FindFirstChild("FighterController")
    if mod then FC = require(mod) end
end)

local function lerpHue(h1, h2, t)
    local diff = (h2 - h1) % 1
    if diff > 0.5 then diff = diff - 1 end
    local h = (h1 + diff * t) % 1
    if h < 0 then h = h + 1 end
    return h
end

local function lerpColorSmooth(a, b, t)
    t = math.clamp(t, 0, 1)
    local h1, s1, v1 = a:ToHSV()
    local h2, s2, v2 = b:ToHSV()
    return Color3.fromHSV(lerpHue(h1, h2, t), s1 + (s2 - s1) * t, v1 + (v2 - v1) * t)
end

local function mixColor(t)
    t = math.clamp(t, 0, 1)
    local r = math.clamp(T.colorRatio / 100, 0.01, 0.99)
    local k
    if t <= r then
        k = (t / r) * 0.5
    else
        k = 0.5 + ((t - r) / (1 - r)) * 0.5
    end
    return lerpColorSmooth(T.colorA, T.colorB, k)
end

local function perp(d)
    local u = Vector3.new(0, 1, 0)
    if math.abs(d:Dot(u)) > 0.99 then u = Vector3.new(1, 0, 0) end
    local right = d:Cross(u).Unit
    return d:Cross(right).Unit
end

local function fxRoot()
    if T.fx and T.fx.Parent then return T.fx end
    for _, v in ipairs(Workspace:GetChildren()) do
        if v.Name == "_TrailPanelFX" then v:Destroy() end
    end
    local f = Instance.new("Folder")
    f.Name = "_TrailPanelFX"
    f.Parent = Workspace
    T.fx = f
    return f
end

local function makeFilter()
    local f = {}
    if lp.Character then table.insert(f, lp.Character) end
    if T.fx and T.fx.Parent then table.insert(f, T.fx) end
    return f
end

local function beam(p0, p1, col, th, c)
    local l = (p1 - p0).Magnitude
    if l < 0.02 then return end
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.Material = Enum.Material.Neon
    p.Color = col
    p.Transparency = 1 - T.opacity / 100
    p.Size = Vector3.new(th, th, l)
    p.CFrame = CFrame.lookAt((p0 + p1) * 0.5, p1)
    p.Parent = c
end

local function drawTrail(origin, hitPos)
    local style = T.style
    local dist = (hitPos - origin).Magnitude
    if dist < 0.2 then return end

    local folder = Instance.new("Folder")
    folder.Parent = fxRoot()

    local segs = math.clamp(math.floor(dist / 1.2), 16, 72)
    local sz = math.max(0.08, T.thickness * 2.2)

    if style == "orb" then
        local steps = math.clamp(math.floor(dist / 1.5), 12, 50)
        for i = 1, steps do
            local t = (i - 1) / math.max(steps - 1, 1)
            local pos = origin:Lerp(hitPos, t)
            local p = Instance.new("Part")
            p.Shape = Enum.PartType.Ball
            p.Anchored = true
            p.CanCollide = false
            p.CanQuery = false
            p.CanTouch = false
            p.Material = Enum.Material.Neon
            p.Color = mixColor(t)
            p.Transparency = 1 - T.opacity / 100
            p.Size = Vector3.new(sz, sz, sz)
            p.Position = pos
            p.Parent = folder
        end
    else
        for i = 1, segs do
            local t0 = (i - 1) / segs
            local t1 = i / segs
            local tm = (t0 + t1) * 0.5
            local p0 = origin:Lerp(hitPos, t0)
            local p1 = origin:Lerp(hitPos, t1)
            local segLen = (p1 - p0).Magnitude
            if segLen >= 0.02 then
                local dir = (p1 - p0).Unit
                local pp = perp(dir)
                local col = mixColor(tm)

                if style == "gradient" then
                    beam(p0, p1, col, T.thickness, folder)
                elseif style == "lightning" then
                    local sub = math.clamp(math.floor(segLen / 1.5), 1, 4)
                    local prev = p0
                    local amp = math.clamp(segLen * 0.15, 0.04, 0.4)
                    for k = 1, sub do
                        local tt = k / sub
                        local target = p0:Lerp(p1, tt)
                        local cur = target + pp * ((math.random() * 2 - 1) * amp)
                        beam(prev, cur, mixColor(t0 + (t1 - t0) * (k / sub)), T.thickness * 1.05, folder)
                        prev = cur
                    end
                elseif style == "plasma" then
                    local th = T.thickness * (0.65 + math.sin(tm * math.pi) * 1.25)
                    beam(p0, p1, col, th, folder)
                elseif style == "ribbon" then
                    local w0 = pp * (math.sin(t0 * math.pi * 6) * 0.22)
                    local w1 = pp * (math.sin(t1 * math.pi * 6) * 0.22)
                    beam(p0 + w0, p1 + w1, col, T.thickness * 0.85, folder)
                    beam(p0 - w0, p1 - w1, col, T.thickness * 0.85, folder)
                elseif style == "dual" then
                    local off = pp * 0.25
                    beam(p0 + off, p1 + off, col, T.thickness * 0.85, folder)
                    beam(p0 - off, p1 - off, col, T.thickness * 0.85, folder)
                elseif style == "spiral" then
                    local ang0 = t0 * math.pi * 6
                    local ang1 = t1 * math.pi * 6
                    local r0 = 0.25 * math.sin(t0 * math.pi)
                    local r1 = 0.25 * math.sin(t1 * math.pi)
                    local sp0 = p0 + pp * math.cos(ang0) * r0 + dir:Cross(pp) * math.sin(ang0) * r0
                    local sp1 = p1 + pp * math.cos(ang1) * r1 + dir:Cross(pp) * math.sin(ang1) * r1
                    beam(sp0, sp1, col, T.thickness * 0.8, folder)
                elseif style == "rainbow" then
                    local h1 = T.colorA:ToHSV()
                    local h2 = T.colorB:ToHSV()
                    local hh = lerpHue(h1, h2, tm)
                    beam(p0, p1, Color3.fromHSV(hh, 1, 1), T.thickness, folder)
                else
                    beam(p0, p1, col, T.thickness, folder)
                end
            end
        end
    end

    local start = tick()
    task.spawn(function()
        local life = math.max(T.lifetime, 0.1)
        local base = 1 - T.opacity / 100
        while tick() - start < life and folder.Parent do
            local k = (tick() - start) / life
            local a = base + k * (1 - base)
            for _, p in ipairs(folder:GetChildren()) do
                if p:IsA("BasePart") then p.Transparency = a end
            end
            RunService.Heartbeat:Wait()
        end
        if folder.Parent then folder:Destroy() end
    end)
end

local function findMuzzle(ch, cam)
    local muzzle = nil
    local function scan(container)
        if not container or muzzle then return end
        for _, d in ipairs(container:GetDescendants()) do
            if d:IsA("Attachment") or d:IsA("BasePart") then
                local n = d.Name:lower()
                if n:find("muzzle") or n:find("barrel") or n:find("firepoint") or n:find("guntip") or n:find("槍口") then
                    muzzle = d.Position
                    return
                end
            end
        end
    end
    scan(ch)
    if not muzzle and cam then
        for _, c in ipairs(cam:GetChildren()) do
            if c:IsA("Model") then scan(c) end
        end
    end
    if not muzzle then
        local head = ch:FindFirstChild("Head")
        local root = ch:FindFirstChild("HumanoidRootPart")
        if head then
            muzzle = head.Position + head.CFrame.LookVector * 1.5
        elseif root then
            muzzle = root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 1.5
        end
    end
    return muzzle
end

local function doShot()
    if not T.enabled then return end
    local now = tick()
    if now - T.lastShot < 0.04 then return end
    T.lastShot = now

    local ch = lp.Character
    local cam = Workspace.CurrentCamera
    if not ch or not cam then return end

    local muzzle = findMuzzle(ch, cam)
    if not muzzle then return end

    local vp = cam.ViewportSize
    local ray = cam:ViewportPointToRay(vp.X / 2, vp.Y / 2)
    T.rp.FilterDescendantsInstances = makeFilter()
    local res = Workspace:Raycast(ray.Origin, ray.Direction * 2000, T.rp)
    local hitPos = res and res.Position or (ray.Origin + ray.Direction * 2000)

    if (hitPos - muzzle).Magnitude < 0.3 then return end
    drawTrail(muzzle, hitPos)
end

pcall(function()
    if hookmetamethod and checkcaller and getnamecallmethod then
        local old
        old = hookmetamethod(game, "__namecall", function(self, ...)
            if not checkcaller() and getnamecallmethod() == "FireServer" and typeof(self) == "Instance" then
                local n = self.Name:lower()
                if n:find("useitem") or n:find("attack") or n:find("shoot") or n:find("fire") then
                    task.defer(doShot)
                end
            end
            return old(self, ...)
        end)
    end
end)

RunService.Heartbeat:Connect(function()
    if not T.enabled then return end
    if not FC then return end
    local okLF, lf = pcall(function() return FC.LocalFighter end)
    if not okLF or not lf then return end
    local okItem, item = pcall(function() return lf.EquippedItem end)
    if not okItem or not item then return end

    if item ~= T.lastItem then
        T.lastItem = item
        T.lastAmmo = nil
    end

    local okAmmo, ammo = pcall(function() return item:Get("Ammo") end)
    if not okAmmo then
        okAmmo, ammo = pcall(function() return item.Data and item.Data.Ammo end)
    end
    if okAmmo and type(ammo) == "number" then
        if T.lastAmmo and ammo < T.lastAmmo then
            doShot()
        end
        T.lastAmmo = ammo
    end
end)

local hookedTools = {}
local function hookTool(tool)
    if hookedTools[tool] then return end
    hookedTools[tool] = true
    tool.Activated:Connect(function()
        if T.enabled then doShot() end
    end)
end
local function scanChar(ch)
    if not ch then return end
    for _, v in ipairs(ch:GetChildren()) do
        if v:IsA("Tool") then hookTool(v) end
    end
    ch.ChildAdded:Connect(function(v)
        if v:IsA("Tool") then hookTool(v) end
    end)
end
if lp.Character then scanChar(lp.Character) end
lp.CharacterAdded:Connect(scanChar)

local W = Color3.new(1, 1, 1)
local BK = Color3.new(0, 0, 0)
local ELc = Color3.fromRGB(34, 34, 34)
local GR = Color3.fromRGB(150, 150, 150)

local gui = Instance.new("ScreenGui")
gui.Name = "BulletTrailPanel"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
if not pcall(function() gui.Parent = CoreGui end) then gui.Parent = PlayerGui end

local function N(c, p, par)
    local o = Instance.new(c)
    for k, v in pairs(p) do o[k] = v end
    o.Parent = par
    return o
end

local function rc(o, r) N("UICorner", {CornerRadius = UDim.new(0, r)}, o) end

local function stroke(o, col, tr, th)
    N("UIStroke", {
        Color = col or GR,
        Thickness = th or 1,
        Transparency = tr or 0.5,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end

local holder = N("Frame", {
    Size = UDim2.fromOffset(236, 304),
    Position = UDim2.fromOffset(30, 120),
    BackgroundColor3 = Color3.fromRGB(20, 20, 20),
    BorderSizePixel = 0,
    Active = true,
    ZIndex = 2,
}, gui)
rc(holder, 8)
stroke(holder, GR, 0.35, 1.2)

local titleBar = N("Frame", {
    Size = UDim2.new(1, 0, 0, 26),
    BackgroundColor3 = Color3.fromRGB(28, 28, 28),
    BorderSizePixel = 0,
    Active = true,
    ZIndex = 3,
}, holder)
rc(titleBar, 8)

N("TextLabel", {
    Size = UDim2.new(1, -32, 1, 0),
    Position = UDim2.fromOffset(10, 0),
    BackgroundTransparency = 1,
    Text = "彈道顯示",
    TextColor3 = W,
    TextSize = 12,
    Font = Enum.Font.GothamBold,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4,
}, titleBar)

local closeBtn = N("TextButton", {
    Size = UDim2.fromOffset(20, 18),
    Position = UDim2.new(1, -24, 0.5, -9),
    BackgroundColor3 = ELc,
    Text = "X",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.GothamBold,
    AutoButtonColor = false,
    BorderSizePixel = 0,
    ZIndex = 5,
}, titleBar)
rc(closeBtn, 4)
stroke(closeBtn, GR, 0.5, 1)

local toggleRow = N("Frame", {
    Size = UDim2.new(1, -16, 0, 24),
    Position = UDim2.fromOffset(8, 32),
    BackgroundTransparency = 1,
    ZIndex = 4,
}, holder)

local toggleBox = N("TextButton", {
    Size = UDim2.fromOffset(16, 16),
    Position = UDim2.new(0, 2, 0.5, -8),
    BackgroundColor3 = ELc,
    Text = "",
    AutoButtonColor = false,
    BorderSizePixel = 0,
    ZIndex = 5,
}, toggleRow)
rc(toggleBox, 4)
stroke(toggleBox, GR, 0.5, 1)

N("TextLabel", {
    Size = UDim2.new(1, -26, 1, 0),
    Position = UDim2.new(0, 24, 0, 0),
    BackgroundTransparency = 1,
    Text = "彈道顯示",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 5,
}, toggleRow)

local function makeColorRow(yPos, labelText, initColor)
    local row = N("Frame", {
        Size = UDim2.new(1, -16, 0, 24),
        Position = UDim2.fromOffset(8, yPos),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, holder)

    local btn = N("TextButton", {
        Size = UDim2.new(1, -72, 1, 0),
        BackgroundColor3 = ELc,
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, row)
    rc(btn, 4)
    stroke(btn, GR, 0.5, 1)

    local sw = N("Frame", {
        Size = UDim2.fromOffset(16, 16),
        Position = UDim2.fromOffset(4, 4),
        BackgroundColor3 = initColor,
        BorderSizePixel = 0,
        ZIndex = 6,
    }, btn)
    rc(sw, 3)
    stroke(sw, W, 0.2, 1)

    local txt = N("TextLabel", {
        Size = UDim2.new(1, -24, 1, 0),
        Position = UDim2.fromOffset(24, 0),
        BackgroundTransparency = 1,
        Text = labelText,
        TextColor3 = W,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 6,
    }, btn)

    local ratioBox = N("Frame", {
        Size = UDim2.fromOffset(64, 24),
        Position = UDim2.new(1, -64, 0.5, -12),
        BackgroundColor3 = Color3.fromRGB(26, 26, 26),
        BorderSizePixel = 0,
        ZIndex = 5,
    }, row)
    rc(ratioBox, 4)
    stroke(ratioBox, GR, 0.5, 1)

    local ratioTxt = N("TextBox", {
        Size = UDim2.new(1, -16, 1, 0),
        Position = UDim2.fromOffset(2, 0),
        BackgroundTransparency = 1,
        Text = "50%",
        TextColor3 = W,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        ClearTextOnFocus = false,
        ZIndex = 6,
    }, ratioBox)

    N("TextLabel", {
        Size = UDim2.fromOffset(12, 1),
        Position = UDim2.new(1, -14, 0, 0),
        BackgroundTransparency = 1,
        Text = "%",
        TextColor3 = GR,
        TextSize = 10,
        Font = Enum.Font.GothamBold,
        ZIndex = 6,
    }, ratioBox)

    return row, btn, sw, txt, ratioTxt
end

local startRow, startBtn, startSw, startTxt, ratioATxt = makeColorRow(60, "起始顏色", T.colorA)
local endRow, endBtn, endSw, endTxt, ratioBTxt = makeColorRow(88, "結束顏色", T.colorB)

local styleBtn = N("TextButton", {
    Size = UDim2.new(1, -16, 0, 24),
    Position = UDim2.fromOffset(8, 116),
    BackgroundColor3 = ELc,
    Text = "樣式：漸變光束",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.GothamBold,
    AutoButtonColor = false,
    BorderSizePixel = 0,
    ZIndex = 4,
}, holder)
rc(styleBtn, 4)
stroke(styleBtn, GR, 0.5, 1)

N("TextLabel", {
    Size = UDim2.new(1, -16, 0, 14),
    Position = UDim2.fromOffset(10, 144),
    BackgroundTransparency = 1,
    Text = "線粗細",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4,
}, holder)

local function makeSlider(yPos, mn, mx, iv, st, dc, suf, fn)
    local holderRow = N("Frame", {
        Size = UDim2.new(1, -16, 0, 28),
        Position = UDim2.fromOffset(8, yPos),
        BackgroundTransparency = 1,
        ZIndex = 4,
    }, holder)

    local vb = N("TextBox", {
        Size = UDim2.fromOffset(50, 16),
        Position = UDim2.new(1, -52, 0, 0),
        BackgroundColor3 = ELc,
        TextColor3 = W,
        TextSize = 11,
        ClearTextOnFocus = true,
        Font = Enum.Font.GothamBold,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, holderRow)
    rc(vb, 4)
    stroke(vb, GR, 0.5, 1)

    local tr = N("Frame", {
        Size = UDim2.new(1, -4, 0, 6),
        Position = UDim2.fromOffset(2, 19),
        BackgroundColor3 = ELc,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, holderRow)
    rc(tr, 3)
    stroke(tr, GR, 0.6, 1)

    local fl = N("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = W,
        BorderSizePixel = 0,
        ZIndex = 5,
    }, tr)
    rc(fl, 3)

    local kn = N("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = W,
        BorderSizePixel = 0,
        ZIndex = 6,
    }, tr)
    rc(kn, 6)
    stroke(kn, GR, 0.2, 1.5)

    local cur = iv
    local function show(v)
        cur = v
        local r = math.clamp((v - mn) / (mx - mn), 0, 1)
        fl.Size = UDim2.new(r, 0, 1, 0)
        kn.Position = UDim2.new(r, 0, 0.5, 0)
        vb.Text = string.format("%." .. dc .. "f", v) .. (suf or "")
    end
    local function set(v)
        v = math.clamp(math.floor(v / st + 0.5) * st, mn, mx)
        show(v)
        fn(v)
    end
    show(iv)

    vb.FocusLost:Connect(function()
        local n = tonumber((vb.Text:gsub("[^%d%.]", "")))
        if n then set(n) else show(cur) end
    end)

    local dr = false
    tr.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
            dr = true
            local p = math.clamp((i.Position.X - tr.AbsolutePosition.X) / math.max(tr.AbsoluteSize.X, 1), 0, 1)
            set(mn + (mx - mn) * p)
        end
    end)
    UIS.InputChanged:Connect(function(i)
        if dr and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local p = math.clamp((i.Position.X - tr.AbsolutePosition.X) / math.max(tr.AbsoluteSize.X, 1), 0, 1)
            set(mn + (mx - mn) * p)
        end
    end)
    UIS.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dr = false
        end
    end)

    return {set = show}
end

makeSlider(160, 0.04, 0.6, 0.12, 0.02, 2, "", function(v) T.thickness = v end)

N("TextLabel", {
    Size = UDim2.new(1, -16, 0, 14),
    Position = UDim2.fromOffset(10, 194),
    BackgroundTransparency = 1,
    Text = "透明度 %",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4,
}, holder)

makeSlider(210, 5, 100, 100, 5, 0, "%", function(v) T.opacity = v end)

N("TextLabel", {
    Size = UDim2.new(1, -16, 0, 14),
    Position = UDim2.fromOffset(10, 244),
    BackgroundTransparency = 1,
    Text = "顯示時間 (秒)",
    TextColor3 = W,
    TextSize = 11,
    Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left,
    ZIndex = 4,
}, holder)

makeSlider(260, 0.2, 5, 1.0, 0.1, 1, "s", function(v) T.lifetime = v end)

local function setRatio(v)
    v = math.clamp(math.floor(v + 0.5), 0, 100)
    T.colorRatio = v
    ratioATxt.Text = v .. "%"
    ratioBTxt.Text = (100 - v) .. "%"
end

ratioATxt.FocusLost:Connect(function()
    local n = tonumber((ratioATxt.Text:gsub("[^%d%.]", "")))
    if n then setRatio(n) else setRatio(T.colorRatio) end
end)
ratioBTxt.FocusLost:Connect(function()
    local n = tonumber((ratioBTxt.Text:gsub("[^%d%.]", "")))
    if n then setRatio(100 - n) else setRatio(T.colorRatio) end
end)

local STYLES = {
    {"gradient", "漸變光束"},
    {"lightning", "閃電"},
    {"plasma", "電漿"},
    {"ribbon", "波浪絲帶"},
    {"orb", "能量球串"},
    {"spiral", "螺旋光束"},
    {"dual", "雙光束"},
    {"rainbow", "彩虹過渡"},
}

local function styleName()
    for _, s in ipairs(STYLES) do
        if s[1] == T.style then return s[2] end
    end
    return T.style
end

local function closePopups()
    for _, n in ipairs({"ColorPicker", "StyleList"}) do
        local o = gui:FindFirstChild(n)
        if o then o:Destroy() end
    end
end

local function openPicker(title, init, onPick)
    closePopups()
    local pk = N("Frame", {
        Name = "ColorPicker",
        Size = UDim2.fromOffset(230, 300),
        Position = UDim2.fromOffset(270, 100),
        BackgroundColor3 = Color3.fromRGB(20, 20, 20),
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 100,
    }, gui)
    rc(pk, 10)
    stroke(pk, GR, 0.3, 1.2)

    N("TextLabel", {
        Size = UDim2.new(1, -44, 0, 24),
        Position = UDim2.fromOffset(10, 4),
        BackgroundTransparency = 1,
        Text = title,
        TextColor3 = W,
        TextSize = 13,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left,
        ZIndex = 101,
    }, pk)

    local x = N("TextButton", {
        Size = UDim2.fromOffset(24, 22),
        Position = UDim2.new(1, -30, 0, 4),
        BackgroundColor3 = ELc,
        Text = "X",
        TextColor3 = W,
        TextSize = 11,
        Font = Enum.Font.GothamBold,
        AutoButtonColor = false,
        BorderSizePixel = 0,
        ZIndex = 120,
    }, pk)
    rc(x, 4)
    stroke(x, GR, 0.5, 1)
    x.MouseButton1Click:Connect(function() pk:Destroy() end)

    local h, s, v = init:ToHSV()
    local RS = 196
    local ring = N("Frame", {
        Size = UDim2.fromOffset(RS, RS),
        Position = UDim2.fromOffset(17, 34),
        BackgroundTransparency = 1,
        Active = true,
        ZIndex = 102,
    }, pk)
    local th = 16
    local rad = RS / 2 - th / 2
    local cen = Vector2.new(RS / 2, RS / 2)
    for i = 0, 71 do
        local a = i / 72 * math.pi * 2
        local sg = N("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(th + 2, th + 2),
            Position = UDim2.fromOffset(cen.X + math.cos(a) * rad, cen.Y + math.sin(a) * rad),
            BackgroundColor3 = Color3.fromHSV(i / 72, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 103,
        }, ring)
        rc(sg, th)
    end

    local rd = N("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = W,
        BorderSizePixel = 0,
        ZIndex = 112,
    }, ring)
    rc(rd, 7)
    stroke(rd, BK, 0, 1.5)

    local SZ = 100
    local sv = N("Frame", {
        Size = UDim2.fromOffset(SZ, SZ),
        Position = UDim2.fromOffset(48, 48),
        BackgroundColor3 = Color3.fromHSV(h, 1, 1),
        BorderSizePixel = 0,
        Active = true,
        ZIndex = 106,
    }, ring)
    local wh = N("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = W, BorderSizePixel = 0, ZIndex = 107}, sv)
    N("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0),
            NumberSequenceKeypoint.new(1, 1),
        }),
    }, wh)
    local bk = N("Frame", {Size = UDim2.fromScale(1, 1), BackgroundColor3 = BK, BorderSizePixel = 0, ZIndex = 108}, sv)
    N("UIGradient", {
        Rotation = 90,
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(1, 0),
        }),
    }, bk)
    local sd = N("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(12, 12),
        BackgroundTransparency = 1,
        ZIndex = 113,
    }, sv)
    rc(sd, 6)
    stroke(sd, W, 0, 2)

    local pv = N("Frame", {
        Size = UDim2.new(1, -20, 0, 22),
        Position = UDim2.new(0, 10, 1, -30),
        BackgroundColor3 = init,
        BorderSizePixel = 0,
        ZIndex = 102,
    }, pk)
    rc(pv, 5)
    stroke(pv, GR, 0.4, 1)

    local function upd()
        local c = Color3.fromHSV(h, s, v)
        sv.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        sd.Position = UDim2.fromScale(s, 1 - v)
        local a = h * math.pi * 2
        rd.Position = UDim2.fromOffset(cen.X + math.cos(a) * rad, cen.Y + math.sin(a) * rad)
        rd.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        pv.BackgroundColor3 = c
        onPick(c)
    end
    upd()

    local mode = nil
    local function isP(i) return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 end
    local function isM(i) return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement end
    local function hand(i)
        if mode == "sv" then
            s = math.clamp((i.Position.X - sv.AbsolutePosition.X) / SZ, 0, 1)
            v = 1 - math.clamp((i.Position.Y - sv.AbsolutePosition.Y) / SZ, 0, 1)
        elseif mode == "ring" then
            local rel = Vector2.new(i.Position.X, i.Position.Y) - ring.AbsolutePosition - cen
            local a = math.atan2(rel.Y, rel.X)
            if a < 0 then a += math.pi * 2 end
            h = a / (math.pi * 2)
        else return end
        upd()
    end
    sv.InputBegan:Connect(function(i) if isP(i) then mode = "sv" hand(i) end end)
    ring.InputBegan:Connect(function(i) if isP(i) and mode == nil then mode = "ring" hand(i) end end)
    local c1 = UIS.InputChanged:Connect(function(i) if mode and isM(i) then hand(i) end end)
    local c2 = UIS.InputEnded:Connect(function(i) if isP(i) then mode = nil end end)
    pk.Destroying:Connect(function() c1:Disconnect() c2:Disconnect() end)
end

local function refreshUI()
    if T.enabled then
        toggleBox.BackgroundColor3 = W
        toggleBox.Text = "✓"
        toggleBox.TextColor3 = BK
        toggleBox.TextSize = 11
        toggleBox.Font = Enum.Font.GothamBold
    else
        toggleBox.BackgroundColor3 = ELc
        toggleBox.Text = ""
    end
    startSw.BackgroundColor3 = T.colorA
    endSw.BackgroundColor3 = T.colorB
    ratioATxt.Text = T.colorRatio .. "%"
    ratioBTxt.Text = (100 - T.colorRatio) .. "%"
    styleBtn.Text = "樣式：" .. styleName()
end

toggleBox.MouseButton1Click:Connect(function()
    T.enabled = not T.enabled
    refreshUI()
end)

startBtn.MouseButton1Click:Connect(function()
    openPicker("起始顏色", T.colorA, function(c)
        T.colorA = c
        refreshUI()
    end)
end)

endBtn.MouseButton1Click:Connect(function()
    openPicker("結束顏色", T.colorB, function(c)
        T.colorB = c
        refreshUI()
    end)
end)

styleBtn.MouseButton1Click:Connect(function()
    if gui:FindFirstChild("StyleList") then
        closePopups()
        return
    end
    closePopups()
    local l = N("Frame", {
        Name = "StyleList",
        Size = UDim2.fromOffset(180, #STYLES * 26 + 8),
        Position = UDim2.fromOffset(270, 100),
        BackgroundColor3 = Color3.fromRGB(20, 20, 20),
        BorderSizePixel = 0,
        ZIndex = 100,
    }, gui)
    rc(l, 8)
    stroke(l, GR, 0.3, 1.2)
    for i, st in ipairs(STYLES) do
        local r = N("TextButton", {
            Size = UDim2.new(1, -8, 0, 24),
            Position = UDim2.fromOffset(4, 4 + (i - 1) * 26),
            BackgroundColor3 = st[1] == T.style and W or ELc,
            Text = st[2],
            TextColor3 = st[1] == T.style and BK or W,
            TextSize = 11,
            Font = Enum.Font.GothamBold,
            AutoButtonColor = false,
            BorderSizePixel = 0,
            ZIndex = 101,
        }, l)
        rc(r, 4)
        stroke(r, GR, 0.5, 1)
        r.MouseButton1Click:Connect(function()
            T.style = st[1]
            l:Destroy()
            refreshUI()
        end)
    end
end)

local function clearActiveTrails()
    if T.fx and T.fx.Parent then
        for _, v in ipairs(T.fx:GetChildren()) do
            if v:IsA("Folder") then v:Destroy() end
        end
    end
end

local function cleanupAll()
    T.enabled = false
    closePopups()
    clearActiveTrails()
    if T.fx then pcall(function() T.fx:Destroy() end) end
    T.fx = nil
    pcall(function() gui:Destroy() end)
    getgenv().BulletTrailStart = nil
    getgenv().BulletTrailStop = nil
    getgenv().BulletTrailDestroy = nil
end

closeBtn.MouseButton1Click:Connect(cleanupAll)

local dragging, moved = false, false
local dragStart, startPos
local holdToken = nil

titleBar.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        moved = false
        dragStart = i.Position
        startPos = holder.Position
        if holdToken then pcall(function() task.cancel(holdToken) end) end
        holdToken = task.delay(1, function()
            if dragging and not moved then cleanupAll() end
        end)
    end
end)

UIS.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
    local d = i.Position - dragStart
    if d.Magnitude < 6 then return end
    moved = true
    holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end)

UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = false
        moved = false
        if holdToken then
            pcall(function() task.cancel(holdToken) end)
            holdToken = nil
        end
    end
end)

gui.Destroying:Connect(function()
    T.enabled = false
    clearActiveTrails()
end)

getgenv().BulletTrailStart = function()
    T.enabled = true
    refreshUI()
end

getgenv().BulletTrailStop = function()
    T.enabled = false
    clearActiveTrails()
    refreshUI()
end

getgenv().BulletTrailDestroy = cleanupAll

refreshUI()