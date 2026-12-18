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
}

local conns = {}
local function addConn(c)
    table.insert(conns, c)
    return c
end
local function disconnectAll()
    for _, c in ipairs(conns) do
        pcall(function() c:Disconnect() end)
    end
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

local function hitsTarget(origin, pos, targetChar)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < 0.75 then return true end
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then
        local head = targetChar:FindFirstChild("Head")
        if head and (head.Position - pos).Magnitude < 4 then return true end
        local root = targetChar:FindFirstChild("HumanoidRootPart")
        if root and (root.Position - pos).Magnitude < 5 then return true end
        local torso = targetChar:FindFirstChild("Torso") or targetChar:FindFirstChild("UpperTorso")
        if torso and (torso.Position - pos).Magnitude < 5 then return true end
        return false
    end
    local inst = res.Instance
    if inst == targetChar or inst:IsDescendantOf(targetChar) then
        return true
    end
    return false
end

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

local multiOrigins = {}
local function getFireOrigins()
    table.clear(multiOrigins)
    local char = lp.Character
    if not char then return multiOrigins end
    local head = char:FindFirstChild("Head")
    local root = char:FindFirstChild("HumanoidRootPart")
    if head and head:IsA("BasePart") then
        multiOrigins[#multiOrigins + 1] = head.Position
    end
    if root and root:IsA("BasePart") then
        multiOrigins[#multiOrigins + 1] = root.Position + Vector3.new(0, 1.5, 0)
        multiOrigins[#multiOrigins + 1] = root.Position
    end
    return multiOrigins
end

local function isVisibleAnyOriginWithBest(pos, targetChar, origins)
    if not origins then return nil end
    for i = 1, #origins do
        if hitsTarget(origins[i], pos, targetChar) then
            return origins[i]
        end
    end
    return nil
end

local katanaUntil = setmetatable({}, {__mode="k"})
local function markKatana(plr, dur)
    if not plr then return end
    local untilT = tick() + (dur or 0.8)
    local cur = katanaUntil[plr]
    if not cur or cur < untilT then
        katanaUntil[plr] = untilT
    end
end
local function isKatanaActive(plr)
    local t = katanaUntil[plr]
    if not t then return false end
    if tick() > t then
        katanaUntil[plr] = nil
        return false
    end
    return true
end

local function looksLikeKatana(obj)
    if not obj then return false end
    return obj.Name:lower():find("katana", 1, true) ~= nil
end

local function enemyHasKatana(plr)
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
    if not char then return false end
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
    return false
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
    while task.wait(0.03) do
        if AIM_DEAD then return end
        if not RUNNING then continue end
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp and enemyHasKatana(p) then
                markKatana(p, 1.5)
            end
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
    if input.KeyCode == Enum.KeyCode.R then
        reloadPauseUntil = tick() + 1.8
    end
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
    lastSwitch = 0,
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
local function mate(m, o)
    return m ~= nil and tid(o) == m
end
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

local function getHeadPoints(head)
    if not head then return {} end
    local p = head.Position
    local s = head.Size
    local x, y, z = s.X, s.Y, s.Z
    return {
        p,
        p + Vector3.new(0, y * 0.45, 0),
        p - Vector3.new(0, y * 0.45, 0),
        p + Vector3.new(x * 0.35, 0, 0),
        p - Vector3.new(x * 0.35, 0, 0),
        p + Vector3.new(0, 0, z * 0.35),
        p - Vector3.new(0, 0, z * 0.35),
    }
end

local function getBodyParts(char)
    local list = {}
    local names = {
        "UpperTorso", "LowerTorso", "Torso",
        "LeftUpperArm", "RightUpperArm", "Left Arm", "Right Arm",
        "LeftUpperLeg", "RightUpperLeg", "Left Leg", "Right Leg",
    }
    local seen = {}
    for _, n in ipairs(names) do
        local p = char:FindFirstChild(n)
        if p and p:IsA("BasePart") and not seen[p] then
            seen[p] = true
            list[#list + 1] = p
        end
    end
    return list
end

local function checkBodyMulti(char, origins)
    if not origins or #origins == 0 then return nil, nil, nil end
    local parts = getBodyParts(char)
    for _, part in ipairs(parts) do
        local pos = part.Position
        local origin = isVisibleAnyOriginWithBest(pos, char, origins)
        if origin then return pos, part, origin end
        local offs = {Vector3.new(0, part.Size.Y * 0.3, 0), Vector3.new(0, -part.Size.Y * 0.3, 0)}
        for _, off in ipairs(offs) do
            local op = pos + off
            local o2 = isVisibleAnyOriginWithBest(op, char, origins)
            if o2 then return op, part, o2 end
        end
    end
    return nil, nil, nil
end

local function getBestAimPoint(char, origins)
    if not char or not origins or #origins == 0 then return nil end
    local head = char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        for _, hp in ipairs(getHeadPoints(head)) do
            local origin = isVisibleAnyOriginWithBest(hp, char, origins)
            if origin then
                return hp, head, true, origin
            end
        end
    end
    local bp, bpart, borigin = checkBodyMulti(char, origins)
    if bp then return bp, bpart, false, borigin end
    return nil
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
        st = {lastPos = root.Position, lastT = now, vel = Vector3.zero}
        enemyState[plr] = st
    end
    local dt = now - st.lastT
    if dt > 0.02 and dt < 0.5 then
        local dp = root.Position - st.lastPos
        st.vel = dp / dt
    end
    st.lastPos = root.Position
    st.lastT = now
    st.dist = (root.Position - myRoot.Position).Magnitude
    local toMe = myRoot.Position - root.Position
    st.approach = 0
    if toMe.Magnitude > 0.1 then
        st.approach = st.vel:Dot(toMe.Unit)
    end
    st.hasKatana = enemyHasKatana(plr)
    st.katanaActive = isKatanaActive(plr)
    local cam = Workspace.CurrentCamera
    st.inFront = false
    if cam then
        local toEnemy = root.Position - cam.CFrame.Position
        if toEnemy.Magnitude > 0.1 then
            st.inFront = cam.CFrame.LookVector:Dot(toEnemy.Unit) > 0.5
        end
    end
end

local function countKatanaNear(range)
    local count = 0
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local st = enemyState[p]
            if st and st.hasKatana and st.dist and st.dist < range then
                count += 1
            end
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
                            if perp < 5 then
                                return true
                            end
                        end
                    end
                end
            end
        end
    end
    return false
end

local function pickTarget(origins)
    local m = tid(lp)
    local myRoot = rt()
    if not myRoot then return nil end
    local cands = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and ok(p, m) then
            local char = p.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local st = enemyState[p] or {}
                cands[#cands + 1] = {
                    p = p,
                    d = st.dist or (root.Position - myRoot.Position).Magnitude,
                    katana = st.hasKatana or st.katanaActive or isKatanaActive(p),
                }
            end
        end
    end
    table.sort(cands, function(a, b) return a.d < b.d end)

    local best = nil
    for i = 1, #cands do
        local c = cands[i]
        local char = c.p.Character
        if char then
            local pos, part, isHead, origin = getBestAimPoint(char, origins)
            if pos then
                local score = c.d
                if c.katana and c.d < 60 then score = score * 0.5 end
                if isHead then score = score * 0.9 end
                if not best or score < best.score then
                    best = {
                        p = c.p, pos = pos, part = part,
                        isHead = isHead, origin = origin,
                        score = score, d = c.d, katana = c.katana,
                    }
                end
                if best and best.d < 30 and best.isHead then break end
            end
        end
    end
    if best then
        return best.p, best.pos, best.part, best.isHead, best.origin
    end
    return nil
end

local aimCache = { target = nil, pos = nil, part = nil, isHead = false, origin = nil }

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

local function look(cam, tp)
    local cpos = cam.CFrame.Position
    if (tp - cpos).Magnitude < .1 then return end
    cam.CFrame = CFrame.lookAt(cpos, tp)
end

local function fc(tp)
    local r, h = rt(), hm()
    if not (r and h) then return end
    if not X.lk then X.lk = true X.sa = h.AutoRotate end
    if h.AutoRotate then h.AutoRotate = false end
    local p = r.Position
    local f = Vector3.new(tp.X, p.Y, tp.Z)
    if (f - p).Magnitude < .1 then return end
    r.CFrame = CFrame.lookAt(p, f)
end

local function rel()
    if not X.lk then return end
    X.lk = false
    local h = hm()
    if h then h.AutoRotate = X.sa end
end

local function clearAim()
    X.target, X.aimPos, X.aimOrigin = nil, nil, nil
    aimCache.target = nil
    aimCache.pos = nil
    aimCache.part = nil
    aimCache.isHead = false
    aimCache.origin = nil
end

local function setAimTarget(t, pos, part, isHead, fireStopped, origin)
    X.target = t
    X.aimPos = pos
    X.aimOrigin = origin
    aimCache.target = t
    aimCache.pos = pos
    aimCache.part = part
    aimCache.isHead = isHead
    aimCache.origin = origin
    X.allKatana = fireStopped
end

local function updateAim(dt)
    if AIM_DEAD or not RUNNING or not S.on then
        if X.co or X.lk then rel() cown(false) end
        return
    end
    local cam = Workspace.CurrentCamera
    local origins = getFireOrigins()
    if #origins == 0 then
        clearAim()
        X.allKatana = false
        rel() cown(false)
        return
    end
    local myChar = lp.Character
    if not myChar or not alv(myChar) then
        clearAim()
        X.allKatana = false
        rel() cown(false)
        return
    end
    local myRoot = rt()
    if not myRoot then
        clearAim()
        rel() cown(false)
        return
    end

    X.allKatana = (countKatanaNear(150) >= 2)

    local now = tick()
    local t = X.target

    local shouldRepick = false
    if not t or not t.Character or not alv(t.Character) then
        shouldRepick = true
    elseif now - X.lastPick > 0.10 then
        shouldRepick = true
    end

    if shouldRepick and now - X.lastPick > 0.06 then
        X.lastPick = now
        local newT, newPos, newPart, newIsHead, newOrigin = pickTarget(origins)
        if newT and newPos then
            local switch = true
            if t and t.Character and alv(t.Character) and t ~= newT then
                local curBest = getBestAimPoint(t.Character, origins)
                if curBest then
                    local curRoot = t.Character:FindFirstChild("HumanoidRootPart")
                    local newRoot = newT.Character and newT.Character:FindFirstChild("HumanoidRootPart")
                    if curRoot and newRoot then
                        local dCur = (curRoot.Position - myRoot.Position).Magnitude
                        local dNew = (newRoot.Position - myRoot.Position).Magnitude
                        local newIsKatanaThreat = enemyState[newT] and enemyState[newT].hasKatana and dNew < 60
                        if dNew > dCur * 0.85 and not newIsKatanaThreat then
                            switch = false
                        end
                    end
                end
            end
            if switch then
                if newT ~= t then X.lastSwitch = now end
                setAimTarget(newT, newPos, newPart, newIsHead, X.allKatana, newOrigin)
                t = newT
            end
        elseif not t or not t.Character or not alv(t.Character) then
            clearAim()
            X.allKatana = X.allKatana or false
            rel() cown(false)
            return
        end
    end

    if not t or not t.Character or not alv(t.Character) then
        clearAim()
        rel() cown(false)
        return
    end

    local pos, part, isHead, origin = getBestAimPoint(t.Character, origins)
    if pos then
        setAimTarget(t, pos, part, isHead, X.allKatana, origin)
        cown(true)
        look(cam, pos)
        fc(pos)
        return
    end

    if now - X.lastPick > 0.05 then
        X.lastPick = now
        local newT, newPos, newPart, newIsHead, newOrigin = pickTarget(origins)
        if newT and newPos then
            setAimTarget(newT, newPos, newPart, newIsHead, X.allKatana, newOrigin)
            cown(true) look(cam, newPos) fc(newPos)
            return
        end
    end

    clearAim()
    X.allKatana = X.allKatana or false
    rel() cown(false)
end

local katanaWatch = {switched = false, originalSlot = nil}

local function ensureMeleeWeapon()
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    local items = lf.Items
    if type(items) ~= "table" then return end
    for _, item in ipairs(items) do
        local cls = (item.Info and item.Info.Class) or item.Class
        if cls == "Melee" then
            local slot = item.Data and item.Data.ItemIndex
            if slot and slot >= 1 then
                pcall(lf.EquipItem, lf, slot)
                return
            end
        end
    end
end

local function shouldSwitchToMelee()
    if countKatanaNear(150) >= 2 then return true end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp then
            local st = enemyState[p]
            if st and st.hasKatana and st.dist and st.dist < 40 then
                return true
            end
        end
    end
    return false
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
    local now = tick()
    if now - lastEnemyStateUpdate > 0.03 then
        lastEnemyStateUpdate = now
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= lp then updateEnemyState(p) end
        end
    end
    if not RUNNING or not S.on then
        restoreMeleeWeapon()
        return
    end
    local lf = FighterController and FighterController.LocalFighter
    if not lf then return end
    local cur = lf.EquippedItem
    local curClass = cur and ((cur.Info and cur.Info.Class) or cur.Class)
    local shouldSwitch = shouldSwitchToMelee()
    if shouldSwitch then
        if curClass ~= "Melee" and not katanaWatch.switched then
            katanaWatch.originalSlot = cur and cur.Data and cur.Data.ItemIndex
            ensureMeleeWeapon()
            katanaWatch.switched = true
        end
    else
        if katanaWatch.switched then
            restoreMeleeWeapon()
        end
    end
end))

local rageLastFire = 0
local function tryFire()
    if AIM_DEAD or not RUNNING or not S.on then return end
    if tick() - rageLastFire < S.fireCooldown then return end
    if tick() < reloadPauseUntil then return end

    local t = X.target
    if not t or not t.Character or not alv(t.Character) then return end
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

    local origins = getFireOrigins()
    if #origins == 0 then return end
    local myRoot = rt()
    if not myRoot then return end

    local curPos, curPart, isHead, bestOrigin = getBestAimPoint(t.Character, origins)
    if not curPos or not bestOrigin then return end
    if not hitsTarget(bestOrigin, curPos, t.Character) then return end

    if X.allKatana and myClass == "Gun" then return end

    if myClass == "Gun" and countKatanaNear(150) >= 2 then
        rageLastFire = tick() + 0.2
        return
    end

    if myClass == "Gun" then
        if isKatanaActive(t) then
            rageLastFire = tick() + 0.6
            return
        end
        local hasKnife = enemyHasKatana(t)
        if hasKnife then
            local char = t.Character
            local root = char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local dist = (root.Position - myRoot.Position).Magnitude
                if dist < 100 then
                    rageLastFire = tick() + 0.2
                    return
                end
            end
        end
    end

    setAimTarget(t, curPos, curPart, isHead, X.allKatana, bestOrigin)

    if myClass == "Gun" and isPathBlockedByKatana(bestOrigin, curPos, t.Character) then
        rageLastFire = tick() + 0.15
        return
    end

    rageLastFire = tick()
    local aimCF = CFrame.lookAt(bestOrigin, curPos)
    local head = t.Character:FindFirstChild("Head")
    local targetCF = head and head.CFrame or CFrame.new(curPos)
    local offset = Vector3.new(
        (math.random() - 0.5) * 0.01,
        (math.random() - 0.5) * 0.01,
        (math.random() - 0.5) * 0.01)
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
    X.allKatana = false
    rel() cown(false)
end))

