local Players=game:GetService("Players")
local U=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local CoreGui=game:GetService("CoreGui")
local Workspace=game:GetService("Workspace")
local lp=Players.LocalPlayer
local PlayerGui=lp:WaitForChild("PlayerGui")

pcall(function() local o=CoreGui:FindFirstChild("AimBodyUI") if o then o:Destroy() end end)
pcall(function() local o=PlayerGui:FindFirstChild("AimBodyUI") if o then o:Destroy() end end)

local gui=Instance.new("ScreenGui")
gui.Name="AimBodyUI"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=2147483646
if not pcall(function() gui.Parent=CoreGui end) then gui.Parent=PlayerGui end

local W=Color3.new(1,1,1)
local BK=Color3.new(0,0,0)
local ELc=Color3.fromRGB(34,34,34)
local GR=Color3.fromRGB(150,150,150)

-- 頭/身切換按鈕
local bodyBtn=Instance.new("TextButton")
bodyBtn.Size=UDim2.fromOffset(34,22)
bodyBtn.Position=UDim2.fromOffset(30,170)
bodyBtn.BackgroundColor3=ELc
bodyBtn.Text="頭"
bodyBtn.TextColor3=W
bodyBtn.TextSize=11
bodyBtn.Font=Enum.Font.GothamBold
bodyBtn.AutoButtonColor=false
bodyBtn.BorderSizePixel=0
bodyBtn.Active=true
bodyBtn.Parent=gui
Instance.new("UICorner",bodyBtn).CornerRadius=UDim.new(0,5)

local bodyStroke=Instance.new("UIStroke")
bodyStroke.Color=GR
bodyStroke.Thickness=1
bodyStroke.Transparency=0.5
bodyStroke.Parent=bodyBtn

-- 拖動
local dragging,moved,suppressClick=false,false,false
local dragStart,startPos
local dragConn1=bodyBtn.InputBegan:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        dragging=true; moved=false; suppressClick=false
        dragStart=i.Position; startPos=bodyBtn.Position
    end
end)
local dragConn2=U.InputChanged:Connect(function(i)
    if not dragging then return end
    if i.UserInputType~=Enum.UserInputType.MouseMovement and i.UserInputType~=Enum.UserInputType.Touch then return end
    local d=i.Position-dragStart
    if d.Magnitude<6 then return end
    moved=true
    bodyBtn.Position=UDim2.new(startPos.X.Scale,startPos.X.Offset+d.X,startPos.Y.Scale,startPos.Y.Offset+d.Y)
end)
local dragConn3=U.InputEnded:Connect(function(i)
    if i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch then
        if moved then suppressClick=true end
        moved=false
        dragging=false
    end
end)

