if getgenv and getgenv().AimScriptDestroy then
    pcall(getgenv().AimScriptDestroy)
end

local AIM_DEAD = false
local RUNNING = false

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CoreGui = game:GetService("CoreGui")
local lp = Players.LocalPlayer
local PlayerGui = lp:WaitForChild("PlayerGui")

pcall(function() local o = CoreGui:FindFirstChild("AimToggle"); if o then o:Destroy() end end)
pcall(function() local o = PlayerGui:FindFirstChild("AimToggle"); if o then o:Destroy() end end)

local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

local S = {
    range = 1000,
    fireCooldown = 0.02,
    ignoreTeam = true,
    wallClearance = 1.5,
    closeRangeClearanceSkip = 2.0,
    aimPosSmooth = 45,
    camSmooth = 40,
    rootSmooth = 30,
    pickInterval = 0.04,
    snapDist = 60.0,
}

local conns = {}
local function addConn(c) table.insert(conns, c); return c end
local function disconnectAll()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    table.clear(conns)
end

local rq = RaycastParams.new()
rq.FilterType = Enum.RaycastFilterType.Exclude
rq.RespectCanCollide = false
local playerFilter = {}
rq.FilterDescendantsInstances = playerFilter
local function syncFilter()
    playerFilter[1] = lp.Character
    rq.FilterDescendantsInstances = playerFilter
