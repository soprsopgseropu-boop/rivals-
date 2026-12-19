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
local GR = Color3.fromRGB(150, 150, 150)

local holder = Instance.new("Frame")
holder.Size = UDim2.fromOffset(120, 24)
holder.Position = UDim2.fromOffset(30, 140)
holder.BackgroundTransparency = 1
holder.Active = true
holder.Parent = gui

local box = Instance.new("TextButton")
box.Size = UDim2.fromOffset(16, 16)
box.Position = UDim2.new(0, 3, 0.5, -8)
box.BackgroundColor3 = ELc
box.Text = ""
box.AutoButtonColor = false
box.BorderSizePixel = 0
box.Parent = holder
Instance.new("UICorner", box).CornerRadius = UDim.new(0, 4)

local boxStroke = Instance.new("UIStroke")
boxStroke.Color = GR
boxStroke.Thickness = 1
boxStroke.Transparency = 0.5
boxStroke.Parent = box

local label = Instance.new("TextLabel")
label.Size = UDim2.new(1, -26, 1, 0)
label.Position = UDim2.new(0, 24, 0, 0)
label.BackgroundTransparency = 1
label.Text = "自瞄：關"
label.TextColor3 = W
label.TextSize = 11
label.Font = Enum.Font.Gotham
label.TextXAlignment = Enum.TextXAlignment.Left
label.Parent = holder

local AIM_DEAD = false
local RUNNING = false

local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

