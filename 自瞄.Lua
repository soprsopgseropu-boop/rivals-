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

local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

local S = {
    on = false,
    range = 1000,
    fireCooldown = 0.025,
    ignoreTeam = true,
    katanaRange = 100,
    enterMeleeDist = 55,
    exitMeleeDist = 85,
    switchCooldown = 0.4,
    nearKatanaBlock = 50,
    wallBlockThreshold = 1.6,
    enemySpeedSkip = 150,
    camSmooth = 40,
    rootSmooth = 30,
    aimPosSmooth = 45,
    pickInterval = 0.04,
    headRescanInterval = 0.06,
    wallClearance = 1.5,
    closeRangeClearanceSkip = 2.0,
    closeRangeNoDistSkip = 3.0,
    closeRangeSkipAllChecks = 3.0,
    speedDropMinPrev = 15,
    speedDropMaxCur = 2,
    speedDropFrames = 3,
    extremeHighDy = 8.0,
    extremeLowDy = -8.0,
    normalDyMin = -2.0,
    normalDyMax = 2.0,
    farDist = 100.0,
    nearDist = 35.0,
    veryNearDist = 10.0,
    pointOverlapMin = 0.05,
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

local function hm()
    local c = lp.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end
local function rt()
    local c = lp.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end
local function alv(c)
    local h = c and c:FindFirstChildOfClass("Humanoid")
    if not h then return false end
    return h.Health > .001
        and h:GetState() ~= Enum.HumanoidStateType.Dead
        and c:IsDescendantOf(Workspace)
end
local function isAirborne()
    local h = hm()
    if not h then return false end
    local st = h:GetState()
    return st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall
end
local function isEnemyAirborne(char)
    local h = char and char:FindFirstChildOfClass("Humanoid")
    if not h then return false end
    local st = h:GetState()
    return st == Enum.HumanoidStateType.Jumping or st == Enum.HumanoidStateType.Freefall
end
local function isEnemyCrouching(char)
    local h = char and char:FindFirstChildOfClass("Humanoid")
    if not h then return false end
    return h.HipHeight and h.HipHeight < 1.5
end

local playerState = {
    lastPos = Vector3.zero, lastT = 0,
    vel = Vector3.zero, speed = 0, prevSpeed = 0,
    prevTargetPos = Vector3.zero,
}

local function updatePlayerState()
    local r = rt()
    if not r then return end
    local now = tick()
    if playerState.lastT > 0 then
        local dt = now - playerState.lastT
        if dt > 0.01 and dt < 0.5 then
            local dp = r.Position - playerState.lastPos
            playerState.vel = dp / dt
            playerState.prevSpeed = playerState.speed
            playerState.speed = dp.Magnitude / dt
        end
    end
    playerState.lastPos = r.Position
    playerState.lastT = now
end

local WALL_DIRS = {
    Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
    Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
}

local function isPlayerWallStuck()
    local r = rt()
    if not r then return false end
    rebuildWallFilter()
    local pos = r.Position
    local blocked = 0
    for _, d in ipairs(WALL_DIRS) do
        local res = Workspace:Raycast(pos, d * 3, wallParams)
        if res and res.Distance < S.wallBlockThreshold then
            blocked = blocked + 1
        end
    end
    return blocked >= 2
end

local speedDropCounter = 0
local function isPlayerSpeedDrop()
    if playerState.prevSpeed > S.speedDropMinPrev and playerState.speed < S.speedDropMaxCur then
        speedDropCounter = speedDropCounter + 1
        if speedDropCounter >= S.speedDropFrames then return true end
    else
        speedDropCounter = 0
    end
    return false
end

local function isPlayerBlocked()
    if isPlayerWallStuck() then return true end
    if isPlayerSpeedDrop() then return true end
    return false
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
    if dist < S.closeRangeClearanceSkip then return true end
    rebuildWallFilter()
    local res = Workspace:Raycast(origin, dv, wallParams)
    if not res then return true end
    if res.Distance < dist - S.wallClearance then return false end
    return true
end

local function getHeightClass(char, myOrigin)
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if not head or not head:IsA("BasePart") then return "normal" end
    local dy = head.Position.Y - myOrigin.Y
    if dy > S.extremeHighDy then return "extreme_high" end
    if dy > S.normalDyMax then return "high" end
    if dy < S.extremeLowDy then return "extreme_low" end
    if dy < S.normalDyMin then return "low" end
    return "normal"
end

local function getDistanceClass(char, myRoot)
    local root = char:FindFirstChild("HumanoidRootPart")
    if not root then return "far" end
    local d = (root.Position - myRoot.Position).Magnitude
    if d < S.closeRangeSkipAllChecks then return "very_close" end
    if d < S.veryNearDist then return "very_near" end
    if d < S.nearDist then return "near" end
    if d < S.farDist then return "mid" end
    return "far"
end

local function getHeadOffsetVec(head, kind)
    if not head then return Vector3.zero end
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
    if kind == "fronttop" then return Vector3.new(0, sz.Y * 0.3, -sz.Z * 0.35) end
    if kind == "frontbot" then return Vector3.new(0, -sz.Y * 0.3, -sz.Z * 0.35) end
    return Vector3.zero
end

local HEAD_ORDER_CTX = {
    normal = {"center","top_mid","left","right","bottom","topleft","topright","botleft","botright","front","back","top"},
    high = {"top_mid","center","top","topleft","topright","left","right","bottom","front","back"},
    extreme_high = {"top","top_mid","center","topleft","topright","fronttop","front","left","right"},
    low = {"center","bottom","botleft","botright","left","right","top_mid","front","back"},
    extreme_low = {"bottom","botleft","botright","center","left","right","frontbot","front"},
}

local function getHeadOrder(ctx)
    return HEAD_ORDER_CTX[ctx] or HEAD_ORDER_CTX.normal
end

local headOffsetCache = setmetatable({}, {__mode="k"})

local function resolveHeadAimPos(char, head, origin, ctx, dirFromEnemy)
    if not head or not head:IsA("BasePart") then return nil end
    local order = getHeadOrder(ctx)
    local cache = headOffsetCache[char]
    if cache and cache.ctx == ctx then
        local offVec = getHeadOffsetVec(head, cache.kind)
        local pos = head.Position + offVec
        if strictRayVisible(origin, pos, char) then
            return pos, cache.kind
        end
    end
    for _, kind in ipairs(order) do
        local offVec = getHeadOffsetVec(head, kind)
        local pos = head.Position + offVec
        if strictRayVisible(origin, pos, char) then
            headOffsetCache[char] = {kind = kind, ctx = ctx}
            return pos, kind
        end
    end
    if dirFromEnemy then
        local dot = dirFromEnemy:Dot(head.CFrame.LookVector)
        if dot < -0.3 then
            local p = head.Position + Vector3.new(0, 0, head.Size.Z * 0.35)
            if strictRayVisible(origin, p, char) then
                headOffsetCache[char] = {kind = "back", ctx = ctx}
                return p, "back"
            end
        elseif dot > 0.3 then
            local p = head.Position + Vector3.new(0, 0, -head.Size.Z * 0.35)
            if strictRayVisible(origin, p, char) then
                headOffsetCache[char] = {kind = "front", ctx = ctx}
                return p, "front"
            end
        end
    end
    headOffsetCache[char] = nil
    return nil, nil
end

local function applyHeightPush(char, head, basePos, origin, ctx)
    if not head then return basePos end
    local myRoot = rt()
    if not myRoot then return basePos end
    local myOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)
    local dy = head.Position.Y - myOrigin.Y
    if dy > S.normalDyMin and dy < S.normalDyMax then return basePos end
    local dist = (head.Position - myOrigin).Magnitude
    if dist < 0.1 then return basePos end
    local angle = math.atan2(dy, dist)
    local pushY = math.sin(angle) * head.Size.Y * 0.35
    local maxPush = head.Size.Y * 0.4
    if pushY > maxPush then pushY = maxPush end
    if pushY < -maxPush then pushY = -maxPush end
    if math.abs(pushY) < 0.02 then return basePos end
    local newPos = Vector3.new(basePos.X, basePos.Y + pushY, basePos.Z)
    if strictRayVisible(myOrigin, newPos, char) then return newPos end
    local mid = Vector3.new(basePos.X, basePos.Y + pushY * 0.5, basePos.Z)
    if strictRayVisible(myOrigin, mid, char) then return mid end
    return basePos
