local Players=game:GetService("Players")
local U=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local CoreGui=game:GetService("CoreGui")
local Workspace=game:GetService("Workspace")
local lp=Players.LocalPlayer
local PlayerGui=lp:WaitForChild("PlayerGui")

pcall(function() local o=CoreGui:FindFirstChild("AimCheck") if o then o:Destroy() end end)
pcall(function() local o=PlayerGui:FindFirstChild("AimCheck") if o then o:Destroy() end end)

local gui=Instance.new("ScreenGui")
gui.Name="AimCheck"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=2147483647
if not pcall(function() gui.Parent=CoreGui end) then gui.Parent=PlayerGui end

local W=Color3.new(1,1,1)
local BK=Color3.new(0,0,0)
local ELc=Color3.fromRGB(34,34,34)

local holder=Instance.new("Frame")
holder.Size=UDim2.fromOffset(70,20)
holder.Position=UDim2.new(1,-80,0,10)
holder.BackgroundTransparency=1
holder.Active=true
holder.Parent=gui

local box=Instance.new("TextButton")
box.Size=UDim2.fromOffset(14,14)
box.Position=UDim2.new(0,2,0.5,-7)
box.BackgroundColor3=ELc
box.Text=""
box.TextColor3=BK
box.TextSize=10
box.Font=Enum.Font.GothamBold
box.AutoButtonColor=false
box.BorderSizePixel=0
box.Parent=holder
Instance.new("UICorner",box).CornerRadius=UDim.new(0,3)

local boxStroke=Instance.new("UIStroke")
boxStroke.Color=Color3.fromRGB(150,150,150)
boxStroke.Thickness=1
boxStroke.Transparency=0.5
boxStroke.Parent=box

local label=Instance.new("TextLabel")
label.Size=UDim2.new(1,-20,1,0)
label.Position=UDim2.new(0,18,0,0)
label.BackgroundTransparency=1
label.Text="自瞄"
label.TextColor3=W
label.TextSize=11
label.Font=Enum.Font.GothamBold
label.TextXAlignment=Enum.TextXAlignment.Left
label.Parent=holder

local Util,EL,FighterController
pcall(function() Util=require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL=require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController=require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum=EL:ToEnum("StartShooting") end) end

local Settings={
    Aim=false,
    AimIgnoreTeam=true,
    AimRange=1500,
    RagebotEnabled=true,
    RagebotCooldown=0,
    FireCallsPerFrame=3,
    HeightComp=0.35,
    HeightCompMax=0.42,
    FallbackBody=0.5,
    HeadCacheTTL=0.04,
}

