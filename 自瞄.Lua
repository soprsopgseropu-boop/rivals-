-- ============================================================
-- RIVALS 自瞄腳本（完整重寫版）
-- 功能：牆壁檢測、隊伍檢測、頭部優先、子彈體積補償、
--        雙預瞄線、防爆盾、防武士刀
-- ============================================================

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local lp = Players.LocalPlayer
local PlayerGui = lp:WaitForChild("PlayerGui")

-- 清理舊 GUI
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

-- 模組加載
local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

-- ============ 可調參數 ============
local S = {
    range = 1000,
    fireCooldown = 0.03,
    ignoreTeam = true,

    -- 牆壁 / 子彈體積
    bulletRadius = 0.25,          -- 子彈有效半徑（studs），擦邊不算被擋
    wallClearance = 0.3,          -- 舊的牆壁餘裕，保留給二次檢查
    closeRangeSkipWall = 2.0,     -- 近距離跳過牆壁檢查

    -- 頭部優先
    headEdgeWeight = {1, 2, 3, 4, 5}, -- 頭部 5 點權重（越小越優先）
    bodyEdgeWeight = {10, 11, 12, 13, 14}, -- 身體 5 點權重
    bodyToHeadOffset = 0.6,       -- 身體命中後往頭偏移的比例（不超過頭頂）

    -- 實時沾黏 / 分幀
    pickInterval = 0.03,
    headRescanInterval = 0.03,
    headKindsPerFrame = 4,        -- 每幀掃幾個頭部採樣點（分幀）
    cacheTTL = 0.1,               -- 武士刀/盾牌緩存秒數

    -- 防爆盾
    shieldEnableSpray = true,     -- 有噴霧就切噴霧
    shieldEnableMelee = true,     -- 沒有噴霧就切近戰
    shieldSwitchCooldown = 0.25,

    -- 防武士刀
    katanaEnterDist = 55,
    katanaExitDist = 85,
    katanaSwitchCooldown = 0.2,
    nearKatanaBlock = 50,

    -- 其他
    enemySpeedSkip = 300,
    leadTime = 0.06,
    leadMinSpeed = 8,
    edgeExtend = 0.35,
    dropCompensation = 0,         -- 下墜補償（0 = 關閉）
    cameraSmooth = 9000,
    rootSmooth = 9000,
}

-- ============ 連接管理 ============
local conns = {}
local function addConn(c) table.insert(conns, c); return c end
local function disconnectAll()
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    table.clear(conns)
end

-- ============ Raycast 過濾器 ============
local rq = RaycastParams.new()
rq.FilterType = Enum.RaycastFilterType.Exclude
rq.RespectCanCollide = false