end

local BODY_ORDER_DEFAULT = {
    "UpperTorso","LowerTorso","Torso",
    "LeftUpperArm","RightUpperArm","Left Arm","Right Arm",
    "LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg",
}
local BODY_ORDER_HIGH = {
    "UpperTorso","Torso","LowerTorso",
    "Left Arm","Right Arm","LeftUpperArm","RightUpperArm",
    "Left Leg","Right Leg","LeftUpperLeg","RightUpperLeg",
}
local BODY_ORDER_LOW = {
    "Torso","LowerTorso","UpperTorso",
    "LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg",
    "LeftUpperArm","RightUpperArm","Left Arm","Right Arm",
}

local function findBodyPart(char, name)
    local p = char:FindFirstChild(name)
    if p and p:IsA("BasePart") then return p end
    if name == "UpperTorso" or name == "LowerTorso" then
        local alt = char:FindFirstChild("Torso")
        if alt and alt:IsA("BasePart") then return alt end
    elseif name == "LeftUpperArm" then
        local alt = char:FindFirstChild("Left Arm")
        if alt and alt:IsA("BasePart") then return alt end
    elseif name == "RightUpperArm" then
        local alt = char:FindFirstChild("Right Arm")
        if alt and alt:IsA("BasePart") then return alt end
    elseif name == "LeftUpperLeg" then
        local alt = char:FindFirstChild("Left Leg")
        if alt and alt:IsA("BasePart") then return alt end
    elseif name == "RightUpperLeg" then
        local alt = char:FindFirstChild("Right Leg")
        if alt and alt:IsA("BasePart") then return alt end
    end
    return nil
