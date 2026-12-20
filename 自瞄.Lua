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
    fireCooldown = 0.03,
    ignoreTeam = true,
    katanaRange = 100,
    enterMeleeDist = 55,
    exitMeleeDist = 85,
    nearKatanaBlock = 50,
    enemySpeedSkip = 300,
    pickInterval = 0.03,
    headRescanInterval = 0.03,
    wallClearance = 0.3,
    closeRangeSkipAllChecks = 2.0,
    meleeAimDelay = 0.1,
    switchCooldown = 0.2,
    leadTime = 0.06,
    leadMinSpeed = 8,
    edgeExtend = 0.35,
    headKindsPerFrame = 4,
    dropCompensation = 0,
    cacheTTL = 0.1,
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

local _filterTarget = nil
local _filterList = {}
local function prepareFilter(targetChar)
    if _filterTarget == targetChar then return end
    _filterTarget = targetChar
    table.clear(_filterList)
    if lp.Character then
        _filterList[#_filterList + 1] = lp.Character
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character and p.Character ~= targetChar then
            _filterList[#_filterList + 1] = p.Character
        end
    end
    rq.FilterDescendantsInstances = _filterList
end

local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
wallParams.RespectCanCollide = false
local _wallFilterList = {}
local _wallLastT = 0
local function rebuildWallFilter(force)
    local now = tick()
    if not force and now - _wallLastT < 0.5 then return end
    _wallLastT = now
    table.clear(_wallFilterList)
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then
            _wallFilterList[#_wallFilterList + 1] = p.Character
        end
    end
    wallParams.FilterDescendantsInstances = _wallFilterList
end
rebuildWallFilter(true)

addConn(Players.PlayerAdded:Connect(function()
    if AIM_DEAD then return end
    _wallLastT = 0
    _filterTarget = nil
end))
addConn(Players.PlayerRemoving:Connect(function()
    _wallLastT = 0
    _filterTarget = nil
end))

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
    prepareFilter(targetChar)
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then return true end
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

-- 局部座標 clamp（修亂射往右）
local function clampToHeadBoundsLocal(pos, head)
    if not head then return pos end
    local inv = head.CFrame:Inverse()
    local localPos = inv * pos
    local sz = head.Size
    local hx = sz.X * 0.5 - 0.12
    local hy = sz.Y * 0.5 - 0.12
    local hz = sz.Z * 0.5 - 0.12
    local clamped = Vector3.new(
        math.clamp(localPos.X, -hx, hx),
        math.clamp(localPos.Y, -hy, hy),
        math.clamp(localPos.Z, -hz, hz)
    )
    return (head.CFrame * CFrame.new(clamped)).Position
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
    local off
    if kind == "upper_center" then off = Vector3.new(0, sz.Y * 0.25, 0)
    elseif kind == "upper_top" then off = Vector3.new(0, sz.Y * 0.4, 0)
    elseif kind == "top" then off = Vector3.new(0, sz.Y * 0.48, 0)
    elseif kind == "center" then off = Vector3.zero
    elseif kind == "bottom" then off = Vector3.new(0, -sz.Y * 0.42, 0)
    elseif kind == "left" then off = Vector3.new(-sz.X * 0.42, 0, 0)
    elseif kind == "right" then off = Vector3.new(sz.X * 0.42, 0, 0)
    elseif kind == "front" then off = Vector3.new(0, 0, -sz.Z * 0.4)
    elseif kind == "back" then off = Vector3.new(0, 0, sz.Z * 0.4)
    elseif kind == "topleft" then off = Vector3.new(-sz.X * 0.35, sz.Y * 0.3, 0)
    elseif kind == "topright" then off = Vector3.new(sz.X * 0.35, sz.Y * 0.3, 0)
    elseif kind == "botleft" then off = Vector3.new(-sz.X * 0.35, -sz.Y * 0.3, 0)
    elseif kind == "botright" then off = Vector3.new(sz.X * 0.35, -sz.Y * 0.3, 0)
    elseif kind == "edge_front" then off = Vector3.new(0, 0, -sz.Z * 0.5)
    elseif kind == "edge_top" then off = Vector3.new(0, sz.Y * 0.5, 0)
    elseif kind == "edge_side" then off = Vector3.new(sz.X * 0.5, 0, 0)
    else off = Vector3.zero end
    return head.CFrame:VectorToWorldSpace(off)
end

-- 分幀掃描 cursor
local _headScanCursor = 0

local function evaluateHeadPoints(char, head, origins, partial)
    if not head or not head:IsA("BasePart") then return nil end
    local total = #HEAD_KINDS
    local perFrame = partial and S.headKindsPerFrame or total
    local startIdx = _headScanCursor
    for i = 0, perFrame - 1 do
        local idx = ((startIdx + i) % total) + 1
        local kind = HEAD_KINDS[idx]
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBoundsLocal(rawPos, head)
        local origin = isVisibleAnyOrigin(pos, char, origins)
        if origin then
            _headScanCursor = idx
            return pos, head, kind, origin
        end
    end
    if partial then
        _headScanCursor = (startIdx + perFrame) % total
    end
    return nil
end

local function evaluateBodyPoints(char, origins)
    local bodyOrder = {
        "UpperTorso","LowerTorso","Torso",
        "LeftUpperArm","RightUpperArm","Left Arm","Right Arm",
        "LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg",
    }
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
            if origin then return part.Position, part, name, origin end
        end
    end
    return nil
end

local function getBestRealAimPoint(char, origins, partial)
    if not char or not origins then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        local pos, part, kind, origin = evaluateHeadPoints(char, head, origins, partial)
        if pos then return pos, part, true, kind, origin end
    end
    if not partial then
        local bp, bpart, bname, borigin = evaluateBodyPoints(char, origins)
        if bp then return bp, bpart, false, bname, borigin end
    end
    return nil
end

local function headVisibleAny(char, origins)
    local head = char and char:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return false end
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBoundsLocal(rawPos, head)
        if isVisibleAnyOrigin(pos, char, origins) then return true end
    end
    return false
end

local function getHeadOnlyAimPoint(char, origins)
    local head = char:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return nil end
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBoundsLocal(rawPos, head)
        local origin = isVisibleAnyOrigin(pos, char, origins)
        if origin then return pos, head, kind, origin end
    end
    return nil
end

local function getEdgeAimPoint(char, origins)
    local myRoot = rt()
    if not myRoot then return nil end
    local origin = multiOrigins[1]
    if not origin then return nil end

    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        local toMe = (myRoot.Position - head.Position)
        if toMe.Magnitude > 0.1 then
            local dir = toMe.Unit
            local edge = head.Position + dir * (head.Size.Magnitude * S.edgeExtend)
            edge = clampToHeadBoundsLocal(edge, head)
            if strictRayVisible(origin, edge, char) then
                return edge, head, true
            end
        end
    end

    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    if torso and torso:IsA("BasePart") then
        local toMe = (myRoot.Position - torso.Position)
        if toMe.Magnitude > 0.1 then
            local dir = toMe.Unit
            local edge = torso.Position + dir * (torso.Size.Magnitude * S.edgeExtend)
            if strictRayVisible(origin, edge, char) then
                return edge, torso, false
            end
        end
    end

    return nil
end

-- ============ 緩存層 ============
local katanaCache = setmetatable({}, {__mode="k"})
local shieldCache = setmetatable({}, {__mode="k"})

local katanaUntil = setmetatable({}, {__mode="k"})
local shieldUntil = setmetatable({}, {__mode="k"})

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
local function markShield(plr, dur)
    if not plr then return end
    local untilT = tick() + (dur or 0.8)
    local cur = shieldUntil[plr]
    if not cur or cur < untilT then shieldUntil[plr] = untilT end
end
local function isShieldActive(plr)
    local t = shieldUntil[plr]
    if not t then return false end
    if tick() > t then shieldUntil[plr] = nil; return false end
    return true
end

local function looksLikeKatana(obj) return obj and obj.Name:lower():find("katana", 1, true) ~= nil end
local function looksLikeShield(obj)
    if not obj then return false end
    local n = obj.Name:lower()
    return n:find("riot", 1, true) ~= nil or n:find("shield", 1, true) ~= nil
end

local function _enemyHasKatanaRaw(plr)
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

local function enemyHasKatana(plr)
    if not plr then return false end
    local c = katanaCache[plr]
    if c and tick() - c[2] < S.cacheTTL then return c[1] end
    local result = _enemyHasKatanaRaw(plr)
    katanaCache[plr] = {result, tick()}
    return result
end

local function _enemyHasShieldRaw(plr)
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
    return isShieldActive(plr)
end

local function enemyHasShield(plr)
    if not plr then return false end
    local c = shieldCache[plr]
    if c and tick() - c[2] < S.cacheTTL then return c[1] end
    local result = _enemyHasShieldRaw(plr)
    shieldCache[plr] = {result, tick()}
    return result
end

local function isMeleeWeapon(item)
    if not item then return false end
    local cls = (item.Info and item.Info.Class) or item.Class
    return cls == "Melee"
end

local function isSprayWeapon(item)
    if not item then return false end
    local name = ((item.Info and item.Info.Name) or item.Name or ""):lower()
    local cls = (item.Info and item.Info.Class) or item.Class
    if name:find("spray", 1, true) then return true end
    if cls and cls:lower():find("spray", 1, true) then return true end
    return false
end

local function isThrowableWeapon(item)
    if not item then return false end
    local name = ((item.Info and item.Info.Name) or item.Name or ""):lower()
    local cls = (item.Info and item.Info.Class) or item.Class
    if cls then
        local cl = cls:lower()
        if cl:find("throw") or cl:find("grenade") or cl:find("bomb") or cl:find("explosive") then
            return true
        end
    end
    if name:find("grenade", 1, true) or name:find("bomb", 1, true) or name:find("frag", 1, true) or name:find("flash", 1, true) or name:find("smoke", 1, true) or name:find("molotov", 1, true) then
        return true
    end
    return false
end

local function findSprayItem()
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return nil end
    local items = lf.Items
    if type(items) ~= "table" then return nil end
    for _, item in ipairs(items) do
        if isSprayWeapon(item) then return item end
    end
    return nil
end

local function findMeleeItem()
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return nil end
    local items = lf.Items
    if type(items) ~= "table" then return nil end
    for _, item in ipairs(items) do
        if isMeleeWeapon(item) then return item end
    end
    return nil
end

local function findThrowableItem()
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return nil end
    local items = lf.Items
    if type(items) ~= "table" then return nil end
    for _, item in ipairs(items) do
        if isThrowableWeapon(item) then return item end
    end
    return nil
end

local function nearestKatanaDistance(excludePlr)
    local myRoot = rt()
    if not myRoot then return math.huge end
    local nearest = math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p ~= excludePlr and enemyHasKatana(p) then
            local c = p.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if r then
                local d = (r.Position - myRoot.Position).Magnitude
                if d < nearest then nearest = d end
            end
        end
    end
    return nearest
end

task.spawn(function()
    local funcs = {"StartAiming","StartBlocking","Block","Deflect","Parry","StartParry","ToggleBlock","Guard","StartGuard"}
    local bases = {lp.PlayerScripts.Modules.Items, lp.PlayerScripts.Modules.ItemTypes, ReplicatedStorage.Modules.ItemTypes, ReplicatedStorage.Modules.Items}
    local hooked = false
    local deadline = tick() + 20
    while not hooked and tick() < deadline do
        if AIM_DEAD then return end
        for _, base in ipairs(bases) do
            if base then
                local m = base:FindFirstChild("Katana", true)
                if m then
                    local okk, mod = pcall(require, m)
                    if okk and type(mod) == "table" then
                        for _, fname in ipairs(funcs) do
                            if type(mod[fname]) == "function" then
                                local orig = mod[fname]
                                mod[fname] = function(self, ...)
                                    if AIM_DEAD then return orig(self, ...) end
                                    local fighter = self.ClientFighter or self.Fighter
                                    local plr = fighter and fighter.Player
                                    if plr then markKatana(plr, 1.5) end
                                    return orig(self, ...)
                                end
                                hooked = true
                            end
                        end
                    end
                end
            end
        end
        if not hooked then task.wait(1) end
    end
end)

task.spawn(function()
    while task.wait(0.05) do
        if AIM_DEAD then return end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp and _enemyHasKatanaRaw(p) then markKatana(p, 1.5) end
        end
    end
end)

task.spawn(function()
    local watched = setmetatable({}, {__mode="k"})
    local function watchChar(p, char)
        if AIM_DEAD or watched[char] then return end
        watched[char] = true
        char.ChildAdded:Connect(function(ch)
            if AIM_DEAD then return end
            if ch:IsA("Tool") and looksLikeKatana(ch) then markKatana(p, 1.5) end
            if ch:IsA("Tool") and looksLikeShield(ch) then markShield(p, 1.5) end
        end)
        char.ChildRemoved:Connect(function(ch)
            if AIM_DEAD then return end
            if ch:IsA("Tool") and looksLikeKatana(ch) then markKatana(p, 0.5) end
            if ch:IsA("Tool") and looksLikeShield(ch) then markShield(p, 0.5) end
        end)
        local hum = char:WaitForChild("Humanoid", 5)
        if hum then
            local anim = hum:WaitForChild("Animator", 5)
            if anim then
                anim.AnimationPlayed:Connect(function(track)
                    if AIM_DEAD then return end
                    local a = track.Animation
                    local id = a and tostring(a.AnimationId) or ""
                    local nm = ((a and a.Name) or track.Name or ""):lower()
                    local txt = (id .. " " .. nm):lower()
                    if txt:find("katana", 1, true) or txt:find("deflect", 1, true) or txt:find("parry", 1, true) then
                        markKatana(p, 1.2)
                    end
                    if txt:find("shield", 1, true) or txt:find("block", 1, true) or txt:find("guard", 1, true) then
                        markShield(p, 1.2)
                    end
                end)
            end
            hum.StateChanged:Connect(function(old, new)
                if AIM_DEAD then return end
                local s = tostring(new):lower()
                if s:find("block") or s:find("parry") or s:find("deflect") then markKatana(p, 1.2) end
            end)
        end
    end
    local function watchPlayer(p)
        if AIM_DEAD or p == lp then return end
        if p.Character then watchChar(p, p.Character) end
        p.CharacterAdded:Connect(function(c) if AIM_DEAD then return end watchChar(p, c) end)
    end
    for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
    Players.PlayerAdded:Connect(function(p) if AIM_DEAD then return end watchPlayer(p) end)
end)

local reloadPauseUntil = 0
addConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if AIM_DEAD or gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.R then reloadPauseUntil = tick() + 1.8 end
end))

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

local _weaponNeutralizedID = nil

local function clearSwitchState()
    switchTracker.shieldTarget = nil
    switchTracker.shieldWasActive = false
    switchTracker.katanaWasActive = false
end

local function neutralizeWeaponStats(item)
    if not item then return end
    local id = item
    if _weaponNeutralizedID == id then return end
    _weaponNeutralizedID = id
    pcall(function()
        if item.Info then
            item.Info.Spread = 0
            item.Info.BulletDrop = 0
            item.Info.BulletDropRate = 0
            item.Info.Recoil = 0
            item.Info.MovementSpread = 0
        end
        if item.Data then
            item.Data.Spread = 0
            item.Data.BulletDrop = 0
        end
    end)
end

local function switchToItem(item)
    if not item then return false end
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return false end
    local slot = item.Data and item.Data.ItemIndex
    if not slot or slot < 1 then return false end
    if tick() < switchTracker.switchCooldown then return false end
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

local enemyState = setmetatable({}, {__mode="k"})
local function updateEnemyState(plr)
    local char = plr.Character
    if not char then enemyState[plr] = nil; return end
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then enemyState[plr] = nil; return end
    local myRoot = rt()
    if not myRoot then return end
    local st = enemyState[plr]
    local now = tick()
    if not st then
        st = {lastPos = root.Position, lastT = now, vel = Vector3.zero, speed = 0, firstSeen = now}
        enemyState[plr] = st
    end
    local dt = now - st.lastT
    if dt > 0.02 and dt < 0.5 then
        local dp = root.Position - st.lastPos
        st.vel = dp / dt
        st.speed = dp.Magnitude / dt
    end
    st.lastPos = root.Position
    st.lastT = now
    st.dist = (root.Position - myRoot.Position).Magnitude
    st.hasKatana = enemyHasKatana(plr)
    st.katanaActive = isKatanaActive(plr)
    st.hasShield = enemyHasShield(plr)
end

local function isExposed(char, origins)
    if not char or not origins then return false end
    if headVisibleAny(char, origins) then return true end
    local bp = evaluateBodyPoints(char, origins)
    return bp ~= nil
end

local function pickTarget(origins)
    local m = tid(lp)
    local myRoot = rt()
    if not myRoot or not origins then return nil end

    local cands = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local st = enemyState[p] or {}
                if not (st.speed and st.speed > S.enemySpeedSkip) then
                    if not enemyHasKatana(p) then
                        cands[#cands + 1] = {
                            p = p,
                            d = (root.Position - myRoot.Position).Magnitude,
                            firstSeen = st.firstSeen or 0,
                        }
                    end
                end
            end
        end
    end

    table.sort(cands, function(a, b)
        if math.abs(a.firstSeen - b.firstSeen) > 0.3 then
            return a.firstSeen < b.firstSeen
        end
        return a.d < b.d
    end)

    local maxTry = math.min(#cands, 5)
    for i = 1, maxTry do
        local c = cands[i]
        if alv(c.p.Character) then
            local pos, part, isHead, kind, origin = getBestRealAimPoint(c.p.Character, origins, false)
            if pos then return c.p, pos, part, isHead, kind, origin end
        end
    end

    for i = 1, maxTry do
        local c = cands[i]
        if alv(c.p.Character) then
            local edge, part, isHead = getEdgeAimPoint(c.p.Character, origins)
            if edge then return c.p, edge, part, isHead, "edge", origins[1] end
        end
    end

    return nil
end

local function resetAimSmooth()
    -- 保留函數簽名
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

local function lookSmooth(cam, tp, dt)
    if not cam or not tp then return end
    local cpos = cam.CFrame.Position
    if (tp - cpos).Magnitude < 0.01 then return end
    cam.CFrame = CFrame.lookAt(cpos, tp)
end

local function fcSmooth(tp, dt)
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
    resetAimSmooth()
end

local function isTargetShielded(t)
    if not t then return false end
    local st = enemyState[t]
    if st and st.hasShield then return true end
    return enemyHasShield(t)
end

local function getLeadPosition(t, basePos)
    if not t then return basePos end
    local st = enemyState[t]
    if not st or not st.vel then return basePos end
    if st.vel.Magnitude < S.leadMinSpeed then return basePos end
    return basePos + st.vel * S.leadTime
end

local function getDropCompensated(fireOrigin, targetPos)
    if not S.dropCompensation or S.dropCompensation <= 0 then return targetPos end
    local dist = (targetPos - fireOrigin).Magnitude
    if dist < 20 then return targetPos end
    local lift = dist * dist * S.dropCompensation
    return targetPos + Vector3.new(0, lift, 0)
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
            local shielded = isTargetShielded(t)
            if shielded then
                local hp, hpart, hkind = getHeadOnlyAimPoint(t.Character, origins)
                if hp then
                    pos, part, isHead, kind = hp, hpart, true, hkind
                else
                    local bp, bpart, bname = evaluateBodyPoints(t.Character, origins)
                    if bp then pos, part, isHead, kind = bp, bpart, false, bname end
                end
            else
                pos, part, isHead, kind = getBestRealAimPoint(t.Character, origins, true)
                if not pos then
                    local hp, hpart, hkind = getHeadOnlyAimPoint(t.Character, origins)
                    if hp then pos, part, isHead, kind = hp, hpart, true, hkind end
                end
            end
        end
    end

    if not pos then
        t = nil
        if now - X.lastPick > S.pickInterval then
            X.lastPick = now
            local nt, npos, npart, nhead, nkind = pickTarget(origins)
            if nt and npos then t, pos, part, isHead, kind = nt, npos, npart, nhead, nkind end
        end
    end

    if t and now - X.lastHeadScan > S.headRescanInterval then
        X.lastHeadScan = now
        local hp, hpart, hkind = getHeadOnlyAimPoint(t.Character, origins)
        if hp then
            pos, part, isHead, kind = hp, hpart, true, hkind
        end
    end

    if t and pos then
        local leadPos = getLeadPosition(t, pos)
        X.target = t
        X.aimPos = leadPos
        cown(true)
        lookSmooth(cam, leadPos, dt)
        fcSmooth(leadPos, dt)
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
        if curClass == "Melee" and weaponTrack.lastClass ~= "Melee" then
            weaponTrack.meleeStartTime = now
        end
        weaponTrack.lastClass = curClass
    end

    if curClass == "Melee" then
        if now - weaponTrack.meleeStartTime >= S.meleeAimDelay then
            ACTIVE = true
        else
            ACTIVE = false
        end
    else
        ACTIVE = true
    end
end

local lastEnemyStateUpdate = 0
addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD then return end
    local now = tick()
    if now - lastEnemyStateUpdate > 0.05 then
        lastEnemyStateUpdate = now
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp then updateEnemyState(p) end
        end
    end

    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    local cur = lf.EquippedItem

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

    if switchTracker.lastTarget ~= nil and switchTracker.lastTarget ~= t then
        if switchTracker.scriptSwitched then restoreOriginalWeapon() end
        clearSwitchState()
    end
    switchTracker.lastTarget = t

    local hasKatana = enemyHasKatana(t)
    local hasShield = enemyHasShield(t)

    if not hasKatana and not hasShield then
        if switchTracker.scriptSwitched then restoreOriginalWeapon() end
        clearSwitchState()
        updateActiveState()
        return
    end

    if tick() < switchTracker.switchCooldown then
        updateActiveState()
        return
    end

    if hasKatana then
        if not isMeleeWeapon(cur) and not isThrowableWeapon(cur) then
            local meleeItem = findMeleeItem()
            local throwItem = findThrowableItem()
            if meleeItem then
                switchToItem(meleeItem)
            elseif throwItem then
                switchToItem(throwItem)
            end
        end
        switchTracker.katanaWasActive = true
        switchTracker.shieldWasActive = false
        switchTracker.shieldTarget = nil
    elseif hasShield then
        local isNewShield = (switchTracker.shieldTarget ~= t) or (not switchTracker.shieldWasActive)
        if isNewShield then
            local sprayItem = findSprayItem()
            local meleeItem = findMeleeItem()
            if sprayItem then
                if not isSprayWeapon(cur) then
                    switchToItem(sprayItem)
                end
            elseif meleeItem then
                if not isMeleeWeapon(cur) then
                    switchToItem(meleeItem)
                end
            end
            switchTracker.shieldTarget = t
            switchTracker.shieldWasActive = true
        end
        switchTracker.katanaWasActive = false
    end

    updateActiveState()
end))