local Settings={
    Aim=false,
    AimBody="Head",           -- "Head" 或 "Body"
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

local Util,EL,FighterController
pcall(function() Util=require(ReplicatedStorage.Modules:WaitForChild("Utility")) end)
pcall(function() EL=require(ReplicatedStorage.Modules:WaitForChild("EnumLibrary")) end)
pcall(function() FighterController=require(lp.PlayerScripts:WaitForChild("Controllers"):WaitForChild("FighterController")) end)
local startEnum
if EL then pcall(function() startEnum=EL:ToEnum("StartShooting") end) end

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
    if root then table.insert(o,root.Position+Vector3.new(0,1.5,0)) end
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

-- 頭部多候選點（含高度補償）
local function headPoint(char,head,origins)
    if not head or not head:IsA("BasePart") then return nil end
    local hp=head.Position
    local sz=head.Size
    local yOff=getHeightOffset(head)
    local hx=sz.X*0.42
    local hy=sz.Y*0.35
    local hz=sz.Z*0.42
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

-- 身體多候選點（與頭部同樣的邊緣邏輯）
local function bodyPoint(char,origins)
    local torsoParts={"UpperTorso","LowerTorso","Torso"}
    for _,tname in ipairs(torsoParts) do
        local part=char:FindFirstChild(tname)
        if part and part:IsA("BasePart") then
            local pos=part.Position
            local sz=part.Size
            local hx=sz.X*0.42
            local hy=sz.Y*0.35
            local hz=sz.Z*0.42
            local cands={
                pos,
                pos+Vector3.new(0,hy,0),
                pos+Vector3.new(0,-hy,0),
                pos+Vector3.new(hx,0,0),
                pos+Vector3.new(-hx,0,0),
                pos+Vector3.new(0,0,hz),
                pos+Vector3.new(0,0,-hz),
                pos+Vector3.new(hx,hy,0),
                pos+Vector3.new(-hx,hy,0),
                pos+Vector3.new(hx,-hy,0),
                pos+Vector3.new(-hx,-hy,0),
                pos+Vector3.new(0,hy,hz),
                pos+Vector3.new(0,hy,-hz),
            }
            for _,p in ipairs(cands) do
                for _,o in ipairs(origins) do
                    if hitsTargetStrict(o,p,char) then return p,part end
                end
            end
        end
    end
    local limbOrder={"LeftUpperArm","RightUpperArm","Left Arm","Right Arm","LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg"}
    for _,name in ipairs(limbOrder) do
        local part=char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            local pos=part.Position
            local sz=part.Size
            local hx=sz.X*0.42
            local hy=sz.Y*0.35
            local hz=sz.Z*0.42
            local cands={
                pos,
                pos+Vector3.new(0,hy,0),
                pos+Vector3.new(0,-hy,0),
                pos+Vector3.new(hx,0,0),
                pos+Vector3.new(-hx,0,0),
                pos+Vector3.new(0,0,hz),
                pos+Vector3.new(0,0,-hz),
            }
            for _,p in ipairs(cands) do
                for _,o in ipairs(origins) do
                    if hitsTargetStrict(o,p,char) then return p,part end
                end
            end
        end
    end
    local root=char:FindFirstChild("HumanoidRootPart")
    if root and root:IsA("BasePart") then
        for _,o in ipairs(origins) do
            if hitsTargetStrict(o,root.Position,char) then return root.Position,root end
        end
    end
    return nil
end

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

-- 依 AimBody 決定優先部位，另一部位作回退
local function bestPointForChar(char,origins,allowBody)
    if Settings.AimBody=="Body" then
        local bp,bpart=cachedBodyPoint(char,origins)
        if bp then return bp,false end
        local p,part=cachedHeadPoint(char,origins)
        if p then return p,true end
        return nil,false
    else
        local p,part=cachedHeadPoint(char,origins)
        if p then return p,true end
        if allowBody then
            local bp,bpart=cachedBodyPoint(char,origins)
            if bp then return bp,false end
        end
        return nil,false
    end
end

local function pickTarget(origins)
    local m=tid(lp)
    local myRoot=rt()
    if not myRoot then return nil end
    local best,bd=nil,math.huge
    local bestPreferred,bpd=nil,math.huge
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
                    local preferred
                    if Settings.AimBody=="Body" then
                        preferred=not isHead
                    else
                        preferred=isHead
                    end
                    if not preferred then score=score+5000 end
                    if score<bd then best,bd=p,score end
                    if preferred and d<bpd then bestPreferred,bpd=p,d end
                end
            end
        end
    end
    if bestPreferred then return bestPreferred end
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
    local allowBody
    if Settings.AimBody=="Body" then
        allowBody=true
    else
        allowBody=not L.isBody or (now-L.lastBodyTime)<Settings.FallbackBody
    end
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
    local allowBody
    if Settings.AimBody=="Body" then
        allowBody=true
    else
        allowBody=not X.Lock.isBody or (now-X.Lock.lastBodyTime)<Settings.FallbackBody
    end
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

-- 頭/身按鈕外觀
local function refreshBodyBtn()
    if Settings.AimBody=="Head" then
        bodyBtn.Text="頭"
        bodyBtn.BackgroundColor3=ELc
        bodyBtn.TextColor3=W
    else
        bodyBtn.Text="身"
        bodyBtn.BackgroundColor3=W
        bodyBtn.TextColor3=BK
    end
end
refreshBodyBtn()

local actConn=bodyBtn.Activated:Connect(function()
    if suppressClick then suppressClick=false return end
    if Settings.AimBody=="Head" then
        Settings.AimBody="Body"
    else
        Settings.AimBody="Head"
    end
    refreshBodyBtn()
end)

-- 主循環
RunService:BindToRenderStep("AimView",Enum.RenderPriority.Camera.Value-1,function(dt)
    if not Settings.Aim and not X.co and not X.lk then return end
    if Settings.Aim and alv(lp.Character) then
        updateAim(dt)
    else
        rel() cown(false)
    end
end)

local hbConn=RunService.Heartbeat:Connect(function()
    if Settings.Aim then
        for i=1,Settings.FireCallsPerFrame do
            RagebotFire()
        end
    end
end)

local charAddedConn=lp.CharacterAdded:Connect(function()
    X.Lock.player=nil
    X.Lock.pos=nil
    X.Lock.lastSeen=0
    X.Lock.isBody=false
    rel() cown(false)
end)

-- 對外接口（供開關腳本調用）
getgenv().AimScriptStart=function()
    Settings.Aim=true
end

getgenv().AimScriptStop=function()
    Settings.Aim=false
    rel() cown(false)
    X.Lock.player=nil
    X.Lock.pos=nil
    X.Lock.lastSeen=0
    X.Lock.isBody=false
end

getgenv().AimScriptDestroy=function()
    Settings.Aim=false
    pcall(function() RunService:UnbindFromRenderStep("AimView") end)
    pcall(function() if hbConn then hbConn:Disconnect() end end)
    pcall(function() if charAddedConn then charAddedConn:Disconnect() end end)
    pcall(function() if dragConn1 then dragConn1:Disconnect() end end)
    pcall(function() if dragConn2 then dragConn2:Disconnect() end end)
    pcall(function() if dragConn3 then dragConn3:Disconnect() end end)
    pcall(function() if actConn then actConn:Disconnect() end end)
    pcall(function() gui:Destroy() end)
    getgenv().AimScriptStart=nil
    getgenv().AimScriptStop=nil
    getgenv().AimScriptDestroy=nil
end

warn("[Aim] loaded")