end

local function getBodyOrder(ctx)
    if ctx == "high" or ctx == "extreme_high" then return BODY_ORDER_HIGH end
    if ctx == "low" or ctx == "extreme_low" then return BODY_ORDER_LOW end
    return BODY_ORDER_DEFAULT
end

local function getBodyAimPos(char, origin, ctx)
    local order = getBodyOrder(ctx)
    for _, name in ipairs(order) do
        local part = findBodyPart(char, name)
        if part then
            if strictRayVisible(origin, part.Position, char) then
                return part.Position, part, name
            end
            local sz = part.Size
            local offsets = {
                Vector3.new(sz.X * 0.4, 0, 0),
                Vector3.new(-sz.X * 0.4, 0, 0),
                Vector3.new(0, sz.Y * 0.35, 0),
                Vector3.new(0, -sz.Y * 0.35, 0),
            }
            for _, off in ipairs(offsets) do
                local pos = part.Position + off
                if strictRayVisible(origin, pos, char) then
                    return pos, part, name
                end
            end
        end
    end
    return nil, nil, nil
end

local function getBestRealAimPoint(char, origin, myOrigin)
    if not char or not origin then return nil end
    local ctx = myOrigin and getHeightClass(char, myOrigin) or "normal"
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    local enemyRoot = char:FindFirstChild("HumanoidRootPart")

    if head and head:IsA("BasePart") then
        local headVisibleAny = false
        for _, kind in ipairs(getHeadOrder(ctx)) do
            local pos = head.Position + getHeadOffsetVec(head, kind)
            if strictRayVisible(origin, pos, char) then
                headVisibleAny = true
                break
            end
        end

        if headVisibleAny then
            local dirFromEnemy
            if enemyRoot then
                dirFromEnemy = (origin - enemyRoot.Position).Unit
            end
            local headPos = resolveHeadAimPos(char, head, origin, ctx, dirFromEnemy)
            if headPos then
                local pushed = applyHeightPush(char, head, headPos, origin, ctx)
                return pushed, head, true, "head_" .. ctx
            end
        end
    end

    local bodyPos, bodyPart, bodyName = getBodyAimPos(char, origin, ctx)
    if bodyPos then
        return bodyPos, bodyPart, false, "body_" .. (bodyName or "unknown") .. "_" .. ctx
    end

    if head and head:IsA("BasePart") then
        for _, kind in ipairs(getHeadOrder(ctx)) do
            local pos = head.Position + getHeadOffsetVec(head, kind)
            if strictRayVisible(origin, pos, char) then
                return pos, head, true, "head_ctx_retry_" .. ctx
            end
        end
    end

    return nil, nil, false, nil
end

local function isHeadVisibleAny(char, origin, ctx)
    if not char or not origin then return false end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if not head or not head:IsA("BasePart") then return false end
    for _, kind in ipairs(getHeadOrder(ctx or "normal")) do
        local pos = head.Position + getHeadOffsetVec(head, kind)
        if strictRayVisible(origin, pos, char) then
            return true
        end
    end
    return false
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

