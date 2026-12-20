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

local Util, EL, FighterController
pcall(function() Util = require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL = require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController = require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum = EL:ToEnum("StartShooting") end) end

local S = {
    range = 2000,
    fireCooldown = 0.02,
    ignoreTeam = true,
    pickInterval = 0.03,
}

local conns = {}
local function addConn(c) table.insert(conns, c); return c end

local rq = RaycastParams.new()
rq.FilterType = Enum.RaycastFilterType.Exclude
rq.RespectCanCollide = false

local _filterTarget = nil
local _filterList = {}
local function prepareFilter(targetChar)
    if _filterTarget == targetChar then return end
    _filterTarget = targetChar
    table.clear(_filterList)
    if lp.Character then _filterList[1] = lp.Character end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and p.Character and p.Character ~= targetChar then
            table.insert(_filterList, p.Character)
        end
    end
    rq.FilterDescendantsInstances = _filterList
end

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
    local char = lp.Character
    if not char then return multiOrigins end
    local root = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    if root then
        multiOrigins[1] = root.Position + Vector3.new(0, 1, 0)
    end
    if head then
        multiOrigins[#multiOrigins + 1] = head.Position
    end
    if root then
        local right = root.CFrame.RightVector
        multiOrigins[#multiOrigins + 1] = root.Position + right * 1.5 + Vector3.new(0, 1, 0)
        multiOrigins[#multiOrigins + 1] = root.Position - right * 1.5 + Vector3.new(0, 1, 0)
    end
    return multiOrigins
end

local function strictRayVisible(origin, pos, targetChar)
    local dv = pos - origin
    if dv.Magnitude < 0.5 then return true end
    prepareFilter(targetChar)
    local res = Workspace:Raycast(origin, dv, rq)
    if not res then return true end
    local inst = res.Instance
    return inst == targetChar or inst:IsDescendantOf(targetChar)
end

local function isVisibleAnyOrigin(pos, targetChar, origins)
    if not origins or #origins == 0 then return false end
    for i = 1, #origins do
        if strictRayVisible(origins[i], pos, targetChar) then return true end
    end
    return false
end

local HEAD_KINDS = {
    "center", "upper", "top", "bottom",
    "left", "right", "topleft", "topright", "botleft", "botright",
    "front", "back",
}

local function computeHeadPoint(head, kind)
    local sz = head.Size
    local hp = head.Position
    local off
    if kind == "center" then off = Vector3.zero
    elseif kind == "upper" then off = Vector3.new(0, sz.Y * 0.3, 0)
    elseif kind == "top" then off = Vector3.new(0, sz.Y * 0.45, 0)
    elseif kind == "bottom" then off = Vector3.new(0, -sz.Y * 0.4, 0)
    elseif kind == "left" then off = Vector3.new(-sz.X * 0.4, 0, 0)
    elseif kind == "right" then off = Vector3.new(sz.X * 0.4, 0, 0)
    elseif kind == "topleft" then off = Vector3.new(-sz.X * 0.35, sz.Y * 0.3, 0)
    elseif kind == "topright" then off = Vector3.new(sz.X * 0.35, sz.Y * 0.3, 0)
    elseif kind == "botleft" then off = Vector3.new(-sz.X * 0.35, -sz.Y * 0.3, 0)
    elseif kind == "botright" then off = Vector3.new(sz.X * 0.35, -sz.Y * 0.3, 0)
    elseif kind == "front" then off = Vector3.new(0, 0, -sz.Z * 0.4)
    elseif kind == "back" then off = Vector3.new(0, 0, sz.Z * 0.4)
    else off = Vector3.zero end
    return hp + off
end

local function getBestHeadPoint(char, origins)
    local head = char:FindFirstChild("Head") or char:FindFirstChild("head")
    if not head or not head:IsA("BasePart") then return nil end
    for _, kind in ipairs(HEAD_KINDS) do
        local pos = computeHeadPoint(head, kind)
        if isVisibleAnyOrigin(pos, char, origins) then
            return pos, head, kind
        end
    end
    return nil
end

local X = {
    TK = {"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    tc = setmetatable({}, {__mode="k"}),
    co = false, ct = nil,
    lk = false, sa = true,
    target = nil, aimPos = nil,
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

local function isEnemyValid(p, myTeam)
    if not p or p.Parent ~= Players then return false end
    if S.ignoreTeam and mate(myTeam, p) then return false end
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
    local myTeam = tid(lp)
    local myRoot = rt()
    if not myRoot or #origins == 0 then return nil end
    local best, bestPos, bestHead, bestKind, bestDist = nil, nil, nil, nil, math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= lp and isEnemyValid(p, myTeam) then
            local char = p.Character
            local pos, head, kind = getBestHeadPoint(char, origins)
            if pos then
                local d = (head.Position - myRoot.Position).Magnitude
                if d < bestDist then
                    best = p
                    bestPos = pos
                    bestHead = head
                    bestKind = kind
                    bestDist = d
                end
            end
        end
    end
    if best then return best, bestPos, bestHead, bestKind end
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

    local origins = getMultiOrigins()
    if #origins == 0 then clearAim() rel() cown(false) return end

    local now = tick()
    local t = X.target
    if t and (not t.Character or not alv(t.Character)) then t = nil end
    if t and not isEnemyValid(t, tid(lp)) then t = nil end

    local pos, head, kind = nil, nil, nil
    if t then
        pos, head, kind = getBestHeadPoint(t.Character, origins)
    end

    if not pos then
        t = nil
        if now - X.lastPick >= S.pickInterval then
            X.lastPick = now
            local nt, npos, nhead, nkind = pickTarget(origins)
            if nt and npos then t, pos, head, kind = nt, npos, nhead, nkind end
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

local rageLastFire = 0
local function tryFire()
    if AIM_DEAD or not ENABLED then return end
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
    local curPos, curHead = nil, nil
    if t and t.Character and alv(t.Character) then
        curPos, curHead = getBestHeadPoint(t.Character, origins)
    end
    if not curPos then
        local nt, npos, nhead = pickTarget(origins)
        if nt and npos then
            t, curPos, curHead = nt, npos, nhead
        else
            return
        end
    end
    if not t or not curPos or not t.Character then return end

    X.target = t
    X.aimPos = curPos
    rageLastFire = tick()

    local aimCF = CFrame.lookAt(fireOrigin, curPos)
    local targetCF = curHead and curHead.CFrame or CFrame.new(curPos)
    local objSpace = targetCF:ToObjectSpace(CFrame.new(curPos))
    local camData = {[utf8.char(1)] = {
        [utf8.char(0)] = Util:EncodeCFrame(aimCF),
        [utf8.char(1)] = Util:EncodeCFrame(targetCF),
        [utf8.char(2)] = curHead or t.Character:FindFirstChild("HumanoidRootPart") or t.Character,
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
    X.target = nil
    X.aimPos = nil
    X.lastPick = 0
    rageLastFire = 0
    refreshBox()
    return true
end

local function stopAim()
    ENABLED = false
    clearAim()
    pcall(rel); pcall(cown, false)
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