end
if lp.Character then syncFilter() end
addConn(lp.CharacterAdded:Connect(function(c)
    if AIM_DEAD then return end
    task.wait()
    playerFilter[1] = c
    rq.FilterDescendantsInstances = playerFilter
end))

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = false
local function rebuildWallFilter()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then list[#list + 1] = p.Character end
    end
    wallParams.FilterDescendantsInstances = list
end
rebuildWallFilter()

local function hm() local c = lp.Character; return c and c:FindFirstChildOfClass("Humanoid") end
local function rt() local c = lp.Character; return c and c:FindFirstChild("HumanoidRootPart") end
local function alv(c)
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not h then return false end
    return h.Health > .001 and h:GetState() ~= Enum.HumanoidStateType.Dead and c:IsDescendantOf(Workspace)
end
local function isAirborne()
    local h = hm()
    if not h then return false end
    local st = h:GetState()
    return st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall
end

local function strictRayVisible(origin, pos, targetChar)
    local dv = pos - origin
    if dv.Magnitude < 0.5 then return true end
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then return false end
    local inst = res.Instance
    return inst == targetChar or inst:IsDescendantOf(targetChar)
end

local function hasWallClearance(origin, pos)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < S.closeRangeClearanceSkip then return true end
    rebuildWallFilter()
    local res = Workspace:Raycast(origin, dv, wallParams)
    if not res then return true end
    if res.Distance < dist - S.wallClearance then return false end
    return true
end

local function headOff(head, kind)
    local sz = head.Size
    if kind == "center" then return Vector3.zero end
    if kind == "top" then return Vector3.new(0, sz.Y * 0.45, 0) end
    if kind == "top_mid" then return Vector3.new(0, sz.Y * 0.35, 0) end
    if kind == "bottom" then return Vector3.new(0, -sz.Y * 0.42, 0) end
    if kind == "left" then return Vector3.new(-sz.X * 0.42, 0, 0) end
    if kind == "right" then return Vector3.new(sz.X * 0.42, 0, 0) end
    if kind == "front" then return Vector3.new(0, 0, -sz.Z * 0.4) end
    if kind == "back" then return Vector3.new(0, 0, sz.Z * 0.4) end
    if kind == "topleft" then return Vector3.new(-sz.X * 0.35, sz.Y * 0.3, 0) end
    if kind == "topright" then return Vector3.new(sz.X * 0.35, sz.Y * 0.3, 0) end
    if kind == "botleft" then return Vector3.new(-sz.X * 0.35, -sz.Y * 0.3, 0) end
    if kind == "botright" then return Vector3.new(sz.X * 0.35, -sz.Y * 0.3, 0) end
    return Vector3.zero
end

local HEAD_ORDER = {"center","top_mid","top","left","right","bottom","topleft","topright","botleft","botright","front","back"}
local BODY_ORDER = {"UpperTorso","LowerTorso","Torso","LeftUpperArm","RightUpperArm","LeftUpperLeg","RightUpperLeg"}

local function getBestRealAimPoint(char, origin)
    if not char or not origin then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        for _, kind in ipairs(HEAD_ORDER) do
            local pos = head.Position + headOff(head, kind)
            if strictRayVisible(origin, pos, char) then
                return pos, head, true
            end
        end
    end
    for _, name in ipairs(BODY_ORDER) do
        local part = char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            if strictRayVisible(origin, part.Position, char) then
                return part.Position, part, false
            end
        end
    end
    if head and head:IsA("BasePart") then
        for _, kind in ipairs(HEAD_ORDER) do
            local pos = head.Position + headOff(head, kind)
            if strictRayVisible(origin, pos, char) then
                return pos, head, true
            end
        end
    end
    return nil, nil, false
end

local X = {
    TK = {"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    tc = setmetatable({}, {__mode="k"}),
    co = false, ct = nil,
    lk = false, sa = true,
    target = nil,
    aimPos = nil,
    lastPick = 0,
}

local function tid(p)
    local c = X.tc[p]
    local n = os.clock()
    if c and n - c[2] < .5 then return c[1] end
    local r
    if p.Team then
        r = "T:" .. p.Team.Name
    else
        local hs = {p, p.Character, p:FindFirstChild("leaderstats")}
        for _, k in ipairs(X.TK) do
            for i = 1, 3 do
                local h = hs[i]
                if h then
                    local a = h:GetAttribute(k)
                    if a ~= nil then r = k .. ":" .. tostring(a) break end
                    local o = h:FindFirstChild(k)
                    if o and o:IsA("ValueBase") then r = k .. ":" .. tostring(o.Value) break end
                end
            end
            if r then break end
        end
    end
    X.tc[p] = {r, n}
    return r
end

local function mate(m, o) return m ~= nil and tid(o) == m end

local function ok(p, m)
    if not p or p.Parent ~= Players then return false end
    if S.ignoreTeam and mate(m, p) then return false end
    local c = p.Character
    if not c then return false end
    local root = c:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    if not alv(c) then return false end
    if c:FindFirstChildOfClass("ForceField") then return false end
    local myRoot = rt()
    if not myRoot then return false end
    if (root.Position - myRoot.Position).Magnitude > S.range then return false end
    return true
end

local function pickTarget(origin)
    local m = tid(lp)
    local myRoot = rt()
    if not myRoot or not origin then return nil end
    local cands = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                cands[#cands + 1] = {
                    p = p,
                    d = (root.Position - myRoot.Position).Magnitude,
                }
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    for _, c in ipairs(cands) do
        local char = c.p.Character
        if char and alv(char) then
            local pos, part, isHead = getBestRealAimPoint(char, origin)
            if pos then
                return c.p, pos, part, isHead
            end
        end
    end
    return nil
end

local aimSmooth = { pos = nil, t = nil }

local function smoothAimPos(t, targetPos, dt)
    if not aimSmooth.pos or aimSmooth.t ~= t then
        aimSmooth.pos = targetPos
        aimSmooth.t = t
        return targetPos
    end
    if (aimSmooth.pos - targetPos).Magnitude > S.snapDist then
        aimSmooth.pos = targetPos
        return targetPos
    end
    local alpha = math.clamp(dt * S.aimPosSmooth, 0.4, 0.97)
    aimSmooth.pos = aimSmooth.pos:Lerp(targetPos, alpha)
    return aimSmooth.pos
end

local function resetAimSmooth()
    aimSmooth.pos = nil
    aimSmooth.t = nil
end

local function cown(on)
    local cam = Workspace.CurrentCamera
    if not cam then return end
    if on then
        if not X.co then X.co = true X.ct = cam.CameraType end
        if cam.CameraType ~= Enum.CameraType.Scriptable then
            cam.CameraType = Enum.CameraType.Scriptable
        end
    elseif X.co then
        X.co = false
        local ct = X.ct
        if ct == Enum.CameraType.Scriptable then ct = Enum.CameraType.Custom end
        cam.CameraType = ct or Enum.CameraType.Custom
    end
end

local function lookSmooth(cam, tp, dt)
    if not cam or not tp then return end
    local cpos = cam.CFrame.Position
    if isAirborne() then
        local r = rt()
        if r then cpos = Vector3.new(r.Position.X, r.Position.Y + 3, r.Position.Z) end
    end
    local dir = tp - cpos
    if dir.Magnitude < 0.1 then return end
    local desired = CFrame.lookAt(Vector3.zero, dir)
    local cur = cam.CFrame.Rotation
    local alpha = math.clamp(dt * S.camSmooth, 0.4, 0.98)
    cam.CFrame = CFrame.new(cpos) * cur:Lerp(desired, alpha)
end

local function fcSmooth(tp, dt)
    local r, h = rt(), hm()
    if not (r and h) then return end
    if not X.lk then
        X.lk = true
        X.sa = h.AutoRotate
    end
    if h.AutoRotate then h.AutoRotate = false end
    if isAirborne() then return end
    local p = r.Position
    local dir = Vector3.new(tp.X - p.X, 0, tp.Z - p.Z)
    if dir.Magnitude < 0.1 then return end
    local desired = CFrame.lookAt(Vector3.zero, dir)
    local cur = r.CFrame.Rotation
    local alpha = math.clamp(dt * S.rootSmooth, 0.3, 0.9)
    r.CFrame = CFrame.new(p) * cur:Lerp(desired, alpha)
end

local function rel()
    if not X.lk then return end
    X.lk = false
    local h = hm()
    if h then h.AutoRotate = X.sa end
end

local function clearAim()
    X.target, X.aimPos = nil, nil
    resetAimSmooth()
end

local function updateAim(dt)
    if AIM_DEAD or not RUNNING then
        if X.co or X.lk then rel() cown(false) end
        return
    end
    local cam = Workspace.CurrentCamera
    local myChar = lp.Character
    if not myChar or not alv(myChar) then
        clearAim(); rel() cown(false); return
    end
    local myRoot = rt()
    if not myRoot then clearAim(); rel() cown(false); return end

    local myHead = myChar:FindFirstChild("Head")
    local primaryOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)
    local headOrigin = (myHead and myHead:IsA("BasePart")) and myHead.Position or primaryOrigin

    local now = tick()
    local t = X.target
    if t and (not t.Character or not alv(t.Character)) then t = nil end
    if t and not ok(t, tid(lp)) then t = nil end

    local pos, part, isHead = nil, nil, nil
    if t then
        pos, part, isHead = getBestRealAimPoint(t.Character, primaryOrigin)
        if not pos then
            pos, part, isHead = getBestRealAimPoint(t.Character, headOrigin)
        end
    end

    if not pos then
        if now - X.lastPick > S.pickInterval then
            X.lastPick = now
            local nt, npos, npart, nhead = pickTarget(primaryOrigin)
            if not nt then
                nt, npos, npart, nhead = pickTarget(headOrigin)
            end
            if nt and npos then
                t, pos, part, isHead = nt, npos, npart, nhead
            end
        end
    end

    if t and pos then
        local smoothPos = smoothAimPos(t, pos, dt)
        X.target = t
        X.aimPos = smoothPos
        cown(true)
        lookSmooth(cam, smoothPos, dt)
        fcSmooth(smoothPos, dt)
        return
    end

    clearAim()
    rel() cown(false)
end

local reloadPauseUntil = 0
addConn(UIS.InputBegan:Connect(function(input, gameProcessed)
    if AIM_DEAD or gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.R then reloadPauseUntil = tick() + 1.8 end
end))

local rageLastFire = 0
local function tryFire()
    if AIM_DEAD or not RUNNING then return end
    if tick() < reloadPauseUntil then return end
    if tick() - rageLastFire < S.fireCooldown then return end
    if not FighterController or not FighterController.LocalFighter then return end
    local lf = FighterController.LocalFighter
    local item = lf.EquippedItem
    if not item then return end
    local myClass = (item.Info and item.Info.Class) or item.Class
    if not Util or not startEnum then return end

    if myClass == "Gun" then
        local rl = item._reload_cooldown
        if type(rl) == "number" and rl > tick() then return end
        local maxAmmo = item.Info and item.Info.MaxAmmo
        local ammoOk, ammo = pcall(item.Get, item, "Ammo")
        if not ammoOk then ammo = item.Data and item.Data.Ammo end
        if maxAmmo and ammo and ammo <= 0 then return end
    end

    local myChar = lp.Character
    if not myChar or not alv(myChar) then return end
    local myRoot = rt()
    if not myRoot then return end
    local myHead = myChar:FindFirstChild("Head")

    local primaryOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)
    local headOrigin = (myHead and myHead:IsA("BasePart")) and myHead.Position or primaryOrigin

    local t = X.target
    local curPos, curPart, isHead = nil, nil, nil

    if t and t.Character and alv(t.Character) then
        curPos, curPart, isHead = getBestRealAimPoint(t.Character, primaryOrigin)
        if not curPos then
            curPos, curPart, isHead = getBestRealAimPoint(t.Character, headOrigin)
            if curPos then primaryOrigin = headOrigin end
        end
    end

    if not curPos then
        local nt, npos, npart, nhead = pickTarget(primaryOrigin)
        if not nt then
            nt, npos, npart, nhead = pickTarget(headOrigin)
            if nt then primaryOrigin = headOrigin end
        end
        if nt and npos then
            t, curPos, curPart, isHead = nt, npos, npart, nhead
        else
            return
        end
    end

    if not t or not curPos or not t.Character then return end

    local myNewRoot = rt()
    local myNewOrigin = myNewRoot and (myNewRoot.Position + Vector3.new(0, 1.0, 0)) or primaryOrigin

    if not strictRayVisible(myNewOrigin, curPos, t.Character) then
        local hp, hpart, hhead = getBestRealAimPoint(t.Character, myNewOrigin)
        if hp then
            curPos, curPart, isHead = hp, hpart, hhead
        else
            rageLastFire = tick() + 0.01
            return
        end
    end

    if not hasWallClearance(myNewOrigin, curPos) then
        rageLastFire = tick() + 0.02
        return
    end

    X.target = t
    X.aimPos = curPos

    rageLastFire = tick()
    local aimCF = CFrame.lookAt(myNewOrigin, curPos)
    local targetCF = CFrame.new(curPos)
    local offset = Vector3.new(
        (math.random() - 0.5) * 0.0008,
        (math.random() - 0.5) * 0.0008,
        (math.random() - 0.5) * 0.0008)
    local aimedPos = curPos + offset
    local objSpace = targetCF:ToObjectSpace(CFrame.new(aimedPos))
    local head = t.Character:FindFirstChild("Head")
    local camData = {
        [utf8.char(1)] = {
            [utf8.char(0)] = Util:EncodeCFrame(aimCF),
            [utf8.char(1)] = Util:EncodeCFrame(targetCF),
            [utf8.char(2)] = head or t.Character:FindFirstChild("HumanoidRootPart") or t.Character,
            [utf8.char(3)] = Util:EncodeCFrame(objSpace),
        }
    }
    pcall(function()
        ReplicatedStorage.Remotes.Replication.Fighter.UseItem:FireServer(
            item:Get("ObjectID"), startEnum, camData, nil)
    end)