local function looksLikeKatana(obj)
    if not obj then return false end
    return obj.Name:lower():find("katana", 1, true) ~= nil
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
                        if cls == "Melee" and name:find("katana", 1, true) then
                            return true
                        end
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
                        if (sub:IsA("BasePart") or sub:IsA("Model")) and looksLikeKatana(sub) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return isKatanaActive(plr)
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
    local bases = {
        lp.PlayerScripts.Modules.Items,
        lp.PlayerScripts.Modules.ItemTypes,
        ReplicatedStorage.Modules.ItemTypes,
        ReplicatedStorage.Modules.Items,
    }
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
    while task.wait(0.02) do
        if AIM_DEAD then return end
        if not RUNNING then continue end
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
                if s:find("block") or s:find("parry") or s:find("deflect") then
                    markKatana(p, 1.2)
                end
            end)
        end
    end
    local function watchPlayer(p)
        if AIM_DEAD or p == lp then return end
        if p.Character then watchChar(p, p.Character) end
        p.CharacterAdded:Connect(function(c)
            if AIM_DEAD then return end
            watchChar(p, c)
        end)
    end
    for _, p in ipairs(Players:GetPlayers()) do watchPlayer(p) end
    Players.PlayerAdded:Connect(function(p)
        if AIM_DEAD then return end
        watchPlayer(p)
    end)
end)

local reloadPauseUntil = 0
addConn(UIS.InputBegan:Connect(function(input, gameProcessed)
    if AIM_DEAD or gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.R then reloadPauseUntil = tick() + 1.8 end
end))

