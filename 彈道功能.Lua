local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")

local lp = Players.LocalPlayer
local PlayerGui = lp:WaitForChild("PlayerGui")

pcall(function() local o = CoreGui:FindFirstChild("BulletTrail") if o then o:Destroy() end end)
pcall(function() local o = PlayerGui:FindFirstChild("BulletTrail") if o then o:Destroy() end end)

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

local function clearActiveTrails()
    if T.fx and T.fx.Parent then
        for _, v in ipairs(T.fx:GetChildren()) do
            if v:IsA("Folder") then v:Destroy() end
        end
    end
end

local function setEnabled(v)
    T.enabled = v
    if not v then clearActiveTrails() end
    if getgenv()._trailStateUpdate then getgenv()._trailStateUpdate(v) end
end

getgenv().BulletTrailStart = function() setEnabled(true) end
getgenv().BulletTrailStop = function() setEnabled(false) end
getgenv().BulletTrailState = function() return T.enabled end

local W = Color3.new(1, 1, 1)
local BK = Color3.new(0, 0, 0)
local ELc = Color3.fromRGB(34, 34, 34)
local GR = Color3.fromRGB(150, 150, 150)

local gui = Instance.new("ScreenGui")
gui.Name = "BulletTrailSwitch"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
if not pcall(function() gui.Parent = CoreGui end) then gui.Parent = PlayerGui end

local btn = Instance.new("TextButton")
btn.Size = UDim2.fromOffset(150, 44)
btn.Position = UDim2.new(0.5, -75, 0.5, -22)
btn.BackgroundColor3 = ELc
btn.TextColor3 = W
btn.TextSize = 13
btn.Font = Enum.Font.GothamBold
btn.Text = "彈道顯示：關"
btn.AutoButtonColor = false
btn.BorderSizePixel = 0
btn.Active = true
btn.Parent = gui
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", btn)
stroke.Color = GR
stroke.Thickness = 1.5
stroke.Transparency = 0.6
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

local function refresh()
    if T.enabled then
        btn.BackgroundColor3 = W
        btn.TextColor3 = BK
        btn.Text = "彈道顯示：開"
        stroke.Color = W
    else
        btn.BackgroundColor3 = ELc
        btn.TextColor3 = W
        btn.Text = "彈道顯示：關"
        stroke.Color = GR
    end
end
refresh()

getgenv()._trailStateUpdate = function()
    pcall(refresh)
end

local dragging, moved = false, false
local dragStart, startPos

btn.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        moved = false
        dragStart = i.Position
        startPos = btn.Position
    end
end)

UIS.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
    local d = i.Position - dragStart
    if d.Magnitude < 6 then return end
    moved = true
    btn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end)

UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        if dragging and not moved then
            setEnabled(not T.enabled)
            refresh()
        end
        dragging = false
    end
end)