end

addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD or not RUNNING then return end
    tryFire()
end))

RunService:BindToRenderStep("PrecisionAimView", Enum.RenderPriority.Camera.Value - 1, function(dt)
    if AIM_DEAD then return end
    updateAim(dt)
end)

addConn(lp.CharacterAdded:Connect(function()
    if AIM_DEAD then return end
    clearAim()
    rel() cown(false)
end))

local gui = Instance.new("ScreenGui")
gui.Name = "AimToggle"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
if not pcall(function() gui.Parent = CoreGui end) then gui.Parent = PlayerGui end

local W = Color3.new(1, 1, 1)
local BK = Color3.new(0, 0, 0)
local ELc = Color3.fromRGB(34, 34, 34)

local holder = Instance.new("Frame")
holder.Size = UDim2.fromOffset(80, 22)
holder.Position = UDim2.new(1, -90, 0, 10)
holder.BackgroundTransparency = 1
holder.Active = true
holder.Parent = gui

local box = Instance.new("TextButton")
box.Size = UDim2.fromOffset(14, 14)
box.Position = UDim2.new(0, 2, 0.5, -7)
box.BackgroundColor3 = ELc
box.Text = ""
box.TextColor3 = BK
box.TextSize = 10
box.Font = Enum.Font.GothamBold
box.AutoButtonColor = false
box.BorderSizePixel = 0
box.Parent = holder
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 3)