local _filterTarget = nil
local _filterList = {}
local function prepareFilter(targetChar)
    if _filterTarget == targetChar then return end
    _filterTarget = targetChar
    table.clear(_filterList)
    if lp.Character then _filterList[#_filterList + 1] = lp.Character end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character and p.Character ~= targetChar then
            _filterList[#_filterList + 1] = p.Character
        end
    end
    rq.FilterDescendantsInstances = _filterList
end

-- 牆壁檢查用（排除所有玩家角色，只留地圖）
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
        if p.Character then _wallFilterList[#_wallFilterList + 1] = p.Character end
    end
    wallParams.FilterDescendantsInstances = _wallFilterList
end
rebuildWallFilter(true)

addConn(Players.PlayerAdded:Connect(function()
    if AIM_DEAD then return end
    _wallLastT = 0; _filterTarget = nil
end))
addConn(Players.PlayerRemoving:Connect(function()
    _wallLastT = 0; _filterTarget = nil
end))

-- ============ 基礎工具 ============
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
    if root then multiOrigins[1] = root.Position + Vector3.new(0, 1.0, 0) end
    return multiOrigins
end

-- ============ 1. 牆壁檢測（帶子彈體積補償） ============
local function bulletPathClear(origin, pos, targetChar)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < 0.5 then return true end
    prepareFilter(targetChar)
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then return true end
    if res.Instance == targetChar or res.Instance:IsDescendantOf(targetChar) then
        return true
    end
    -- 【核心】子彈有體積：命中點在目標半徑內 → 視為擦邊可命中
    if res.Distance > dist - S.bulletRadius then
        return true
    end
    return false
end

local function hasWallClearance(origin, pos, targetChar)
    local dv = pos - origin
    local dist = dv.Magnitude
    if dist < S.closeRangeSkipWall then return true end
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
        if bulletPathClear(o, pos, targetChar) and hasWallClearance(o, pos, targetChar) then
            local d = (o - pos).Magnitude
            if d < bestDist then best, bestDist = o, d end
        end
    end
    return best, bestDist
end

-- ============ 2. 隊伍檢測 ============
local X = {
    TK = {"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    tc = setmetatable({}, {__mode="k"}),
    co = false, ct = nil,
    lk = false, sa = true,
    target = nil, aimPos = nil,
    lastPick = 0, lastHeadScan = 0,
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

-- ============ 3 & 4. 頭部優先 + 兩條預瞄線 ============
-- 頭部 5 邊緣點（中心 + 上/下/左/右，用頭部局部座標）
local HEAD_EDGE_KINDS = {"center","top","bottom","left","right"}

local function getHeadEdgePos(head, kind)
    local sz = head.Size
    local off
    if kind == "center" then off = Vector3.zero
    elseif kind == "top" then off = Vector3.new(0, sz.Y * 0.45, 0)
    elseif kind == "bottom" then off = Vector3.new(0, -sz.Y * 0.42, 0)
    elseif kind == "left" then off = Vector3.new(-sz.X * 0.42, 0, 0)
    elseif kind == "right" then off = Vector3.new(sz.X * 0.42, 0, 0)
    else off = Vector3.zero end
    return head.CFrame:VectorToWorldSpace(off)
end

local function evaluateHeadLine(char, head, origins)
    for i, kind in ipairs(HEAD_EDGE_KINDS) do
        local raw = head.Position + getHeadEdgePos(head, kind)
        local pos = clampToHeadBounds(raw, head)
        local origin = isVisibleAnyOrigin(pos, char, origins)
        if origin then return pos, head, true, kind, origin end
    end
    return nil
end

-- 身體 5 邊緣點（軀幹中心 + 上/下/左/右）
local BODY_EDGE_KINDS = {"center","top","bottom","left","right"}

local function getBodyEdgePos(torso, kind)
    local sz = torso.Size
    local off
    if kind == "center" then off = Vector3.zero
    elseif kind == "top" then off = Vector3.new(0, sz.Y * 0.4, 0)
    elseif kind == "bottom" then off = Vector3.new(0, -sz.Y * 0.4, 0)
    elseif kind == "left" then off = Vector3.new(-sz.X * 0.4, 0, 0)
    elseif kind == "right" then off = Vector3.new(sz.X * 0.4, 0, 0)
    else off = Vector3.zero end
    return torso.CFrame:VectorToWorldSpace(off)
end

local function evaluateBodyLine(char, origins)
    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
    if not torso or not torso:IsA("BasePart") then return nil end
    for _, kind in ipairs(BODY_EDGE_KINDS) do
        local raw = torso.Position + getBodyEdgePos(torso, kind)
        local origin = isVisibleAnyOrigin(raw, char, origins)
        if origin then return raw, torso, false, kind, origin end
    end
    return nil
end

-- 身體命中後往頭偏移（不超過頭頂）
local function offsetBodyTowardHead(bodyPos, char, origin)
    local head = char:FindFirstChild("Head")
    if not head or not head:IsA("BasePart") then return bodyPos end
    local headTopY = head.Position.Y + head.Size.Y * 0.5
    local toHead = head.Position - bodyPos
    if toHead.Magnitude < 0.5 then return bodyPos end
    local offset = toHead.Unit * (toHead.Magnitude * S.bodyToHeadOffset)
    local newPos = bodyPos + offset
    if newPos.Y > headTopY then
        newPos = Vector3.new(newPos.X, headTopY, newPos.Z)
    end
    if bulletPathClear(origin, newPos, char) then
        return newPos
    end
    return bodyPos
end

-- 統一的「兩條預瞄線」入口
local function getAimPoint(char, origins)
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if head and head:IsA("BasePart") then
        local pos, part, isHead, kind, origin = evaluateHeadLine(char, head, origins)
        if pos then return pos, part, true, kind, origin end
    end
    local bpos, bpart, bisHead, bkind, borigin = evaluateBodyLine(char, origins)
    if bpos then
        local adjusted = offsetBodyTowardHead(bpos, char, borigin)
        return adjusted, bpart, false, bkind, borigin
    end
    return nil
end

-- 頭部邊緣 clamp（局部座標）
local function clampToHeadBounds(pos, head)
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

-- ============ 防爆盾 / 防武士刀（緩存） ============
local katanaCache = setmetatable({}, {__mode="k"})
local shieldCache = setmetatable({}, {__mode="k"})
local katanaUntil = setmetatable({}, {__mode="k"})
local shieldUntil = setmetatable({}, {__mode="k"})

local function markKatana(plr, dur)
    if not plr then return end
    local untilT = tick() + (dur or 1.5)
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
    local untilT = tick() + (dur or 1.5)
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

-- 武器分類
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

-- 最近武士刀距離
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

-- ============ 武士刀事件 hook（動畫/裝備/狀態） ============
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

-- ============ 敵人狀態追蹤 ============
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

-- ============ 目標選擇（遍歷所有候選） ============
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

    for i = 1, #cands do
        local c = cands[i]
        if alv(c.p.Character) then
            local pos, part, isHead, kind, origin = getAimPoint(c.p.Character, origins)
            if pos then return c.p, pos, part, isHead, kind, origin end
        end
    end
    return nil
end

-- ============ 相機 / 角色控制 ============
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
end

-- ============ 武器切換（含防爆盾 / 防武士刀狀態） ============
local weaponTrack = { lastClass = nil, meleeStartTime = 0 }
local switchTracker = {
    scriptSwitched = false,
    originalSlot = nil,
    switchedSlot = nil,
    switchCooldown = 0,
    katanaActive = false,
    shieldTarget = nil,
    shieldHandled = false,
    lastTarget = nil,
}

local function clearSwitchState()
    switchTracker.shieldTarget = nil
    switchTracker.shieldHandled = false
    switchTracker.katanaActive = false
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
        switchTracker.switchCooldown = tick() + S.katanaSwitchCooldown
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
            switchTracker.switchCooldown = tick() + S.katanaSwitchCooldown
        end
    end
end

-- ============ 更新跟瞄 ============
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
            local shielded = enemyHasShield(t)
            if shielded then
                local hp, hpart, hkind = evaluateHeadLine(t.Character, t.Character:FindFirstChild("Head"), origins)
                if hp then pos, part, isHead, kind = hp, hpart, true, hkind
                else
                    local bp, bpart, bkind = evaluateBodyLine(t.Character, origins)
                    if bp then pos, part, isHead, kind = bp, bpart, false, bkind end
                end
            else
                pos, part, isHead, kind = getAimPoint(t.Character, origins)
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
        local hp, hpart, hkind = evaluateHeadLine(t.Character, t.Character:FindFirstChild("Head"), origins)
        if hp then pos, part, isHead, kind = hp, hpart, true, hkind end
    end

    if t and pos then
        -- 預瞄線：用 pos（頭或身體邊緣）做沾黏
        local lead = getLeadPosition(t, pos)
        X.target = t
        X.aimPos = lead
        cown(true)
        lookSmooth(cam, lead, dt)
        fcSmooth(lead, dt)
        return
    end

    clearAim()
    rel() cown(false)
end

local function getLeadPosition(t, basePos)
    if not t then return basePos end
    local st = enemyState[t]
    if not st or not st.vel then return basePos end
    if st.vel.Magnitude < S.leadMinSpeed then return basePos end
    return basePos + st.vel * S.leadTime
end

-- ============ ACTIVE 狀態（武器類型） ============
local function updateActiveState()
    if not ENABLED then ACTIVE = false; return end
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
        ACTIVE = (now - weaponTrack.meleeStartTime >= S.meleeAimDelay)
    else
        ACTIVE = true
    end
end

-- ============ Heartbeat 主循環（防爆盾 / 防武士刀狀態機） ============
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
        -- 沒有目標：還原武器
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

    -- ============ 6. 防武士刀：先停火，再切近戰 ============
    if hasKatana then
        switchTracker.katanaActive = true   -- tryFire 會檢查這個
        if not isMeleeWeapon(cur) then
            local melee = findMeleeItem()
            if melee then switchToItem(melee) end
        end
        switchTracker.shieldTarget = nil
        switchTracker.shieldHandled = false
        updateActiveState()
        return
    else
        -- 敵人放下刀了 → 還原
        if switchTracker.katanaActive then
            switchTracker.katanaActive = false
            restoreOriginalWeapon()
        end
    end

    -- ============ 6. 防爆盾：只切一次（噴霧優先，否則近戰） ============
    if hasShield and not switchTracker.shieldHandled then
        local spray = S.shieldEnableSpray and findSprayItem() or nil
        if spray then
            if not isSprayWeapon(cur) then switchToItem(spray) end
        else
            local melee = S.shieldEnableMelee and findMeleeItem() or nil
            if melee and not isMeleeWeapon(cur) then switchToItem(melee) end
        end
        switchTracker.shieldHandled = true
        switchTracker.shieldTarget = t
    elseif not hasShield and switchTracker.shieldHandled then
        -- 敵人放下盾牌 → 重置（但不強制還原，讓玩家自己決定）
        switchTracker.shieldHandled = false
        switchTracker.shieldTarget = nil
    end

    updateActiveState()
end))

-- ============ 射擊 ============
local rageLastFire = 0
local reloadPauseUntil = 0

addConn(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if AIM_DEAD or gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.R then reloadPauseUntil = tick() + 1.8 end
end))

local function tryFire()
    if AIM_DEAD or not ENABLED then return end
    if not ACTIVE then return end
    -- 防武士刀：已標記停火 → 完全不射
    if switchTracker.katanaActive then return end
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
    local origins = getMultiOrigins()
    if #origins == 0 then return end
    local fireOrigin = myRoot.Position + Vector3.new(0, 1.0, 0)

    local t = X.target
    local curPos, curPart, isHead = nil, nil, nil

    if t and t.Character and alv(t.Character) then
        local est = enemyState[t]
        if est and est.speed and est.speed > S.enemySpeedSkip then
            rageLastFire = tick() + 0.05
            return
        end
        if enemyHasKatana(t) then
            t = nil
        else
            curPos, curPart, isHead = getAimPoint(t.Character, origins)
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

    -- 最終驗證（子彈體積補償）
    if not bulletPathClear(fireOrigin, curPos, t.Character) then
        rageLastFire = tick() + 0.02
        return
    end

    local enemyRoot = t.Character:FindFirstChild("HumanoidRootPart")
    local distToEnemy = enemyRoot and (enemyRoot.Position - myRoot.Position).Magnitude or 9999
    if distToEnemy < 2.5 then return end

    -- 防武士刀二次確認
    if myClass == "Gun" and nearestKatanaDistance(t) < S.nearKatanaBlock then
        rageLastFire = tick() + 0.12
        return
    end

    X.target = t
    X.aimPos = curPos
    rageLastFire = tick()

    -- 無擴散：直接對準 curPos
    local aimedPos = curPos
    -- 下墜補償（可選）
    local aimTarget = aimedPos
    if S.dropCompensation and S.dropCompensation > 0 then
        local dist = (aimedPos - fireOrigin).Magnitude
        if dist > 20 then
            aimTarget = aimedPos + Vector3.new(0, dist * dist * S.dropCompensation, 0)
        end
    end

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

-- ============ GUI 開關 ============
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
    switchTracker.katanaActive = false
    switchTracker.shieldTarget = nil
    switchTracker.shieldHandled = false
    switchTracker.lastTarget = nil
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

-- 拖曳
local dragging, moved = false, false
local dragStart, startPos
holder.InputBegan:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
        dragging = true; moved = false; dragStart = i.Position; startPos = holder.Position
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