local X={
    TK={"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    dead=setmetatable({},{__mode="k"}),
    tc=setmetatable({},{__mode="k"}),
    rq=RaycastParams.new(),
    co=false,ct=nil,
    lk=false,sa=true,
    Lock={player=nil,pos=nil,lastSeen=0,isBody=false,lastBodyTime=0},
    specialCache=setmetatable({},{__mode="k"}),
    headCache=setmetatable({},{__mode="k"}),
    bodyCache=setmetatable({},{__mode="k"}),
}

X.rq.FilterType=Enum.RaycastFilterType.Exclude
X.rq.RespectCanCollide=false

local function hm() local c=lp.Character return c and c:FindFirstChildOfClass("Humanoid") end
local function rt() local c=lp.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function alv(c)
    local h=c and c:FindFirstChildOfClass("Humanoid")
    if not h then return false end
    if X.dead[c]==nil then
        X.dead[c]=false
        h.Died:Connect(function() X.dead[c]=true end)
    end
    return not X.dead[c] and h.Health>.001 and h:GetState()~=Enum.HumanoidStateType.Dead and c:IsDescendantOf(Workspace)
end

local function looksSpecialName(n)
    if not n then return false end
    local s=n:lower()
    if s:find("katana",1,true) then return true end
    if s:find("riot",1,true) then return true end
    if s:find("shield",1,true) then return true end
    return false
end

local function enemyHasSpecial(p)
    if not p then return false end
    local cached=X.specialCache[p]
    if cached and tick()-cached[2]<0.2 then return cached[1] end
    local result=false
    if FighterController then
        local objs=FighterController.Objects
        if type(objs)=="table" then
            for _,fighter in pairs(objs) do
                if fighter and fighter.Player==p then
                    local eq=fighter.EquippedItem
                    if eq then
                        local cls=(eq.Info and eq.Info.Class) or eq.Class or ""
                        local name=((eq.Info and eq.Info.Name) or eq.Name or ""):lower()
                        if cls=="Melee" and (name:find("katana",1,true) or name:find("riot",1,true) or name:find("shield",1,true)) then
                            result=true
                        end
                    end
                    break
                end
            end
        end
    end
    X.specialCache[p]={result,tick()}
    return result
end

local function tid(p)
    local c=X.tc[p]
    local n=os.clock()
    if c and n-c[2]<.5 then return c[1] end
    local r
    if p.Team then
        r="T:"..p.Team.Name
    else
        local hs={p,p.Character,p:FindFirstChild("leaderstats")}
        for _,k in ipairs(X.TK) do
            for i=1,3 do
                local h=hs[i]
                if h then
                    local a=h:GetAttribute(k)
                    if a~=nil then r=k..":"..tostring(a) break end
                    local o=h:FindFirstChild(k)
                    if o and o:IsA("ValueBase") then r=k..":"..tostring(o.Value) break end
                end
            end
            if r then break end
        end
    end
    X.tc[p]={r,n}
    return r
end

local function mate(m,o) return m~=nil and tid(o)==m end

local function ok(p,m)
    if not p or p.Parent~=Players then return false end
    if Settings.AimIgnoreTeam and mate(m,p) then return false end
    local c=p.Character
    if not c then return false end
    local root=c:FindFirstChild("HumanoidRootPart")
    if not root then return false end
    if not alv(c) then return false end
    if c:FindFirstChildOfClass("ForceField") then return false end
    local myRoot=rt()
    if not myRoot then return false end
    if (root.Position-myRoot.Position).Magnitude>Settings.AimRange then return false end
    return true
end

local function getOrigins()
    local char=lp.Character
    local o={}
    if not char then return o end
    local head=char:FindFirstChild("Head")
    local root=char:FindFirstChild("HumanoidRootPart")
    if head then table.insert(o,head.Position) end
    if root then
        table.insert(o,root.Position+Vector3.new(0,1.5,0))
    end
    return o
end

local function hitsTargetStrict(origin,pos,targetChar)
    local dv=pos-origin
    if dv.Magnitude<0.5 then return true end
    X.rq.FilterDescendantsInstances=lp.Character and {lp.Character} or {}
    local res=Workspace:Raycast(origin,dv,X.rq)
    if not res then return false end
    local inst=res.Instance
    if not inst then return false end
    return inst==targetChar or inst:IsDescendantOf(targetChar)
end

local function getHeightOffset(head)
    local yOff=0
    local myHead=lp.Character and lp.Character:FindFirstChild("Head")
    if myHead then
        local dy=head.Position.Y-myHead.Position.Y
        if dy>0.15 then
            yOff=math.min(head.Size.Y*Settings.HeightCompMax, dy*Settings.HeightComp)
        end
    end
    return yOff
end

-- 少量關鍵頭點：中心、補償、上、下、左右前後、四斜角
local function headPoint(char,head,origins)
    if not head or not head:IsA("BasePart") then return nil end
    local hp=head.Position
    local sz=head.Size
    local yOff=getHeightOffset(head)
    local hx=sz.X*0.42
    local hy=sz.Y*0.35
    local hz=sz.Z*0.42

    -- 依序：補償中心 → 中心 → 上 → 下 → 左右 → 前後 → 斜角
    local cands={
        hp+Vector3.new(0,yOff,0),
        hp,
        hp+Vector3.new(0,hy,0),
        hp+Vector3.new(0,-hy,0),
        hp+Vector3.new(hx,0,0),
        hp+Vector3.new(-hx,0,0),
        hp+Vector3.new(0,0,hz),
        hp+Vector3.new(0,0,-hz),
        hp+Vector3.new(hx,hy,0),
        hp+Vector3.new(-hx,hy,0),
        hp+Vector3.new(hx,-hy,0),
        hp+Vector3.new(-hx,-hy,0),
        hp+Vector3.new(0,hy,hz),
        hp+Vector3.new(0,hy,-hz),
    }
    for _,p in ipairs(cands) do
        for _,o in ipairs(origins) do
            if hitsTargetStrict(o,p,char) then return p,head end
        end
    end
    return nil
end

local function bodyPoint(char,origins)
    local order={"UpperTorso","LowerTorso","Torso","LeftUpperArm","RightUpperArm","Left Arm","Right Arm","LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg","HumanoidRootPart"}
    for _,name in ipairs(order) do
        local part=char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            for _,o in ipairs(origins) do
                if hitsTargetStrict(o,part.Position,char) then return part.Position,part end
            end
        end
    end
    return nil
end

-- 快取頭/身點，TTL 內重複使用
local function cachedHeadPoint(char,origins)
    local c=X.headCache[char]
    local now=tick()
    if c and now-c[2]<Settings.HeadCacheTTL then return c[1],c[3] end
    local head=char:FindFirstChild("Head")
    local p,part=headPoint(char,head,origins)
    X.headCache[char]={p,now,part}
    return p,part
end

local function cachedBodyPoint(char,origins)
    local c=X.bodyCache[char]
    local now=tick()
    if c and now-c[2]<Settings.HeadCacheTTL then return c[1],c[3] end
    local p,part=bodyPoint(char,origins)
    X.bodyCache[char]={p,now,part}
    return p,part
end

local function bestPointForChar(char,origins,allowBody)
    local p,part=cachedHeadPoint(char,origins)
    if p then return p,true end
    if allowBody then
        local bp,bpart=cachedBodyPoint(char,origins)
        if bp then return bp,false end
    end
    return nil,false
end

local function pickTarget(origins)
    local m=tid(lp)
    local myRoot=rt()
    if not myRoot then return nil end
    local best,bd=nil,math.huge
    local bestHeadOnly,bhd=nil,math.huge
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and ok(p,m) then
            local char=p.Character
            local root=char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local hp,isHead=bestPointForChar(char,origins,true)
                if hp then
                    local d=(root.Position-myRoot.Position).Magnitude
                    local score=d
                    if enemyHasSpecial(p) then score=score+10000 end
                    if not isHead then score=score+5000 end
                    if score<bd then best,bd=p,score end
                    if isHead and d<bhd then bestHeadOnly,bhd=p,d end
                end
            end
        end
    end
    if bestHeadOnly then return bestHeadOnly end
    return best
end

local function cown(on)
    local cam=Workspace.CurrentCamera
    if on then
        if not X.co then X.co=true X.ct=cam.CameraType end
        if cam.CameraType~=Enum.CameraType.Scriptable then cam.CameraType=Enum.CameraType.Scriptable end
    elseif X.co then
        X.co=false
        cam.CameraType=X.ct or Enum.CameraType.Custom
    end
end

local function lookLock(cam,tp)
    if not cam or not tp then return end
    local cpos=cam.CFrame.Position
    if (tp-cpos).Magnitude<0.1 then return end
    cam.CFrame=CFrame.lookAt(cpos,tp)
end

local function fcLock(tp)
    local r,h=rt(),hm()
    if not(r and h)then return end
    if not X.lk then X.lk=true X.sa=h.AutoRotate end
    if h.AutoRotate then h.AutoRotate=false end
    local p=r.Position
    local f=Vector3.new(tp.X,p.Y,tp.Z)
    if(f-p).Magnitude<0.1 then return end
    r.CFrame=CFrame.lookAt(p,f)
end

local function rel()
    if not X.lk then return end
    X.lk=false
    local h=hm()
    if h then h.AutoRotate=X.sa end
end

local function updateAim(dt)
    local cam=Workspace.CurrentCamera
    local origins=getOrigins()
    if #origins==0 then
        X.Lock.player=nil X.Lock.pos=nil X.Lock.lastSeen=0 X.Lock.isBody=false
        rel() cown(false)
        return
    end
    local myChar=lp.Character
    if not myChar or not alv(myChar) then
        X.Lock.player=nil X.Lock.pos=nil X.Lock.lastSeen=0 X.Lock.isBody=false
        rel() cown(false)
        return
    end
    local L=X.Lock
    local now=tick()
    local t=L.player

    local allowBody=not L.isBody or (now-L.lastBodyTime)<Settings.FallbackBody

    local currentPoint=nil
    local isBody=false
    if t and t.Character and alv(t.Character) and ok(t,tid(lp)) then
        local hp,ih=bestPointForChar(t.Character,origins,allowBody)
        if hp then
            currentPoint=hp
            isBody=not ih
            L.lastSeen=now
        end
    else
        t=nil
    end

    if not currentPoint then
        local nt=pickTarget(origins)
        if not nt then
            L.player=nil L.pos=nil L.lastSeen=0 L.isBody=false
            rel() cown(false)
            return
        end
        t=nt
        L.player=t
        local hp,ih=bestPointForChar(t.Character,origins,true)
        if not hp then
            rel() cown(false)
            return
        end
        currentPoint=hp
        isBody=not ih
        L.lastSeen=now
    end

    if isBody then
        if not L.isBody then L.isBody=true L.lastBodyTime=now end
    else
        L.isBody=false
    end

    L.pos=currentPoint
    cown(true)
    lookLock(cam,currentPoint)
    fcLock(currentPoint)
end

local rageLastFire=0
local function RagebotFire()
    if not Settings.RagebotEnabled then return end
    if tick()-rageLastFire<Settings.RagebotCooldown then return end
    local p=X.Lock.player
    if not p or not p.Character then return end
    local char=p.Character
    if not alv(char) then return end
    if not FighterController or not FighterController.LocalFighter then return end
    local lf=FighterController.LocalFighter
    if not lf.EquippedItem then return end
    if not Util or not startEnum then return end
    local myRoot=rt()
    if not myRoot then return end
    local origins=getOrigins()
    if #origins==0 then return end
    local now=tick()
    local allowBody=not X.Lock.isBody or (now-X.Lock.lastBodyTime)<Settings.FallbackBody
    local hp,ih=bestPointForChar(char,origins,allowBody)
    if not hp then return end
    rageLastFire=tick()
    local originPos=myRoot.Position+Vector3.new(0,1,0)
    local aimCF=CFrame.lookAt(originPos,hp)
    local head=char:FindFirstChild("Head")
    local targetCF=head and head.CFrame or CFrame.new(hp)
    local objSpace=targetCF:ToObjectSpace(CFrame.new(hp))
    local camData={
        [utf8.char(1)]={
            [utf8.char(0)]=Util:EncodeCFrame(aimCF),
            [utf8.char(1)]=Util:EncodeCFrame(targetCF),
            [utf8.char(2)]=head or char:FindFirstChild("HumanoidRootPart") or char,
            [utf8.char(3)]=Util:EncodeCFrame(objSpace)
        }
    }
    pcall(function()
        ReplicatedStorage.Remotes.Replication.Fighter.UseItem:FireServer(
            lf.EquippedItem:Get("ObjectID"),startEnum,camData,nil)
    end)
end

RunService:BindToRenderStep("AimView",Enum.RenderPriority.Camera.Value-1,function(dt)
    if not Settings.Aim and not X.co and not X.lk then return end
    if Settings.Aim and alv(lp.Character) then
        updateAim(dt)
    else
        rel() cown(false)
    end
end)

RunService.Heartbeat:Connect(function()
    if Settings.Aim then
        for i=1,Settings.FireCallsPerFrame do
            RagebotFire()
        end
    end
end)

lp.CharacterAdded:Connect(function()
    X.Lock.player=nil
    X.Lock.pos=nil
    X.Lock.lastSeen=0
    X.Lock.isBody=false
    rel() cown(false)
end)

local function refreshBox()
    if Settings.Aim then
        box.BackgroundColor3=W
        box.Text="✓"
        box.TextColor3=BK
        boxStroke.Color=W
        boxStroke.Transparency=0
    else
        box.BackgroundColor3=ELc
        box.Text=""
        boxStroke.Color=Color3.fromRGB(150,150,150)
        boxStroke.Transparency=0.5
    end
end
refreshBox()

box.MouseButton1Click:Connect(function()
    Settings.Aim=not Settings.Aim
    if not Settings.Aim then
        rel() cown(false)
        X.Lock.player=nil
        X.Lock.pos=nil
        X.Lock.lastSeen=0
        X.Lock.isBody=false
    end
    refreshBox()
end)

local dragging,moved=false,false
local dragStart,startPos
holder.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        dragging=true
        moved=false
        dragStart=i.Position
        startPos=holder.Position
    end
end)
U.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType~=Enum.UserInputType.MouseMovement and i.UserInputType~=Enum.UserInputType.Touch then return end
    local d=i.Position-dragStart
    if d.Magnitude<6 then return end
    moved=true
    holder.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,startPos.Y.Scale,startPos.Y.Offset+d.Y)
end)
U.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        if moved then moved=false end
        dragging=false
    end
end)
