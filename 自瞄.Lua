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
    bulletRadius = 0.18,   -- 子彈半徑（studs），越大對牆越保守
    searchCooldown = 0.08, -- 重新掃描瞄準點的間隔（秒）
}

-- 開關按鈕放在腳本最前面建立，確保就算後面初始化出錯，按鈕也會先出現
local toggleGui, toggleBtn, refreshToggleButton
do
    toggleGui = Instance.new("ScreenGui")
    toggleGui.Name = "PrecisionAimToggle"
    toggleGui.ResetOnSpawn = false
    toggleGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local ok = pcall(function()
        toggleGui.Parent = (gethui and gethui()) or CoreGui
    end)
    if not ok then
        pcall(function() toggleGui.Parent = lp:WaitForChild("PlayerGui") end)
    end

    toggleBtn = Instance.new("TextButton")
    toggleBtn.Name = "AimToggle"
    toggleBtn.Size = UDim2.fromOffset(186, 48)
    toggleBtn.Position = UDim2.new(0.5, -93, 0, 72)
    toggleBtn.Text = "自瞄：關"
    toggleBtn.TextSize = 15
    toggleBtn.BackgroundColor3 = Color3.fromRGB(55, 55, 66)
    toggleBtn.TextColor3 = Color3.new(1, 1, 1)
    toggleBtn.BorderSizePixel = 0
    toggleBtn.AutoButtonColor = false
    toggleBtn.Parent = toggleGui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = toggleBtn

    refreshToggleButton = function()
        if not toggleBtn then return end
        local on = S.on and RUNNING and not AIM_DEAD
        toggleBtn.Text = on and "自瞄：開" or "自瞄：關"
        toggleBtn.BackgroundColor3 = on
            and Color3.fromRGB(0, 150, 80)
            or Color3.fromRGB(55, 55, 66)
    end
    refreshToggleButton()

    toggleBtn.MouseButton1Click:Connect(function()
        local startFn = getgenv and getgenv().AimScriptStart
        local stopFn = getgenv and getgenv().AimScriptStop
        if S.on and RUNNING then
            if stopFn then stopFn() end
        elseif startFn then
            startFn()
        end
        refreshToggleButton()
    end)
end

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

-- 射前模擬：用子彈半徑做球體掃掠，第一個命中的必須是目標角色本人
local function shotHitsTarget(origin, pos, targetChar)
    local dv = pos - origin
    if dv.Magnitude < 0.05 then return false end
    local res = Workspace:Spherecast(origin, S.bulletRadius, dv, rq)
    if not res then return false end
    local inst = res.Instance
    return inst == targetChar or inst:IsDescendantOf(targetChar)
end