local rageLastFire = 0
local function tryFire()
    if AIM_DEAD or not ENABLED then return end
    if not ACTIVE then return end
    if tick() < reloadPauseUntil then return end
    if tick() - rageLastFire < S.fireCooldown then return end
    if not FighterController or not FighterController.LocalFighter then return end
    local lf = FighterController.LocalFighter
    local item = lf.EquippedItem
    if not item then return end
    local myClass = (item.Info and item.Info.Class) or item.Class
    if not Util or not startEnum then return end

    neutralizeWeaponStats(item)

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

    local origins = getMultiOrigins()
    if #origins == 0 then return end

    local fireOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

    local t = X.target
    local curPos, curPart, isHead = nil, nil, nil

    if t and t.Character and alv(t.Character) then
        local est = enemyState[t]
        if est and est.speed and est.speed > S.enemySpeedSkip then rageLastFire = tick() + 0.05 return end
        if enemyHasKatana(t) then t = nil else
            local shielded = isTargetShielded(t)
            if shielded then
                local hp, hpart = getHeadOnlyAimPoint(t.Character, origins)
                if hp then curPos, curPart, isHead = hp, hpart, true end
            else
                curPos, curPart, isHead = getBestRealAimPoint(t.Character, origins, true)
                if not curPos then
                    local hp, hpart = getHeadOnlyAimPoint(t.Character, origins)
                    if hp then curPos, curPart, isHead = hp, hpart, true end
                end
            end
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

    local targetShielded = isTargetShielded(t)
    local isSpray = isSprayWeapon(item)

    if targetShielded then
        if not isSpray then
            rageLastFire = tick() + 0.1
            return
        end
        local hp, hpart = getHeadOnlyAimPoint(t.Character, origins)
        if not hp then
            rageLastFire = tick() + 0.02
            return
        end
        curPos = hp
        curPart = hpart
        isHead = true
    else
        if myClass == "Gun" then
            if enemyHasKatana(t) then
                markKatana(t, 1.5)
                rageLastFire = tick() + 0.15
                return
            end
            if nearestKatanaDistance(t) < S.nearKatanaBlock then
                rageLastFire = tick() + 0.12
                return
            end
        end
    end

    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and (enemyRoot.Position - myRoot.Position).Magnitude or 9999
    if distToEnemy < 2.5 then return end

    local predictedPos = getLeadPosition(t, curPos)
    if strictRayVisible(fireOrigin, predictedPos, t.Character) and hasWallClearance(fireOrigin, predictedPos, t.Character) then
        curPos = predictedPos
    else
        if not (strictRayVisible(fireOrigin, curPos, t.Character) and hasWallClearance(fireOrigin, curPos, t.Character)) then
            local edge, epart, eisHead = getEdgeAimPoint(t.Character, origins)
            if edge and strictRayVisible(fireOrigin, edge, t.Character) and hasWallClearance(fireOrigin, edge, t.Character) then
                curPos = edge
                curPart = epart
                isHead = eisHead
            else
                rageLastFire = tick() + 0.01
                return
            end
        end
    end

    X.target = t
    X.aimPos = curPos

    rageLastFire = tick()

    -- 移除客戶端隨機擴散
    local aimedPos = curPos

    -- 下墜補償（只影響 aimCF 方向，不影響 targetCF/objSpace）
    local aimTarget = getDropCompensated(fireOrigin, aimedPos)

    local aimCF = CFrame.lookAt(fireOrigin, aimTarget)
    local head = t.Character:FindFirstChild("Head")
    local targetCF = head and head.CFrame or CFrame.new(aimedPos)
    local objSpace = targetCF:ToObjectSpace(CFrame.new(aimedPos))
    local camData = {[utf8.char(1)] = {
        [utf8.char(0)] = Util:EncodeCFrame(aimCF),
        [utf8.char(1)] = Util:EncodeCFrame(targetCF),
        [utf8.char(2)] = head or t.Character:FindFirstChild("HumanoidRootPart") or t.Character,
        [utf8.char(3)] = Util:EncodeCFrame(objSpace),
    }}
    pcall(function()
        ReplicatedStorage.Remotes.Replication.Fighter.UseItem:FireServer(
            item:Get("ObjectID"), startEnum, camData, nil)
    end)
end

addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD or not ENABLED then return end
    if not ACTIVE then return end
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
    _filterTarget = nil
    _wallLastT = 0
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
    ACTIVE = false
    X.target = nil
    X.aimPos = nil
    X.lastPick = 0
    X.lastHeadScan = 0
    weaponTrack.lastClass = nil
    weaponTrack.meleeStartTime = 0
    switchTracker.scriptSwitched = false
    switchTracker.originalSlot = nil
    switchTracker.switchedSlot = nil
    switchTracker.switchCooldown = 0
    switchTracker.shieldTarget = nil
    switchTracker.shieldWasActive = false
    switchTracker.katanaWasActive = false
    switchTracker.lastTarget = nil
    _headScanCursor = 0
    _weaponNeutralizedID = nil
    rageLastFire = 0
    reloadPauseUntil = 0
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
    reloadPauseUntil = 0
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