local boxStroke = Instance.new("UIStroke")
boxStroke.Color = Color3.fromRGB(150, 150, 150)
boxStroke.Thickness = 1
boxStroke.Transparency = 0.5
boxStroke.Parent = box

local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -20, 1, 0)
label.Position = UDim2.new(0, 18, 0, 0)
label.BackgroundTransparency = 1
label.Text = "自瞄"
label.TextColor3 = W
label.TextSize = 11
label.Font = Enum.Font.GothamBold
label.TextXAlignment = Enum.TextXAlignment.Left
label.Parent = holder

local function refreshBox()
    if RUNNING then
        box.BackgroundColor3 = W
        box.Text = "✓"
        box.TextColor3 = BK
        boxStroke.Color = W
        boxStroke.Transparency = 0
    else
        box.BackgroundColor3 = ELc
        box.Text = ""
        boxStroke.Color = Color3.fromRGB(150, 150, 150)
        boxStroke.Transparency = 0.5
    end
end

local function startAim()
    if AIM_DEAD then return false end
    RUNNING = true
    refreshBox()
    return true
end

local function stopAim()
    RUNNING = false
    clearAim()
    pcall(rel)
    pcall(cown, false)
    reloadPauseUntil = 0
    refreshBox()
end

local dragging, dragMoved = false, false
local dragStart, startPos

