local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local lp = Players.LocalPlayer
local PlayerGui = lp:WaitForChild("PlayerGui")

pcall(function() local o = CoreGui:FindFirstChild("AimCheck") if o then o:Destroy() end end)
pcall(function() local o = PlayerGui:FindFirstChild("AimCheck") if o then o:Destroy() end end)

local gui = Instance.new("ScreenGui")
gui.Name = "AimCheck"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
if not pcall(function() gui.Parent = CoreGui end) then gui.Parent = PlayerGui end

local W = Color3.new(1, 1, 1)
local BK = Color3.new(0, 0, 0)
local ELc = Color3.fromRGB(34, 34, 34)

local holder = Instance.new("Frame")
holder.Size = UDim2.fromOffset(70, 20)
holder.Position = UDim2.new(1, -80, 0, 10)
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

local AIM_DEAD = false
local ENABLED = false
local ACTIVE = false

local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

local S = {
    range = 1000,
    fireCooldown = 0.002,
    ignoreTeam = true,
    pickInterval = 0.0,
    headRescanInterval = 0.0,
    wallClearance = 1.5,
    closeRangeSkipAllChecks = 2.0,
    meleeAimDelay = 0.1,
    switchCooldown = 0.15,
    edgeExtend = 0.35,
    safetySamples = 8,
    safetyMaxDist = 12.0,
    safetyMinSafe = 0.5,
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

local multiOrigins = {}
local function getMultiOrigins()
    table.clear(multiOrigins)
    local root = rt()
    if root then
        multiOrigins[1] = root.Position + Vector3.new(0, 1.0, 0)
    end
    return multiOrigins
end

local function strictRayVisible(origin, pos, targetChar)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < 0.5 then return true end
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then return false end
    local inst = res.Instance
    return inst == targetChar or inst:IsDescendantOf(targetChar)
end

local function hasWallClearance(origin, pos, targetChar)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < S.closeRangeSkipAllChecks then return true end
    rebuildWallFilter()
    local res = Workspace:Raycast(origin, dv, wallParams)
    if not res then return true end
    if res.Distance < dist - S.wallClearance then return false end
    return true
end

local function isVisibleAnyOrigin(pos, targetChar, origins)
    if not origins or #origins == 0 then return nil, math.huge end
    local best, bestDist = nil, math.huge
    for i = 1, #origins do
        local o = origins[i]
        if strictRayVisible(o, pos, targetChar) and hasWallClearance(o, pos, targetChar) then
            local d = (o - pos).Magnitude
            if d < bestDist then
                best, bestDist = o, d
            end
        end
    end
    return best, bestDist
end

local function computeSafety(pos, targetChar)
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then list[#list + 1] = p.Character end
    end
    wallParams.FilterDescendantsInstances = list
    local dirs = {
        Vector3.new(1,0,0), Vector3.new(-1,0,0),
        Vector3.new(0,1,0), Vector3.new(0,-1,0),
        Vector3.new(0,0,1), Vector3.new(0,0,-1),
        Vector3.new(0.707,0.707,0), Vector3.new(-0.707,0.707,0),
    }
    local minDist = S.safetyMaxDist
    for i = 1, math.min(S.safetySamples, #dirs) do
        local d = dirs[i]
        local res = Workspace:Raycast(pos, d * S.safetyMaxDist, wallParams)
        if res then
            if res.Distance < minDist then minDist = res.Distance end
        end
    end
    return minDist
end

local function clampToHeadBounds(pos, head)
    if not head then return pos end
    local hp = head.Position
    local sz = head.Size
    local topY = hp.Y + sz.Y * 0.5 - 0.05
    local botY = hp.Y - sz.Y * 0.5 + 0.05
    local halfX = sz.X * 0.5 - 0.05
    local halfZ = sz.Z * 0.5 - 0.05
    local nx = math.clamp(pos.X, hp.X - halfX, hp.X + halfX)
    local ny = math.clamp(pos.Y, botY, topY)
    local nz = math.clamp(pos.Z, hp.Z - halfZ, hp.Z + halfZ)
    return Vector3.new(nx, ny, nz)
end

local HEAD_KINDS = {
    "upper_center","upper_top","top","center",
    "left","right","bottom",
    "topleft","topright","botleft","botright",
    "front","back",
    "edge_front","edge_top","edge_side",
}

local function getHeadOffsetVec(head, kind)
    if not head then return Vector3.zero end
    local sz = head.Size
    if kind == "upper_center" then return Vector3.new(0, sz.Y * 0.25, 0) end
    if kind == "upper_top" then return Vector3.new(0, sz.Y * 0.4, 0) end
    if kind == "top" then return Vector3.new(0, sz.Y * 0.48, 0) end
    if kind == "center" then return Vector3.zero end
    if kind == "bottom" then return Vector3.new(0, -sz.Y * 0.42, 0) end
    if kind == "left" then return Vector3.new(-sz.X * 0.42, 0, 0) end
    if kind == "right" then return Vector3.new(sz.X * 0.42, 0, 0) end
    if kind == "front" then return Vector3.new(0, 0, -sz.Z * 0.4) end
    if kind == "back" then return Vector3.new(0, 0, sz.Z * 0.4) end
    if kind == "topleft" then return Vector3.new(-sz.X * 0.35, sz.Y * 0.3, 0) end
    if kind == "topright" then return Vector3.new(sz.X * 0.35, sz.Y * 0.3, 0) end
    if kind == "botleft" then return Vector3.new(-sz.X * 0.35, -sz.Y * 0.3, 0) end
    if kind == "botright" then return Vector3.new(sz.X * 0.35, -sz.Y * 0.3, 0) end
    if kind == "edge_front" then return Vector3.new(0, 0, -sz.Z * 0.5) end
    if kind == "edge_top" then return Vector3.new(0, sz.Y * 0.5, 0) end
    if kind == "edge_side" then return Vector3.new(sz.X * 0.5, 0, 0) end
    return Vector3.zero
end

local function bestHeadPoint(char, head, origins)
    if not head or not head:IsA("BasePart") then return nil end
    local bestPos, bestPart, bestKind, bestOrigin, bestSafety = nil, nil, nil, nil, -1
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBounds(rawPos, head)
        local origin = isVisibleAnyOrigin(pos, char, origins)
        if origin then
            local safety = computeSafety(pos, char)
            if safety > bestSafety then
                bestSafety = safety
                bestPos = pos
                bestPart = head
                bestKind = kind
                bestOrigin = origin
            end
        end
    end
    if bestPos and bestSafety >= S.safetyMinSafe then
        return bestPos, bestPart, bestKind, bestOrigin, bestSafety
    end
    return nil
end

local function bestBodyPoint(char, origins)
    local bodyOrder = {
        "UpperTorso","LowerTorso","Torso",
        "LeftUpperArm","RightUpperArm","Left Arm","Right Arm",
        "LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg",
    }
    local bestPos, bestPart, bestName, bestOrigin, bestSafety = nil, nil, nil, nil, -1
    for _, name in ipairs(bodyOrder) do
        local part = char:FindFirstChild(name)
        if not part then
            if name == "UpperTorso" or name == "LowerTorso" then part = char:FindFirstChild("Torso")
            elseif name == "LeftUpperArm" then part = char:FindFirstChild("Left Arm")
            elseif name == "RightUpperArm" then part = char:FindFirstChild("Right Arm")
            elseif name == "LeftUpperLeg" then part = char:FindFirstChild("Left Leg")
            elseif name == "RightUpperLeg" then part = char:FindFirstChild("Right Leg")
            end
        end
        if part and part:IsA("BasePart") then
            local origin = isVisibleAnyOrigin(part.Position, char, origins)
            if origin then
                local safety = computeSafety(part.Position, char)
                if safety > bestSafety then
                    bestSafety = safety
                    bestPos = part.Position
                    bestPart = part
                    bestName = name
                    bestOrigin = origin
                end
            end
        end
    end
    if bestPos and bestSafety >= S.safetyMinSafe then
        return bestPos, bestPart, bestName, bestOrigin, bestSafety
    end
    return nil
end

local function getBestAimPoint(char, origins)
    if not char or not origins then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        local pos, part, kind, origin, safety = bestHeadPoint(char, head, origins)
        if pos then return pos, part, true, kind, origin, safety end
    end
    local bp, bpart, bname, borigin, bsafety = bestBodyPoint(char, origins)
    if bp then return bp, bpart, false, bname, borigin, bsafety end
    return nil
end

local katanaUntil = setmetatable({}, {__mode="k"})
local function markKatana(plr, dur)
    if not plr then return end
    local untilT = tick() + (dur or 0.8)
    local cur = katanaUntil[plr]
    if not cur or cur < untilT then katanaUntil[plr] = untilT end
end
local function isKatanaActive(plr)
    local t = katanaUntil[plr]
    if not t then return false end
    if tick() > t then katanaUntil[plr] = nil; return false end
    return true
end

local function looksLikeKatana(obj) return obj and obj.Name:lower():find("katana", 1, true) ~= nil end
local function looksLikeShield(obj)
    if not obj then return false end
    local n = obj.Name:lower()
    return n:find("riot", 1, true) ~= nil or n:find("shield", 1, true) ~= nil
end

local function enemyHasKatana(plr)
    if not plr then return false end
    if FighterController then
        local objs = FighterController.Objects
        if type(objs) == "table" then
            for _, fighter in pairs(objs) do
                if fighter and fighter.Player == plr then
                    local eq = fighter.EquippedItem
                    if eq then
                        local cls = (eq.Info and eq.Info.Class) or eq.Class
                        local name = ((eq.Info and eq.Info.Name) or eq.Name or ""):lower()
                        if cls == "Melee" and name:find("katana", 1, true) then return true end
                        return false
                    end
                    break
                end
            end
        end
    end
    local char = plr.Character
    if char then
        for _, d in ipairs(char:GetChildren()) do
            if d:IsA("Tool") or d:IsA("Model") or d:IsA("BasePart") then
                if looksLikeKatana(d) then return true end
                if d:IsA("Tool") or d:IsA("Model") then
                    for _, sub in ipairs(d:GetChildren()) do
                        if (sub:IsA("BasePart") or sub:IsA("Model")) and looksLikeKatana(sub) then return true end
                    end
                end
            end
        end
    end
    return isKatanaActive(plr)
end

local function enemyHasShield(plr)
    if not plr then return false end
    if FighterController then
        local objs = FighterController.Objects
        if type(objs) == "table" then
            for _, fighter in pairs(objs) do
                if fighter and fighter.Player == plr then
                    local eq = fighter.EquippedItem
                    if eq then
                        local cls = (eq.Info and eq.Info.Class) or eq.Class
                        local name = ((eq.Info and eq.Info.Name) or eq.Name or ""):lower()
                        if cls == "Melee" and (name:find("riot", 1, true) or name:find("shield", 1, true)) then return true end
                        return false
                    end
                    break
                end
            end
        end
    end
    local char = plr.Character
    if char then
        for _, d in ipairs(char:GetChildren()) do
            if d:IsA("Tool") or d:IsA("Model") or d:IsA("BasePart") then
                if looksLikeShield(d) then return true end
                if d:IsA("Tool") or d:IsA("Model") then
                    for _, sub in ipairs(d:GetChildren()) do
                        if (sub:IsA("BasePart") or sub:IsA("Model")) and looksLikeShield(sub) then return true end
                    end
                end
            end
        end
    end
    return false
end

local X = {
    TK = {"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    tc = setmetatable({}, {__mode="k"}),
    co = false, ct = nil,
    lk = false, sa = true,
    target = nil, aimPos = nil,
    lastPick = 0, lastHeadScan = 0,
}

local weaponTrack = {
    lastClass = nil,
    meleeStartTime = 0,
    meleePending = false,
}

local switchTracker = {
    scriptSwitched = false,
    originalSlot = nil,
    switchedSlot = nil,
    switchCooldown = 0,
    shieldTarget = nil,
    shieldWasActive = false,
    katanaWasActive = false,
    lastTarget = nil,
}

local function clearSwitchState()
    switchTracker.shieldTarget = nil
    switchTracker.shieldWasActive = false
    switchTracker.katanaWasActive = false
end

local function switchToItem(item)
    if not item then return false end
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return false end
    local slot = item.Data and item.Data.ItemIndex
    if not slot or slot < 1 then return false end
    if not switchTracker.scriptSwitched then
        local cur = lf.EquippedItem
        switchTracker.originalSlot = cur and cur.Data and cur.Data.ItemIndex
        switchTracker.scriptSwitched = true
    end
    local ok = pcall(lf.EquipItem, lf, slot)
    if ok then
        switchTracker.switchedSlot = slot
        switchTracker.switchCooldown = tick() + S.switchCooldown
    end
    return ok
end

local function restoreOriginalWeapon()
    if not switchTracker.scriptSwitched then return end
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    local origSlot = switchTracker.originalSlot
    switchTracker.scriptSwitched = false
    switchTracker.originalSlot = nil
    switchTracker.switchedSlot = nil
    if origSlot then
        local cur = lf.EquippedItem
        local curSlot = cur and cur.Data and cur.Data.ItemIndex
        if curSlot ~= origSlot then
            pcall(lf.EquipItem, lf, origSlot)
            switchTracker.switchCooldown = tick() + S.switchCooldown
        end
    end
end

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

local function isTargetShielded(t)
    if not t then return false end
    return enemyHasShield(t)
end

local function pickTarget(origins)
    local m = tid(lp)
    local myRoot = rt()
    if not myRoot or not origins then return nil end
    local best, bestPos, bestPart, bestHead, bestKind, bestOrigin, bestSafety = nil, nil, nil, nil, nil, nil, -1
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                if not enemyHasKatana(p) then
                    local pos, part, isHead, kind, origin, safety = getBestAimPoint(char, origins)
                    if pos and safety > bestSafety then
                        best = p
                        bestPos = pos
                        bestPart = part
                        bestHead = isHead
                        bestKind = kind
                        bestOrigin = origin
                        bestSafety = safety
                    end
                end
            end
        end
    end
    if best then
        return best, bestPos, bestPart, bestHead, bestKind, bestOrigin
    end
    return nil
end

local function cown(on)
    local cam = Workspace.CurrentCamera
    if on then
        if not X.co then X.co = true X.ct = cam.CameraType end
        if cam.CameraType ~= Enum.CameraType.Scriptable then cam.CameraType = Enum.CameraType.Scriptable end
    elseif X.co then
        X.co = false
        cam.CameraType = X.ct or Enum.CameraType.Custom
    end
end

local function lookDirect(cam, tp)
    if not cam or not tp then return end
    local cpos = cam.CFrame.Position
    if (tp - cpos).Magnitude < 0.01 then return end
    cam.CFrame = CFrame.lookAt(cpos, tp)
end

local function fcDirect(tp)
    local r, h = rt(), hm()
    if not (r and h) then return end
    if h.AutoRotate then h.AutoRotate = false end
    if not X.lk then X.lk = true X.sa = h.AutoRotate end
    local p = r.Position
    local f = Vector3.new(tp.X, p.Y, tp.Z)
    if (f - p).Magnitude < 0.1 then return end
    r.CFrame = CFrame.lookAt(p, f)
end

local function rel()
    if not X.lk then return end
    X.lk = false
    local h = hm()
    if h then h.AutoRotate = X.sa end
end

local function clearAim()
    X.target = nil
    X.aimPos = nil
end

local function updateAim(dt)
    if AIM_DEAD or not ENABLED then
        if X.co or X.lk then rel() cown(false) end
        return
    end
    local cam = Workspace.CurrentCamera
    local myChar = lp.Character
    if not myChar or not alv(myChar) then clearAim() rel() cown(false) return end
    local myRoot = rt()
    if not myRoot then clearAim() rel() cown(false) return end

    if not ACTIVE then
        clearAim()
        rel() cown(false)
        return
    end

    local origins = getMultiOrigins()
    if #origins == 0 then clearAim() rel() cown(false) return end

    local now = tick()
    local t = X.target
    if t and (not t.Character or not alv(t.Character)) then t = nil end
    if t and not ok(t, tid(lp)) then t = nil end

    local pos, part, isHead, kind = nil, nil, nil, nil
    if t then
        if enemyHasKatana(t) then
            t = nil
        else
            pos, part, isHead, kind = getBestAimPoint(t.Character, origins)
        end
    end

    if not pos then
        t = nil
        if now - X.lastPick >= S.pickInterval then
            X.lastPick = now
            local nt, npos, npart, nhead, nkind = pickTarget(origins)
            if nt and npos then t, pos, part, isHead, kind = nt, npos, npart, nhead, nkind end
        end
    end

    if t and now - X.lastHeadScan >= S.headRescanInterval then
        X.lastHeadScan = now
        local head = t.Character:FindFirstChild("Head")
        if head and head:IsA("BasePart") then
            local hp, hpart, hkind = bestHeadPoint(t.Character, head, origins)
            if hp then pos, part, isHead, kind = hp, hpart, true, hkind end
        end
    end

    if t and pos then
        X.target = t
        X.aimPos = pos
        cown(true)
        lookDirect(cam, pos)
        fcDirect(pos)
        return
    end

    clearAim()
    rel() cown(false)
end

local function updateActiveState()
    if not ENABLED then
        ACTIVE = false
        return
    end
    local lf = FighterController and FighterController.LocalFighter
    local cur = lf and lf.EquippedItem
    local curClass = cur and ((cur.Info and cur.Info.Class) or cur.Class)
    local now = tick()
    if curClass ~= weaponTrack.lastClass then
        if curClass == "Melee" then
            weaponTrack.meleeStartTime = now
            weaponTrack.meleePending = true
        else
            weaponTrack.meleePending = false
        end
        weaponTrack.lastClass = curClass
    end
    if curClass == "Melee" and weaponTrack.meleePending then
        if now - weaponTrack.meleeStartTime >= S.meleeAimDelay then
            weaponTrack.meleePending = false
            ACTIVE = true
        else
            ACTIVE = false
        end
    else
        ACTIVE = true
    end
end

addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD then return end
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    if not ENABLED then
        if switchTracker.scriptSwitched then restoreOriginalWeapon() end
        clearSwitchState()
        switchTracker.lastTarget = nil
        updateActiveState()
        return
    end
    local t = X.target
    if not t or not t.Character or not alv(t.Character) then
        if switchTracker.scriptSwitched then restoreOriginalWeapon() end
        clearSwitchState()
        switchTracker.lastTarget = nil
        updateActiveState()
        return
    end
    switchTracker.lastTarget = t
    updateActiveState()
end))

local rageLastFire = 0
local function tryFire()
    if AIM_DEAD or not ENABLED then return end
    if not ACTIVE then return end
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
        if type(maxAmmo) == "number" and maxAmmo > 0 and type(ammo) == "number" and ammo <= 0 then return end
    end

    local myChar = lp.Character
    if not myChar or not alv(myChar) then return end
    local myRoot = rt()
    if not myRoot then return end
    local origins = getMultiOrigins()
    if #origins == 0 then return end
    local fireOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

    local t = X.target
    local curPos, curPart, isHead = nil, nil, nil
    if t and t.Character and alv(t.Character) then
        if enemyHasKatana(t) then t = nil else
            curPos, curPart, isHead = getBestAimPoint(t.Character, origins)
        end
    end
    if not curPos then
        local nt, npos, npart, nhead = pickTarget(origins)
        if nt and npos then
            t, curPos, curPart, isHead = nt, npos, npart, nhead
        else
            return
        end
    end
    if not t or not curPos or not t.Character then return end

    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and (enemyRoot.Position - myRoot.Position).Magnitude or 9999
    if distToEnemy < 2.5 then return end

    if not (strictRayVisible(fireOrigin, curPos, t.Character) and hasWallClearance(fireOrigin, curPos, t.Character)) then
        rageLastFire = tick() + 0.01
        return
    end

    X.target = t
    X.aimPos = curPos
    rageLastFire = tick()

    local aimCF = CFrame.lookAt(fireOrigin, curPos)
    local head = t.Character:FindFirstChild("Head")
    local targetCF = head and head.CFrame or CFrame.new(curPos)
    local offset = Vector3.new((math.random() - 0.5) * 0.0005, (math.random() - 0.5) * 0.0005, (math.random() - 0.5) * 0.0005)
    local aimedPos = curPos + offset
    local objSpace = targetCF:ToObjectSpace(CFrame.new(aimedPos))
    local camData = {[utf8.char(1)] = {[utf8.char(0)] = Util:EncodeCFrame(aimCF), [utf8.char(1)] = Util:EncodeCFrame(targetCF), [utf8.char(2)] = head or t.Character:FindFirstChild("HumanoidRootPart") or t.Character, [utf8.char(3)] = Util:EncodeCFrame(objSpace)}}
    pcall(function()
        ReplicatedStorage.Remotes.Replication.Fighter.UseItem:FireServer(item:Get("ObjectID"), startEnum, camData, nil)
    end)
end

addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD or not ENABLED then return end
    if not ACTIVE then
        local lf = FighterController and FighterController.LocalFighter
        local cur = lf and lf.EquippedItem
        local cls = cur and ((cur.Info and cur.Info.Class) or cur.Class)
        if cls ~= "Melee" and X.target and X.aimPos then
            tryFire()
        end
        return
    end
    tryFire()
    tryFire()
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

local function refreshBox()
    if ENABLED then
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
refreshBox()

local function startAim()
    if AIM_DEAD then return false end
    ENABLED = true
    refreshBox()
    return true
end

local function stopAim()
    ENABLED = false
    ACTIVE = false
    clearAim()
    pcall(rel); pcall(cown, false)
    if switchTracker.scriptSwitched then restoreOriginalWeapon() end
    clearSwitchState()
    switchTracker.lastTarget = nil
    refreshBox()
end

box.MouseButton1Click:Connect(function()
    if ENABLED then stopAim() else startAim() end
end)

local dragging, moved = false, false
local dragStart, startPos
holder.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        moved = false
        dragStart = i.Position
        startPos = holder.Position
    end
end)
UserInputService.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
    local d = i.Position - dragStart
    if d.Magnitude < 6 then return end
    moved = true
    holder.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        if moved then moved = false end
        dragging = false
    end
end)
