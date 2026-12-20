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
    fireCooldown = 0.02,
    ignoreTeam = true,
    pickInterval = 0.03,
    headRescanInterval = 0.03,
    wallClearance = 0.05,
    closeRangeSkipAllChecks = 3.0,
    safetySamples = 8,
    safetyMaxDist = 12.0,
    safetyMinSafe = 0.1,
    enemyStaticSpeed = 3.0,
    staticFramesRequired = 2,
    maxLeadDistance = 2.0,
    maxLeadUp = 0.3,
    leadTime = 0.06,
    leadMinSpeed = 8,
    cacheTTL = 0.1,
    edgeExtend = 0.35,
    minFireDist = 1.0,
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

local function hasWallClearance(origin, pos, targetChar, skip)
    if skip then return true end
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < S.closeRangeSkipAllChecks then return true end
    rebuildWallFilter()
    local res = Workspace:Raycast(origin, dv, wallParams)
    if not res then return true end
    if res.Distance < dist - S.wallClearance then return false end
    return true
end

local function isVisibleAnyOrigin(pos, targetChar, origins, skipWall)
    if not origins or #origins == 0 then return nil, math.huge end
    local best, bestDist = nil, math.huge
    for i = 1, #origins do
        local o = origins[i]
        if strictRayVisible(o, pos, targetChar) and hasWallClearance(o, pos, targetChar, skipWall) then
            local d = (o - pos).Magnitude
            if d < bestDist then
                best, bestDist = o, d
            end
        end
    end
    return best, bestDist
end

local function computeSafety(pos)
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

local function bestHeadPoint(char, head, origins, skipWall)
    if not head or not head:IsA("BasePart") then return nil end
    local bestPos, bestPart, bestKind, bestOrigin, bestSafety = nil, nil, nil, nil, -1
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBoundsLocal(rawPos, head)
        local origin = isVisibleAnyOrigin(pos, char, origins, skipWall)
        if origin then
            local safety = skipWall and 0 or computeSafety(pos)
            if safety > bestSafety then
                bestSafety = safety
                bestPos = pos
                bestPart = head
                bestKind = kind
                bestOrigin = origin
            end
        end
    end
    if bestPos and (skipWall or bestSafety >= S.safetyMinSafe) then
        return bestPos, bestPart, bestKind, bestOrigin, bestSafety
    end
    return nil
end

local function bestBodyPoint(char, origins, skipWall)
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
            local origin = isVisibleAnyOrigin(part.Position, char, origins, skipWall)
            if origin then
                local safety = skipWall and 0 or computeSafety(part.Position)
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
    if bestPos and (skipWall or bestSafety >= S.safetyMinSafe) then
        return bestPos, bestPart, bestName, bestOrigin, bestSafety
    end
    return nil
end

local function getBestAimPoint(char, origins, skipWall)
    if not char or not origins then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        local pos, part, kind, origin, safety = bestHeadPoint(char, head, origins, skipWall)
        if pos then return pos, part, true, kind, origin, safety end
    end
    local bp, bpart, bname, borigin, bsafety = bestBodyPoint(char, origins, skipWall)
    if bp then return bp, bpart, false, bname, borigin, bsafety end
    return nil
end