local S = {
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
    camSmooth = 80,
    rootSmooth = 60,
    aimPosSmooth = 80,
    pickInterval = 0.015,
    headRescanInterval = 0.025,
    wallClearance = 1.5,
    closeRangeClearanceSkip = 2.0,
    closeRangeNoDistSkip = 3.0,
    closeRangeSkipAllChecks = 3.0,
    speedDropMinPrev = 15,
    speedDropMaxCur = 2,
    speedDropFrames = 3,
    wallProbeDist = 5.0,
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

local wallProbeParams = RaycastParams.new()
wallProbeParams.FilterType = Enum.RaycastFilterType.Exclude
wallProbeParams.RespectCanCollide = false
local function rebuildProbeFilter(targetChar)
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character and p.Character ~= targetChar then list[#list + 1] = p.Character end
    end
    wallProbeParams.FilterDescendantsInstances = list
end

local PROBE_DIRS = {
    Vector3.new(1,0,0), Vector3.new(-1,0,0),
    Vector3.new(0,1,0), Vector3.new(0,-1,0),
    Vector3.new(0,0,1), Vector3.new(0,0,-1),
}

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

local playerState = {lastPos = Vector3.zero, lastT = 0, vel = Vector3.zero, speed = 0, prevSpeed = 0}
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

local WALL_DIRS = {Vector3.new(1,0,0), Vector3.new(-1,0,0), Vector3.new(0,0,1), Vector3.new(0,0,-1)}
local function isPlayerWallStuck()
    local r = rt()
    if not r then return false end
    rebuildWallFilter()
    local pos = r.Position
    local blocked = 0
    for _, d in ipairs(WALL_DIRS) do
        local res = Workspace:Raycast(pos, d * 3, wallParams)
        if res and res.Distance < S.wallBlockThreshold then blocked = blocked + 1 end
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

local function wallDistanceScore(pos, targetChar)
    rebuildProbeFilter(targetChar)
    local minDist = S.wallProbeDist
    for _, d in ipairs(PROBE_DIRS) do
        local res = Workspace:Raycast(pos, d * S.wallProbeDist, wallProbeParams)
        if res and res.Distance < minDist then
            minDist = res.Distance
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
    return Vector3.zero
end

local HEAD_KINDS = {
    "upper_center","upper_top","top","center",
    "left","right","bottom",
    "topleft","topright","botleft","botright",
    "front","back",
}

local function evaluateHeadPoints(char, head, origin)
    if not head or not head:IsA("BasePart") then return nil end
    local bestPos, bestScore, bestKind = nil, -1, nil
    for _, kind in ipairs(HEAD_KINDS) do
        local rawPos = head.Position + getHeadOffsetVec(head, kind)
        local pos = clampToHeadBounds(rawPos, head)
        if strictRayVisible(origin, pos, char) then
            local score = wallDistanceScore(pos, char)
            if score > bestScore then
                bestScore = score
                bestPos = pos
                bestKind = kind
            end
        end
    end
    if bestPos then return bestPos, head, bestKind, bestScore end
    return nil
end

local BODY_ORDER = {
    "UpperTorso","LowerTorso","Torso",
    "LeftUpperArm","RightUpperArm","Left Arm","Right Arm",
    "LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg",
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

local function evaluateBodyPoints(char, origin)
    local bestPos, bestPart, bestName, bestScore = nil, nil, nil, -1
    for _, name in ipairs(BODY_ORDER) do
        local part = findBodyPart(char, name)
        if part then
            local sz = part.Size
            local offsets = {
                {Vector3.zero, "center"},
                {Vector3.new(sz.X * 0.4, 0, 0), "right"},
                {Vector3.new(-sz.X * 0.4, 0, 0), "left"},
                {Vector3.new(0, sz.Y * 0.35, 0), "top"},
                {Vector3.new(0, -sz.Y * 0.35, 0), "bottom"},
            }
            for _, entry in ipairs(offsets) do
                local pos = part.Position + entry[1]
                if strictRayVisible(origin, pos, char) then
                    local score = wallDistanceScore(pos, char)
                    if score > bestScore then
                        bestScore = score
                        bestPos = pos
                        bestPart = part
                        bestName = name
                    end
                end
            end
        end
    end
    if bestPos then return bestPos, bestPart, bestName, bestScore end
    return nil
end

local function getBestRealAimPoint(char, origin)
    if not char or not origin then return nil end
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        local pos, part, kind, score = evaluateHeadPoints(char, head, origin)
        if pos then
            return pos, part, true, "head_" .. (kind or "?"), score
        end
    end
    local bp, bpart, bname, bscore = evaluateBodyPoints(char, origin)
    if bp then
        return bp, bpart, false, "body_" .. (bname or "?") .. "_" .. "x", bscore
    end
    return nil, nil, false, nil, 0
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
    target = nil, aimPos = nil, aimOrigin = nil,
    lastPick = 0, lastHeadScan = 0, lastSwitch = 0,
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
    if not st then st = {lastPos = root.Position, lastT = now, vel = Vector3.zero, speed = 0} enemyState[plr] = st end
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

local function pickTargetFromOrigin(origin)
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
                    cands[#cands + 1] = {p = p, d = (root.Position - myRoot.Position).Magnitude, katana = st.hasKatana or st.katanaActive or isKatanaActive(p)}
                end
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)
    for i = 1, #cands do
        local c = cands[i]
        local char = c.p.Character
        if char and alv(char) then
            local pos, part, isHead, tag, score = getBestRealAimPoint(char, origin)
            if pos then return c.p, pos, part, isHead, tag end
        end
    end
    return nil
end

local aimSmooth = {pos = nil, t = nil}
local function smoothAimPos(t, targetPos, dt)
    if not aimSmooth.pos or aimSmooth.t ~= t then aimSmooth.pos = targetPos aimSmooth.t = t return targetPos end
    local alpha = math.clamp(dt * S.aimPosSmooth, 0.5, 0.99)
    aimSmooth.pos = aimSmooth.pos:Lerp(targetPos, alpha)
    return aimSmooth.pos
end
local function resetAimSmooth() aimSmooth.pos = nil aimSmooth.t = nil end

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
    local dir = tp - cpos
    if dir.Magnitude < 0.1 then return end
    local desired = CFrame.lookAt(Vector3.zero, dir)
    local cur = cam.CFrame.Rotation
    local alpha = math.clamp(dt * S.camSmooth, 0.5, 0.995)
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
    local alpha = math.clamp(dt * S.rootSmooth, 0.4, 0.95)
    r.CFrame = CFrame.new(p) * cur:Lerp(desired, alpha)
end

local function rel()
    if not X.lk then return end
    X.lk = false
    local h = hm()
    if h then h.AutoRotate = X.sa end
end

local function clearAim() X.target, X.aimPos, X.aimOrigin = nil, nil, nil resetAimSmooth() end
local function setAimTarget(t, pos, origin) X.target = t X.aimPos = pos X.aimOrigin = origin end

local function updateAim(dt)
    if AIM_DEAD or not RUNNING then
        if X.co or X.lk then rel() cown(false) end
        return
    end
    updatePlayerState()
    local cam = Workspace.CurrentCamera
    local myChar = lp.Character
    if not myChar or not alv(myChar) then clearAim() rel() cown(false) return end
    local myRoot = rt()
    if not myRoot then clearAim() rel() cown(false) return end

    local primaryOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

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
    if not closeRange and isPlayerBlocked() then clearAim() rel() cown(false) return end

    local now = tick()
    local t = X.target
    if t and (not t.Character or not alv(t.Character)) then t = nil end

    local pos, part, isHead, tag = nil, nil, nil, nil
    if t then
        pos, part, isHead, tag = getBestRealAimPoint(t.Character, primaryOrigin)
    end

    if not pos then
        if now - X.lastPick > S.pickInterval then
            X.lastPick = now
            local nt, npos, npart, nhead, ntag = pickTargetFromOrigin(primaryOrigin)
            if nt and npos then t, pos, part, isHead, tag = nt, npos, npart, nhead, ntag end
        end
    end

    if t and t.Character and alv(t.Character) then
        local freshPos, freshPart, freshIsHead, freshTag = getBestRealAimPoint(t.Character, primaryOrigin)
        if freshPos then
            pos, part, isHead, tag = freshPos, freshPart, freshIsHead, freshTag
        end
    end

    if t and pos then
        local smoothPos = smoothAimPos(t, pos, dt)
        setAimTarget(t, smoothPos, primaryOrigin)
        cown(true)
        lookSmooth(cam, smoothPos, dt)
        fcSmooth(smoothPos, dt)
        return
    end

    clearAim()
    rel() cown(false)
end

local katanaWatch = {switched = false, originalSlot = nil, lastSwitchT = 0}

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
    if katanaWatch.switched then return nearest <= S.exitMeleeDist end
    if nearest <= S.enterMeleeDist then return true end
    if countKatanaNear(S.katanaRange) >= 2 then return true end
    return false
end

local function restoreMeleeWeapon()
    if not katanaWatch.switched then return end
    local lf = FighterController and FighterController.LocalFighter
    if lf and katanaWatch.originalSlot then pcall(lf.EquipItem, lf, katanaWatch.originalSlot) end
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
    if not RUNNING then restoreMeleeWeapon() return end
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
    if AIM_DEAD or not RUNNING then return end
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

    local primaryOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

    local t = X.target
    local curPos, curPart, isHead, tag = nil, nil, nil, nil

    if t and t.Character and alv(t.Character) then
        local est = enemyState[t]
        if est and est.speed and est.speed > S.enemySpeedSkip then rageLastFire = tick() + 0.05 return end
        curPos, curPart, isHead, tag = getBestRealAimPoint(t.Character, primaryOrigin)
    end

    if not curPos then
        local nt, npos, npart, nhead, ntag = pickTargetFromOrigin(primaryOrigin)
        if nt and npos then t, curPos, curPart, isHead, tag = nt, npos, npart, nhead, ntag else return end
    end

    if not t or not curPos or not t.Character then return end

    local myNewRoot = rt()
    local myNewOrigin = myNewRoot and (myNewRoot.Position + Vector3.new(0, 1.0, 0)) or primaryOrigin
    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and myNewRoot and (enemyRoot.Position - myNewRoot.Position).Magnitude or 9999
    local closeRange = distToEnemy < S.closeRangeSkipAllChecks

    if myNewRoot and isPlayerBlocked() and not closeRange then clearAim() return end

    if not closeRange then
        if not strictRayVisible(myNewOrigin, curPos, t.Character) then
            local hp, hpart, hhead, htag = getBestRealAimPoint(t.Character, myNewOrigin)
            if hp then curPos, curPart, isHead, tag = hp, hpart, hhead, htag else rageLastFire = tick() + 0.01 return end
        end
        if not hasWallClearance(myNewOrigin, curPos, t.Character) then rageLastFire = tick() + 0.02 return end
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

    setAimTarget(t, curPos, myNewOrigin)

    rageLastFire = tick()
    local aimCF = CFrame.lookAt(myNewOrigin, curPos)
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
    if AIM_DEAD or not RUNNING then return end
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

local function refreshUI()
    if RUNNING then
        box.BackgroundColor3 = W
        box.Text = "✓"
        box.TextColor3 = BK
        box.TextSize = 11
        box.Font = Enum.Font.GothamBold
        boxStroke.Color = W
        boxStroke.Transparency = 0
        label.Text = "自瞄：開"
    else
        box.BackgroundColor3 = ELc
        box.Text = ""
        boxStroke.Color = GR
        boxStroke.Transparency = 0.5
        label.Text = "自瞄：關"
    end
end
refreshUI()

local function pauseCleanup()
    RUNNING = false
    clearAim()
    pcall(rel); pcall(cown, false)
    restoreMeleeWeapon()
    reloadPauseUntil = 0
    refreshUI()
end

local function startAim()
    if AIM_DEAD then return false end
    RUNNING = true
    refreshUI()
    return true
end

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
    X.co = false X.lk = false
    clearAim()
    restoreMeleeWeapon()
    disconnectAll()
    pcall(function() gui:Destroy() end)
end

box.MouseButton1Click:Connect(function()
    if RUNNING then pauseCleanup() else startAim() end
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

local holdConn = nil
holder.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        if holdConn then holdConn:Disconnect() end
        holdConn = task.delay(1, function()
            if dragging and not moved then destroyAll() end
        end)
    end
end)
UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        if holdConn then pcall(function() task.cancel(holdConn) end) holdConn = nil end
    end
end)