-- ===================== GUI（小按鈕 + 修正點擊/拖曳分離） =====================
local gui = {
    screen = nil, btn = nil, label = nil,
    dragging = false, moved = false,
    pressStart = Vector2.zero, btnStart = UDim2.new(),
    dragOffset = Vector2.new(),
    conns = {},
}

local CLICK_THRESHOLD = 6  -- 位移小於此值視為點擊

local function updateButtonVisual()
    if not gui.btn or not gui.label then return end
    local on = S.on and RUNNING and not AIM_DEAD
    if on then
        gui.btn.BackgroundColor3 = Color3.fromRGB(40, 180, 90)
        gui.label.Text = "ON"
    else
        gui.btn.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
        gui.label.Text = "OFF"
    end
end

local function trySetParent(sg, p)
    if not p then return false end
    local ok = pcall(function() sg.Parent = p end)
    if ok and sg.Parent ~= nil then return true end
    return false
end

local function buildGui()
    if gui.screen then return end

    local sg = Instance.new("ScreenGui")
    sg.Name = "AimToggleGui_" .. tostring(math.random(100000, 999999))
    sg.ResetOnSpawn = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.IgnoreGuiInset = true
    sg.DisplayOrder = 2147483647

    local btn = Instance.new("TextButton")
    btn.Name = "ToggleBtn"
    btn.Size = UDim2.new(0, 68, 0, 28)   -- 小按鈕
    btn.Position = UDim2.new(0, 20, 0, 120)
    btn.BackgroundColor3 = Color3.fromRGB(180, 50, 50)
    btn.BorderSizePixel = 2
    btn.BorderColor3 = Color3.fromRGB(20, 20, 20)
    btn.AutoButtonColor = false
    btn.Text = ""
    btn.Active = true
    btn.ClipsDescendants = true
    btn.Parent = sg

    local lbl = Instance.new("TextLabel")
    lbl.Name = "Label"
    lbl.Size = UDim2.new(1, 0, 1, 0)
    lbl.BackgroundTransparency = 1
    lbl.Text = "OFF"
    lbl.TextColor3 = Color3.fromRGB(255, 255, 255)
    lbl.TextScaled = true
    lbl.Font = Enum.Font.GothamBold
    lbl.Parent = btn

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = btn

    local parents = {}
    if gethui then
        local ok, h = pcall(gethui)
        if ok and h then parents[#parents + 1] = h end
    end
    parents[#parents + 1] = CoreGui
    parents[#parents + 1] = PlayerGui

    local attached = false
    for _, p in ipairs(parents) do
        if trySetParent(sg, p) then
            attached = true
            break
        end
    end

    if not attached then
        warn("[Aim] 無法建立按鈕 GUI：所有 parent 皆失敗")
        pcall(function() sg:Destroy() end)
        return
    end

    gui.screen = sg
    gui.btn = btn
    gui.label = lbl

    -- 按下：記錄起點，不立刻進入拖曳
    table.insert(gui.conns, btn.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            gui.pressStart = Vector2.new(input.Position.X, input.Position.Y)
            gui.btnStart = btn.Position
            gui.dragOffset = Vector2.new(
                input.Position.X - btn.AbsolutePosition.X,
                input.Position.Y - btn.AbsolutePosition.Y)
            gui.moved = false
            gui.dragging = false
        end
    end))

    -- 移動：只有位移超過閾值才開始拖曳
    table.insert(gui.conns, UIS.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            local cur = Vector2.new(input.Position.X, input.Position.Y)
            local delta = (cur - gui.pressStart).Magnitude
            if delta >= CLICK_THRESHOLD then
                gui.moved = true
                gui.dragging = true
            end
            if gui.dragging then
                local abs = Vector2.new(
                    input.Position.X - gui.dragOffset.X,
                    input.Position.Y - gui.dragOffset.Y)
                btn.Position = UDim2.new(0, abs.X, 0, abs.Y)
            end
        end
    end))

    -- 放開：沒移動過 → 視為點擊 toggle
    table.insert(gui.conns, UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            local wasClick = not gui.moved
            gui.dragging = false
            if wasClick and not AIM_DEAD then
                if S.on and RUNNING then
                    pauseCleanup()
                else
                    startAim()
                end
                updateButtonVisual()
            end
            gui.moved = false
        end
    end))

    updateButtonVisual()
    print("[Aim] 按鈕已建立, parent = " .. tostring(sg.Parent and sg.Parent:GetFullName()))