local function getHeadOnlyAimPoint(char, origins, skipWall)
    local head = char:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return nil end
    local bestPos, bestPart, bestKind, bestOrigin, bestSafety = nil, nil, nil, nil, -1
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBoundsLocal(rawPos, head)
        local origin = isVisibleAnyOrigin(pos, char, origins, skipWall)
        if origin then
            local safety = skipWall and 0 or computeSafety(pos)
            if safety > bestSafety then
                bestSafety = safety
                bestPos = pos
                bestPart = head
                bestKind = kind
                bestOrigin = origin
            end
        end
    end
    if bestPos then return bestPos, bestPart, bestKind, bestOrigin end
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
            if p ~= lp and enemyHasKatana(p) then markKatana(p, 1.5) end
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
        end)
        char.ChildRemoved:Connect(function(ch)
            if AIM_DEAD then return end
            if ch:IsA("Tool") and looksLikeKatana(ch) then markKatana(p, 0.5) end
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
        st = {lastPos = root.Position, lastT = now, vel = Vector3.zero, speed = 0,
              firstSeen = now, static = true, staticFrames = 0, smoothSpeed = 0}
        enemyState[plr] = st
        return
    end
    local dt = now - st.lastT
    if dt > 0.02 and dt < 0.5 then
        local dp = root.Position - st.lastPos
        local instSpeed = dp.Magnitude / dt
        st.smoothSpeed = st.smoothSpeed * 0.7 + instSpeed * 0.3
        if st.smoothSpeed < S.enemyStaticSpeed then
            st.staticFrames = st.staticFrames + 1
            if st.staticFrames >= S.staticFramesRequired then
                st.static = true
                st.vel = Vector3.zero
                st.speed = 0
            end
        else
            st.staticFrames = 0
            st.static = false
            st.vel = dp / dt
            st.speed = st.smoothSpeed
        end
    end
    st.lastPos = root.Position
    st.lastT = now
    st.dist = (root.Position - myRoot.Position).Magnitude
    st.hasKatana = enemyHasKatana(plr)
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
                    local st = enemyState[p]
                    local skipWall = st and st.static or false
                    local pos, part, isHead, kind, origin, safety = getBestAimPoint(char, origins, skipWall)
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
    if best then return best, bestPos, bestPart, bestHead, bestKind, bestOrigin end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            if char and alv(char) then
                local edge, part, isHead = getEdgeAimPoint(char, origins)
                if edge then return p, edge, part, isHead, "edge", origins[1] end
            end
        end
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

local function getLeadPosition(t, basePos)
    if not t then return basePos end
    local st = enemyState[t]
    if not st then return basePos end
    if st.static then return basePos end
    if not st.vel or st.speed < S.leadMinSpeed then return basePos end
    local leadVec = st.vel * S.leadTime
    if leadVec.Magnitude > S.maxLeadDistance then
        leadVec = leadVec.Unit * S.maxLeadDistance
    end
    if leadVec.Y > S.maxLeadUp then
        leadVec = Vector3.new(leadVec.X, S.maxLeadUp, leadVec.Z)
    end
    if leadVec.Y < -S.maxLeadUp then
        leadVec = Vector3.new(leadVec.X, -S.maxLeadUp, leadVec.Z)
    end
    return basePos + leadVec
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
            local st = enemyState[t]
            local skipWall = st and st.static or false
            pos, part, isHead, kind = getBestAimPoint(t.Character, origins, skipWall)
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
        local st = enemyState[t]
        local skipWall = st and st.static or false
        local hp, hpart, hkind = getHeadOnlyAimPoint(t.Character, origins, skipWall)
        if hp then pos, part, isHead, kind = hp, hpart, true, hkind end
    end

    if t and pos then
        local leadPos = getLeadPosition(t, pos)
        X.target = t
        X.aimPos = leadPos
        cown(true)
        lookDirect(cam, leadPos)
        fcDirect(leadPos)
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
    ACTIVE = true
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
    if not Util or not startEnum then return end

    local myChar = lp.Character
    if not myChar or not alv(myChar) then return end
    local myRoot = rt()
    if not myRoot then return end
    local origins = getMultiOrigins()
    if #origins == 0 then return end
    local fireOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

    local t = X.target
    local curPos, curPart, isHead = nil, nil, nil
    local skipWall = false
    if t and t.Character and alv(t.Character) then
        local est = enemyState[t]
        skipWall = est and est.static or false
        if enemyHasKatana(t) then t = nil else
            curPos, curPart, isHead = getBestAimPoint(t.Character, origins, skipWall)
        end
    end
    if not curPos then
        local nt, npos, npart, nhead = pickTarget(origins)
        if nt and npos then
            t, curPos, curPart, isHead = nt, npos, npart, nhead
            local est = enemyState[t]
            skipWall = est and est.static or false
        else
            return
        end
    end
    if not t or not curPos or not t.Character then return end

    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and (enemyRoot.Position - myRoot.Position).Magnitude or 9999
    local minDist = skipWall and 0.5 or S.minFireDist
    if distToEnemy < minDist then return end

    local finalPos = getLeadPosition(t, curPos)

    if not skipWall then
        if not (strictRayVisible(fireOrigin, finalPos, t.Character) and hasWallClearance(fireOrigin, finalPos, t.Character)) then
            if strictRayVisible(fireOrigin, curPos, t.Character) and hasWallClearance(fireOrigin, curPos, t.Character) then
                finalPos = curPos
            else
                local edge, epart, eisHead = getEdgeAimPoint(t.Character, origins)
                if edge then
                    finalPos = edge
                else
                    rageLastFire = tick() + 0.005
                    return
                end
            end
        end
    else
        if not strictRayVisible(fireOrigin, finalPos, t.Character) then
            if strictRayVisible(fireOrigin, curPos, t.Character) then
                finalPos = curPos
            else
                local edge, epart, eisHead = getEdgeAimPoint(t.Character, origins)
                if edge then
                    finalPos = edge
                else
                    rageLastFire = tick() + 0.005
                    return
                end
            end
        end
    end

    X.target = t
    X.aimPos = finalPos
    rageLastFire = tick()

    local aimCF = CFrame.lookAt(fireOrigin, finalPos)
    local head = t.Character:FindFirstChild("Head")
    local targetCF = head and head.CFrame or CFrame.new(finalPos)
    local objSpace = targetCF:ToObjectSpace(CFrame.new(finalPos))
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