local X = {
    TK = {"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    tc = setmetatable({}, {__mode="k"}),
    co = false, ct = nil,
    lk = false, sa = true,
    target = nil,
    aimPos = nil,
    aimOrigin = nil,
    allKatana = false,
    lastPick = 0,
    lastHeadScan = 0,
    lastSwitch = 0,
    targetDistClass = "far",
    targetHeightClass = "normal",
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
        st = {lastPos = root.Position, lastT = now, vel = Vector3.zero, speed = 0}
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
    st.airborne = isEnemyAirborne(char)
    st.crouching = isEnemyCrouching(char)
end

local function countKatanaNear(range)
    local count = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local st = enemyState[p]
            if st and st.hasKatana and st.dist and st.dist < range then count = count + 1 end
        end
    end
    return count
end

local function isPathBlockedByKatana(origin, targetPos, excludeChar)
    local dv = targetPos - origin
    local dist = dv.Magnitude
    if dist < 1 then return false end
    local dir = dv.Unit
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character and p.Character ~= excludeChar then
            local st = enemyState[p]
            if st and st.hasKatana then
                local kchar = p.Character
                local kroot = kchar:FindFirstChild("HumanoidRootPart")
                local khead = kchar:FindFirstChild("Head")
                if kroot then
                    local points = {kroot.Position}
                    if khead then points[2] = khead.Position end
                    for _, point in ipairs(points) do
                        local toK = point - origin
                        local proj = toK:Dot(dir)
                        if proj > 1 and proj < dist - 1 then
                            local perp = (toK - dir * proj).Magnitude
                            if perp < 5 then return true end
                        end
                    end
                end
            end
        end
    end
    return false
end

local function pickTargetFromOrigin(origin, myOrigin)
    local m = tid(lp)
    local myRoot = rt()
    if not myRoot or not origin then return nil end

    local cands = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local st = enemyState[p] or {}
                if not (st.speed and st.speed > S.enemySpeedSkip) then
                    cands[#cands + 1] = {
                        p = p,
                        d = (root.Position - myRoot.Position).Magnitude,
                        katana = st.hasKatana or st.katanaActive or isKatanaActive(p),
                    }
                end
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)

    for i = 1, #cands do
        local c = cands[i]
        local char = c.p.Character
        if char and alv(char) then
            local pos, part, isHead, tag = getBestRealAimPoint(char, origin, myOrigin)
            if pos then
                return c.p, pos, part, isHead, tag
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
    if on then
        if not X.co then X.co = true X.ct = cam.CameraType end
        if cam.CameraType ~= Enum.CameraType.Scriptable then
            cam.CameraType = Enum.CameraType.Scriptable
        end
    elseif X.co then
        X.co = false
        cam.CameraType = X.ct or Enum.CameraType.Custom
    end
end

local function lookSmooth(cam, tp, dt)
    if not cam or not tp then return end
    local cpos
    if isAirborne() then
        local r = rt()
        if not r then return end
        cpos = Vector3.new(r.Position.X, r.Position.Y + 3, r.Position.Z)
    else
        cpos = cam.CFrame.Position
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
    if h.AutoRotate then h.AutoRotate = false end
    if not X.lk then X.lk = true X.sa = h.AutoRotate end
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
    X.target, X.aimPos, X.aimOrigin = nil, nil, nil
    resetAimSmooth()
end

local function setAimTarget(t, pos, origin, distClass, heightClass)
    X.target = t
    X.aimPos = pos
    X.aimOrigin = origin
    X.targetDistClass = distClass or X.targetDistClass
    X.targetHeightClass = heightClass or X.targetHeightClass
end

local function updateAim(dt)
    if AIM_DEAD or not RUNNING or not S.on then
        if X.co or X.lk then rel() cown(false) end
        return
    end

    updatePlayerState()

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

    local distToNearest = 9999
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character then
            local r = p.Character:FindFirstChild("HumanoidRootPart")
            if r then
                local d = (r.Position - myRoot.Position).Magnitude
                if d < distToNearest then distToNearest = d end
            end
        end
    end
    local closeRange = distToNearest < S.closeRangeSkipAllChecks

    if not closeRange and isPlayerBlocked() then
        clearAim(); rel() cown(false); return
    end

    local now = tick()
    local t = X.target
    if t and (not t.Character or not alv(t.Character)) then t = nil end

    local pos, part, isHead, tag = nil, nil, nil, nil
    if t then
        pos, part, isHead, tag = getBestRealAimPoint(t.Character, primaryOrigin, primaryOrigin)
        if not pos then
            pos, part, isHead, tag = getBestRealAimPoint(t.Character, headOrigin, primaryOrigin)
        end
    end

    if not pos then
        if now - X.lastPick > S.pickInterval then
            X.lastPick = now
            local nt, npos, npart, nhead, ntag = pickTargetFromOrigin(primaryOrigin, primaryOrigin)
            if not nt then
                nt, npos, npart, nhead, ntag = pickTargetFromOrigin(headOrigin, primaryOrigin)
            end
            if nt and npos then
                t, pos, part, isHead, tag = nt, npos, npart, nhead, ntag
            end
        end
    end

    if now - X.lastHeadScan > S.headRescanInterval then
        X.lastHeadScan = now
        if t and t.Character and alv(t.Character) then
            local ctx = getHeightClass(t.Character, primaryOrigin)
            if not isHeadVisibleAny(t.Character, primaryOrigin, ctx) then
                local nt, npos, npart, nhead, ntag = pickTargetFromOrigin(primaryOrigin, primaryOrigin)
                if nt and nhead then
                    t, pos, part, isHead, tag = nt, npos, npart, nhead, ntag
                end
            end
        end
    end

    if t and pos then
        local smoothPos
        if closeRange then
            smoothPos = pos
            aimSmooth.pos = pos
            aimSmooth.t = t
        else
            smoothPos = smoothAimPos(t, pos, dt)
        end
        local dClass = getDistanceClass(t.Character, myRoot)
        local hClass = getHeightClass(t.Character, primaryOrigin)
        setAimTarget(t, smoothPos, primaryOrigin, dClass, hClass)
        cown(true)
        lookSmooth(cam, smoothPos, dt)
        fcSmooth(smoothPos, dt)
        return
    end

    clearAim()
    rel() cown(false)
end

local katanaWatch = {
    switched = false,
    originalSlot = nil,
    lastSwitchT = 0,
}

local function ensureMeleeWeapon()
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return false end
    local items = lf.Items
    if type(items) ~= "table" then return false end
    for _, item in ipairs(items) do
        local cls = (item.Info and item.Info.Class) or item.Class
        if cls == "Melee" then
            local slot = item.Data and item.Data.ItemIndex
            if slot and slot >= 1 then
                local okk = pcall(lf.EquipItem, lf, slot)
                return okk
            end
        end
    end
    return false
end

local function shouldSwitchToMelee()
    local nearest = nearestKatanaDistance()
    if katanaWatch.switched then
        return nearest <= S.exitMeleeDist
    else
        if nearest <= S.enterMeleeDist then return true end
        if countKatanaNear(S.katanaRange) >= 2 then return true end
        return false
    end
end

local function restoreMeleeWeapon()
    if not katanaWatch.switched then return end
    local lf = FighterController and FighterController.LocalFighter
    if lf and katanaWatch.originalSlot then
        pcall(lf.EquipItem, lf, katanaWatch.originalSlot)
    end
    katanaWatch.switched = false
    katanaWatch.originalSlot = nil
end

local lastEnemyStateUpdate = 0

addConn(RunService.Heartbeat:Connect(function()
    if AIM_DEAD then return end
    updatePlayerState()

    local now = tick()
    if now - lastEnemyStateUpdate > 0.02 then
        lastEnemyStateUpdate = now
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp then updateEnemyState(p) end
        end
    end
    if not RUNNING or not S.on then restoreMeleeWeapon(); return end

    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    local cur = lf.EquippedItem
    local curClass = cur and ((cur.Info and cur.Info.Class) or cur.Class)

    local shouldSwitch = shouldSwitchToMelee()
    local canSwitch = (now - katanaWatch.lastSwitchT) >= S.switchCooldown

    if shouldSwitch then
        if curClass ~= "Melee" and not katanaWatch.switched and canSwitch then
            if ensureMeleeWeapon() then
                katanaWatch.originalSlot = cur and cur.Data and cur.Data.ItemIndex
                katanaWatch.switched = true
                katanaWatch.lastSwitchT = now
            end
        end
    else
        if katanaWatch.switched and canSwitch then
            restoreMeleeWeapon()
            katanaWatch.lastSwitchT = now
        end
    end
end))

local rageLastFire = 0

local function tryFire()
    if AIM_DEAD or not RUNNING or not S.on then return end
    if tick() < reloadPauseUntil then return end

    if katanaWatch.switched then return end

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
    local curPos, curPart, isHead, tag = nil, nil, nil, nil

    if t and t.Character and alv(t.Character) then
        local est = enemyState[t]
        if est and est.speed and est.speed > S.enemySpeedSkip then
            rageLastFire = tick() + 0.05; return
        end
        curPos, curPart, isHead, tag = getBestRealAimPoint(t.Character, primaryOrigin, primaryOrigin)
        if not curPos then
            curPos, curPart, isHead, tag = getBestRealAimPoint(t.Character, headOrigin, primaryOrigin)
            if curPos then primaryOrigin = headOrigin end
        end
    end

    if not curPos then
        local nt, npos, npart, nhead, ntag = pickTargetFromOrigin(primaryOrigin, primaryOrigin)
        if not nt then
            nt, npos, npart, nhead, ntag = pickTargetFromOrigin(headOrigin, primaryOrigin)
            if nt then primaryOrigin = headOrigin end
        end
        if nt and npos then
            t, curPos, curPart, isHead, tag = nt, npos, npart, nhead, ntag
        else
            return
        end
    end

    if not t or not curPos or not t.Character then return end

    local myNewRoot = rt()
    local myNewOrigin = myNewRoot and (myNewRoot.Position + Vector3.new(0, 1.0, 0)) or primaryOrigin
    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and myNewRoot and (enemyRoot.Position - myNewRoot.Position).Magnitude or 9999
    local closeRange = distToEnemy < S.closeRangeSkipAllChecks

    if myNewRoot and isPlayerBlocked() and not closeRange then
        clearAim()
        return
    end

    if not closeRange then
        if not strictRayVisible(primaryOrigin, curPos, t.Character) then
            rageLastFire = tick() + 0.01
            return
        end
        if not strictRayVisible(myNewOrigin, curPos, t.Character) then
            local hp, hpart, hhead, htag = getBestRealAimPoint(t.Character, myNewOrigin, myNewOrigin)
            if hp then
                curPos, curPart, isHead, tag = hp, hpart, hhead, htag
            else
                rageLastFire = tick() + 0.01
                return
            end
        end
        if not hasWallClearance(myNewOrigin, curPos, t.Character) then
            rageLastFire = tick() + 0.02
            return
        end
        local camCheck = Workspace.CurrentCamera
        if camCheck then
            local camPos = camCheck.CFrame.Position
            if (camPos - curPos).Magnitude < 200 then
                if not strictRayVisible(camPos, curPos, t.Character) then
                    local side1 = curPos + Vector3.new(0.5, 0, 0)
                    local side2 = curPos - Vector3.new(0.5, 0, 0)
                    if not strictRayVisible(camPos, side1, t.Character) and not strictRayVisible(camPos, side2, t.Character) then
                        rageLastFire = tick() + 0.02
                        return
                    end
                end
            end
        end
    end

    if distToEnemy < S.closeRangeNoDistSkip then return end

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

    if not closeRange and isPathBlockedByKatana(myNewOrigin, curPos, t.Character) then
        rageLastFire = tick() + 0.15
        return
    end

    local dClass = getDistanceClass(t.Character, myNewRoot or myRoot)
    local hClass = getHeightClass(t.Character, myNewOrigin)
    setAimTarget(t, curPos, myNewOrigin, dClass, hClass)

    rageLastFire = tick()
    local aimCF = CFrame.lookAt(myNewOrigin, curPos)
    local head = t.Character:FindFirstChild("Head")
    local targetCF = head and head.CFrame or CFrame.new(curPos)
    local offset = Vector3.new(
        (math.random() - 0.5) * 0.0008,
        (math.random() - 0.5) * 0.0008,
        (math.random() - 0.5) * 0.0008)
    local aimedPos = curPos + offset
    local objSpace = targetCF:ToObjectSpace(CFrame.new(aimedPos))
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
    if AIM_DEAD or not RUNNING or not S.on then return end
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
    headOffsetCache[lp.Character] = nil
    rel() cown(false)
end))