end

local function destroyGui()
    for _, c in ipairs(gui.conns) do
        pcall(function() c:Disconnect() end)
    end
    table.clear(gui.conns)
    if gui.screen then
        pcall(function() gui.screen:Destroy() end)
    end
    gui.screen = nil
    gui.btn = nil
    gui.label = nil
end

-- ===================== 生命週期 =====================

local function pauseCleanup()
    S.on = false
    RUNNING = false
    clearAim()
    X.allKatana = false
    pcall(rel)
    pcall(cown, false)
    restoreMeleeWeapon()
    reloadPauseUntil = 0
    updateButtonVisual()
end

local function startAim()
    if AIM_DEAD then return false end
    RUNNING = true
    S.on = true
    updateButtonVisual()
    return true
end

local function destroyAll()
    if AIM_DEAD then return end
    AIM_DEAD = true
    RUNNING = false
    S.on = false

    pcall(function()
        RunService:UnbindFromRenderStep("PrecisionAimView")
    end)
    pcall(function()
        local cam = Workspace.CurrentCamera
        if cam and X.co then cam.CameraType = X.ct or Enum.CameraType.Custom end
    end)
    pcall(function()
        local h = hm()
        if h and X.lk then h.AutoRotate = X.sa end
    end)
    X.co = false
    X.lk = false
    X.target = nil
    X.aimPos = nil
    X.aimOrigin = nil
    X.allKatana = false
    restoreMeleeWeapon()
    disconnectAll()
    destroyGui()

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

local okBuild, errBuild = pcall(buildGui)
if not okBuild then
    warn("[Aim] buildGui 失敗：" .. tostring(errBuild))
end