box.MouseButton1Click:Connect(function()
    if dragMoved then dragMoved = false return end
    if RUNNING then stopAim() else startAim() end
end)

holder.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragMoved = false
        dragStart = i.Position
        startPos = holder.Position
    end
end)

addConn(UIS.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
    local d = i.Position - dragStart
    if d.Magnitude < 6 then return end
    dragMoved = true
    holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end))

addConn(UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = false
    end
end))

addConn(UIS.InputBegan:Connect(function(input, gameProcessed)
    if AIM_DEAD or gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.K then
        if RUNNING then stopAim() else startAim() end
    end
end))

refreshBox()

local function destroyAll()
    if AIM_DEAD then return end
    AIM_DEAD = true
    RUNNING = false
    pcall(function() RunService:UnbindFromRenderStep("PrecisionAimView") end)
    pcall(function()
        local cam = Workspace.CurrentCamera
        if cam and X.co then cam.CameraType = X.ct or Enum.CameraType.Custom end
    end)
    pcall(function()
        local h = hm()
        if h and X.lk then h.AutoRotate = X.sa end
    end)
    X.co = false; X.lk = false
    X.target = nil; X.aimPos = nil
    disconnectAll()
    pcall(function() gui:Destroy() end)
    if getgenv then
        getgenv().AimScriptDestroy = nil
        getgenv().AimScriptStart = nil
        getgenv().AimScriptStop = nil
        getgenv().AimScriptLoaded = nil
    end
end

if getgenv then
    getgenv().AimScriptStart = startAim
    getgenv().AimScriptStop = stopAim
    getgenv().AimScriptDestroy = destroyAll
    getgenv().AimScriptLoaded = true
end

return true