local gui = Instance.new("ScreenGui")
gui.Name = "AimToggleBtn"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 2147483647
if not pcall(function() gui.Parent = CoreGui end) then gui.Parent = PlayerGui end

local btn = Instance.new("TextButton")
btn.Size = UDim2.fromOffset(70, 30)
btn.Position = UDim2.new(0, 20, 0, 120)
btn.BackgroundColor3 = Color3.fromRGB(34, 34, 34)
btn.TextColor3 = Color3.new(1, 1, 1)
btn.TextSize = 14
btn.Font = Enum.Font.GothamBold
btn.Text = "AIM: OFF"
btn.AutoButtonColor = false
btn.BorderSizePixel = 0
btn.Active = true
btn.ZIndex = 100
btn.Parent = gui
Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(150, 150, 150)
stroke.Thickness = 1.5
stroke.Parent = btn

local function refreshBtn()
    if S.on and RUNNING and not AIM_DEAD then
        btn.BackgroundColor3 = Color3.new(1, 1, 1)
        btn.TextColor3 = Color3.new(0, 0, 0)
        btn.Text = "AIM: ON"
        stroke.Color = Color3.new(1, 1, 1)
    else
        btn.BackgroundColor3 = Color3.fromRGB(34, 34, 34)
        btn.TextColor3 = Color3.new(1, 1, 1)
        btn.Text = "AIM: OFF"
        stroke.Color = Color3.fromRGB(150, 150, 150)
    end