-- 涵蓋角色實際可能發射子彈的位置；攝影機點位刻意不放進來，避免越牆看到卻由低處開火
local function shotOrigins()
    local list = {}
    local c = lp.Character
    if not c then return list end
    local head = c:FindFirstChild("Head")
    local root = c:FindFirstChild("HumanoidRootPart")
    if head and head:IsA("BasePart") then
        list[#list + 1] = head.Position
    end
    if root and root:IsA("BasePart") then
        list[#list + 1] = root.Position + Vector3.new(0, 1, 0)
        list[#list + 1] = root.Position
    end
    return list
end

local function clearFromAllOrigins(pos, targetChar, origins)
    if not origins then origins = shotOrigins() end
    if #origins == 0 then return false, nil end
    for i = 1, #origins do
        if not shotHitsTarget(origins[i], pos, targetChar) then
            return false, nil
        end
    end
    return true, origins[1]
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
    aimPart = nil,
    aimOffset = nil,
    allKatana = false,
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

local HITBOX_HEAD = {"HitboxHead", "HitboxHeadSmall", "PhysicalHitboxHead"}
local HITBOX_BODY = {"HitboxBody", "HitboxBodySmall"}
local FALLBACK_PARTS = {"Head", "UpperTorso", "LowerTorso", "Torso", "HumanoidRootPart"}

local function aimParts(char)
    local heads, bodies, fallback = {}, {}, {}
    local seen = {}
    local function add(list, name)
        local p = char:FindFirstChild(name)
        if p and p:IsA("BasePart") and p.CanQuery ~= false and not seen[p] then
            seen[p] = true
            list[#list + 1] = p
        end
    end
    for _, n in ipairs(HITBOX_HEAD) do add(heads, n) end
    for _, n in ipairs(HITBOX_BODY) do add(bodies, n) end
    for _, n in ipairs(FALLBACK_PARTS) do add(fallback, n) end
    return {heads, bodies, fallback}, {true, false, false}
end

-- 命中盒內的控制點：中心 + 6 個軸向 + 8 個角，全部依部件當前的 CFrame 即時換算
local AIM_OFFSETS = {}
do
    local tmp = {Vector3.new(0, 0, 0)}
    for _, sign in ipairs({0.38, -0.38}) do
        tmp[#tmp + 1] = Vector3.new(sign, 0, 0)
        tmp[#tmp + 1] = Vector3.new(0, sign, 0)
        tmp[#tmp + 1] = Vector3.new(0, 0, sign)
    end
    for _, x in ipairs({0.38, -0.38}) do
        for _, y in ipairs({0.38, -0.38}) do
            for _, z in ipairs({0.38, -0.38}) do
                tmp[#tmp + 1] = Vector3.new(x, y, z)
            end
        end
    end
    table.sort(tmp, function(a, b)
        local da = a.X * a.X + a.Y * a.Y + a.Z * a.Z
        local db = b.X * b.X + b.Y * b.Y + b.Z * b.Z
        if da == db then return a.Y > b.Y end
        return da < db
    end)
    AIM_OFFSETS = tmp
end

local function aimPointFromPart(part, f)
    local s = part.Size
    return part.CFrame:PointToWorldSpace(Vector3.new(s.X * f.X, s.Y * f.Y, s.Z * f.Z))
end

-- maxOffset=1 只測各命中盒中心；#AIM_OFFSETS 會測整個命中盒的邊角控制點
local function findAimPoint(char, origins, maxOffset)
    local groups, headFlags = aimParts(char)
    if not origins then origins = shotOrigins() end
    maxOffset = math.min(maxOffset or #AIM_OFFSETS, #AIM_OFFSETS)
    local seen = {}
    for gi = 1, #groups do
        local parts = groups[gi]
        for pi = 1, #parts do
            local part = parts[pi]
            if part.Parent and part.CanQuery ~= false then
                for oi = 1, maxOffset do
                    local f = AIM_OFFSETS[oi]
                    local pt = aimPointFromPart(part, f)
                    local key = string.format("%d:%d:%d",
                        math.floor(pt.X * 10 + 0.5),
                        math.floor(pt.Y * 10 + 0.5),
                        math.floor(pt.Z * 10 + 0.5))
                    if not seen[key] then
                        seen[key] = true
                        local clear, origin = clearFromAllOrigins(pt, char, origins)
                        if clear then
                            return pt, part, f, headFlags[gi], origin
                        end
                    end
                end
            end
        end
    end
    return nil, nil, nil, false, nil
end

local aimCache = { target = nil, pos = nil, part = nil, isHead = false, origin = nil, offset = nil }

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
    if not myRoot then return nil, nil, false, nil, false, nil, nil end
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

    local katanaCount = 0
    for _, c in ipairs(cands) do
        if c.katana then katanaCount += 1 end
    end

    local eligible = {}
    if katanaCount >= 2 then
        for _, c in ipairs(cands) do
            if c.katana then eligible[#eligible + 1] = { c = c, fireStopped = true } end
        end
    else
        for _, c in ipairs(cands) do
            if not c.katana then eligible[#eligible + 1] = { c = c, fireStopped = false } end
        end
        if katanaCount == 1 then
            for _, c in ipairs(cands) do
                if c.katana then eligible[#eligible + 1] = { c = c, fireStopped = true } end
            end
        end
    end

    -- 先試各命中盒中心；全部被擋時再逐個命中盒測內部邊角，避免只從單一點判定死角
    for pass = 1, 2 do
        local maxOffset = pass == 1 and 1 or #AIM_OFFSETS
        for _, e in ipairs(eligible) do
            local c = e.c
            local char = c.p.Character
            if char and c.p.Parent == Players then
                local pt, part, f, isHead, origin = findAimPoint(char, origins, maxOffset)
                if pt then
                    return c.p, pt, e.fireStopped, part, isHead, origin, f
                end
            end
        end
    end

    return nil, nil, false, nil, false, nil, nil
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
    X.aimPart, X.aimOffset = nil, nil
    aimCache.target = nil
    aimCache.pos = nil
    aimCache.part = nil
    aimCache.isHead = false
    aimCache.origin = nil
    aimCache.offset = nil
end

local function setAimTarget(t, pos, part, isHead, fireStopped, origin, offset)
    X.target = t
    X.aimPos = pos
    X.aimOrigin = origin
    X.aimPart = part
    X.aimOffset = offset
    aimCache.target = t
    aimCache.pos = pos
    aimCache.part = part
    aimCache.isHead = isHead
    aimCache.origin = origin
    aimCache.offset = offset
    X.allKatana = fireStopped
end

local nextAimSearch = 0

local function updateAim(dt)
    if AIM_DEAD or not RUNNING or not S.on then
        if X.co or X.lk then rel() cown(false) end
        return
    end
    local cam = Workspace.CurrentCamera
    local origins = shotOrigins()
    if #origins == 0 then
        clearAim()
        X.allKatana = false
        rel() cown(false) return
    end
    local myChar = lp.Character
    if not myChar or not alv(myChar) then
        clearAim()
        X.allKatana = false
        rel() cown(false) return
    end

    X.allKatana = (countKatanaNear(150) >= 2)

    local t = X.target

    -- 已鎖定的點每一幀都依命中盒的新位置重新計算，敵人移動或轉身時持續更新
    if t and t.Character and alv(t.Character) and aimCache.part and aimCache.offset then
        local part = aimCache.part
        if part.Parent and part:IsDescendantOf(t.Character) and part.CanQuery ~= false then
            local curPos = aimPointFromPart(part, aimCache.offset)
            local clear, origin = clearFromAllOrigins(curPos, t.Character, origins)
            if clear then
                X.aimPos = curPos
                X.aimOrigin = origin
                aimCache.pos = curPos
                aimCache.origin = origin
                cown(true); look(cam, curPos); fc(curPos)
                return
            end
        end
    end

    clearAim()

    -- 重新搜尋會做較多 Spherecast，限制頻率避免手機掉幀
    if tick() < nextAimSearch then
        rel() cown(false)
        return
    end
    nextAimSearch = tick() + (S.searchCooldown or 0.08)

    local newT, newPos, fireStopped, newPart, newHead, newOrigin, newOffset = pickTarget(origins)
    if newT and newPos then
        setAimTarget(newT, newPos, newPart, newHead, fireStopped, newOrigin, newOffset)
        cown(true); look(cam, newPos); fc(newPos)
        return
    end

    X.allKatana = X.allKatana or fireStopped or false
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

    local origins = shotOrigins()
    if #origins == 0 then return end
    local myRoot = rt()
    if not myRoot then return end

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

    local part = aimCache.part
    local offsetFactor = aimCache.offset
    if not part or not offsetFactor or not part.Parent or not t.Character
        or not part:IsDescendantOf(t.Character) or part.CanQuery == false then
        clearAim()
        return
    end

    -- 用命中盒目前的最新位置重新取點
    local curPos = aimPointFromPart(part, offsetFactor)
    X.aimPos = curPos

    -- 真正發射前再掃一次：子彈球體從所有可能發射原點出發，第一個命中的必須是目標角色
    local clear, bestOrigin = clearFromAllOrigins(curPos, t.Character, origins)
    if not clear then
        clearAim()
        return
    end
    X.aimOrigin = bestOrigin

    if myClass == "Gun" and isPathBlockedByKatana(bestOrigin, curPos, t.Character) then
        rageLastFire = tick() + 0.15
        return
    end

    rageLastFire = tick()
    local aimCF = CFrame.lookAt(bestOrigin, curPos)
    local targetCF = part.CFrame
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
            [utf8.char(2)] = part,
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

local function pauseCleanup()
    S.on = false
    RUNNING = false
    clearAim()
    X.allKatana = false
    pcall(rel)
    pcall(cown, false)
    restoreMeleeWeapon()
    reloadPauseUntil = 0
    if refreshToggleButton then refreshToggleButton() end
end

local function startAim()
    if AIM_DEAD then return false end
    RUNNING = true
    S.on = true
    if refreshToggleButton then refreshToggleButton() end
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
    X.aimPart = nil
    X.aimOffset = nil
    X.allKatana = false
    restoreMeleeWeapon()
    disconnectAll()
    if toggleGui then
        pcall(function() toggleGui:Destroy() end)
        toggleGui = nil
        toggleBtn = nil
    end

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
refreshToggleButton()