end

local function pauseCleanup()
    S.on = false
    RUNNING = false
    clearAim()
    X.allKatana = false
    pcall(rel); pcall(cown, false)
    restoreMeleeWeapon()
    reloadPauseUntil = 0
    refreshBtn()
end

local function startAim()
    if AIM_DEAD then return false end
    RUNNING = true
    S.on = true
    refreshBtn()
    return true
end

local function destroyAll()
    if AIM_DEAD then return end
    AIM_DEAD = true
    RUNNING = false
    S.on = false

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
    X.target = nil; X.aimPos = nil; X.aimOrigin = nil
    X.allKatana = false
    restoreMeleeWeapon()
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
    getgenv().AimScriptStop = pauseCleanup
    getgenv().AimScriptDestroy = destroyAll
    getgenv().AimScriptLoaded = true
end

refreshBtn()

btn.MouseButton1Click:Connect(function()
    if AIM_DEAD then return end
    if S.on and RUNNING then pauseCleanup() else startAim() end
end)

local dragging = false
local dragTarget = nil
local dragStart, startPos

local function bindDrag(b)
    b.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragTarget = b
            dragStart = i.Position
            startPos = b.Position
        end
    end)
end
bindDrag(btn)

UIS.InputChanged:Connect(function(i)
    if not dragging or not dragTarget then return end
    if i.UserInputType ~= Enum.UserInputType.MouseMovement and i.UserInputType ~= Enum.UserInputType.Touch then return end
    local d = i.Position - dragStart
    if d.Magnitude < 6 then return end
    dragTarget.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end)

UIS.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = false
        dragTarget = nil
    end
end)
