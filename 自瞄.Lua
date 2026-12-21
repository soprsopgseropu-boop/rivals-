-- ========== 自瞄.Lua（完整功能脚本） ==========
local Players=game:GetService("Players")
local U=game:GetService("UserInputService")
local RunService=game:GetService("RunService")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local Workspace=game:GetService("Workspace")
local lp=Players.LocalPlayer

local Settings={
    Aim=false,
    AimBody="Head",
    AimIgnoreTeam=true,
    AimRange=1500,
    RagebotEnabled=true,
    RagebotCooldown=0,
    FireCallsPerFrame=3,
    HeightComp=0.35,
    HeightCompMax=0.42,
    HeadCacheTTL=0.04,
}

local X={
    TK={"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    dead=setmetatable({},{__mode="k"}),
    tc=setmetatable({},{__mode="k"}),
    rq=RaycastParams.new(),
    co=false,ct=nil,
    lk=false,sa=true,
    Lock={player=nil,pos=nil,lastSeen=0,headIdx=nil,bodyIdx=nil},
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

local function headPoint(char,head,origins,stickyIdx)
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
    if stickyIdx and cands[stickyIdx] then
        local p=cands[stickyIdx]
        for _,o in ipairs(origins) do
            if hitsTargetStrict(o,p,char) then return p,head,stickyIdx end
        end
    end
    for i,p in ipairs(cands) do
        for _,o in ipairs(origins) do
            if hitsTargetStrict(o,p,char) then return p,head,i end
        end
    end
    return nil
end

local function bodyCandidatePoints(part)
    local pos=part.Position
    local sz=part.Size
    local hx=sz.X*0.42
    local hy=sz.Y*0.42
    local hz=sz.Z*0.42
    return {
        pos+Vector3.new(0,-hy,0),
        pos,
        pos+Vector3.new(0,-hy*0.6,0),
        pos+Vector3.new(0,-hy*0.3,0),
        pos+Vector3.new(0, hy*0.5,0),
        pos+Vector3.new(hx,-hy*0.6,0),
        pos+Vector3.new(-hx,-hy*0.6,0),
        pos+Vector3.new(0,-hy*0.6,hz),
        pos+Vector3.new(0,-hy*0.6,-hz),
        pos+Vector3.new(hx,-hy*0.3,0),
        pos+Vector3.new(-hx,-hy*0.3,0),
        pos+Vector3.new(0,-hy*0.3,hz),
        pos+Vector3.new(0,-hy*0.3,-hz),
    }
end

local function bodyPoint(char,origins,stickyIdx)
    local function tryParts(list,idxBase)
        for pi,tname in ipairs(list) do
            local part=char:FindFirstChild(tname)
            if part and part:IsA("BasePart") then
                local cands=bodyCandidatePoints(part)
                local base=idxBase+(pi-1)*100
                if stickyIdx and stickyIdx>base and stickyIdx<=base+#cands then
                    local p=cands[stickyIdx-base]
                    for _,o in ipairs(origins) do
                        if hitsTargetStrict(o,p,char) then return p,part,stickyIdx end
                    end
                end
                for ci,p in ipairs(cands) do
                    for _,o in ipairs(origins) do
                        if hitsTargetStrict(o,p,char) then return p,part,base+ci end
                    end
                end
            end
        end
        return nil
    end
    local r1=tryParts({"UpperTorso","LowerTorso","Torso"},0)
    if r1 then return r1 end
    local r2=tryParts({"LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg","LeftUpperArm","RightUpperArm","Left Arm","Right Arm"},500)
    if r2 then return r2 end
    local root=char:FindFirstChild("HumanoidRootPart")
    if root and root:IsA("BasePart") then
        local cands=bodyCandidatePoints(root)
        for ci,p in ipairs(cands) do
            for _,o in ipairs(origins) do
                if hitsTargetStrict(o,p,char) then return p,root,1000+ci end
            end
        end
    end
    return nil
end

local function cachedHeadPoint(char,origins,stickyIdx)
    local c=X.headCache[char]
    local now=tick()
    if c and now-c[2]<Settings.HeadCacheTTL then return c[1],c[3],c[4] end
    local head=char:FindFirstChild("Head")
    local p,part,idx=headPoint(char,head,origins,stickyIdx)
    X.headCache[char]={p,now,part,idx}
    return p,part,idx
end

local function cachedBodyPoint(char,origins,stickyIdx)
    local c=X.bodyCache[char]
    local now=tick()
    if c and now-c[2]<Settings.HeadCacheTTL then return c[1],c[3],c[4] end
    local p,part,idx=bodyPoint(char,origins,stickyIdx)
    X.bodyCache[char]={p,now,part,idx}
    return p,part,idx
end

local function bestPointForChar(char,origins,lock)
    if Settings.AimBody=="Body" then
        local bp,bpart,idx=cachedBodyPoint(char,origins,lock and lock.bodyIdx)
        if bp then return bp,bpart,idx,"Body" end
        return nil
    else
        local hp,hpart,idx=cachedHeadPoint(char,origins,lock and lock.headIdx)
        if hp then return hp,hpart,idx,"Head" end
        return nil
    end
end

local function pickTarget(origins)
    local m=tid(lp)
    local myRoot=rt()
    if not myRoot then return nil end
    local best,bd=nil,math.huge
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and ok(p,m) then
            local char=p.Character
            local root=char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local hp=bestPointForChar(char,origins,nil)
                if hp then
                    local d=(root.Position-myRoot.Position).Magnitude
                    local score=d
                    if enemyHasSpecial(p) then score=score+10000 end
                    if score<bd then best,bd=p,score end
                end
            end
        end
    end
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
        X.Lock.player=nil X.Lock.pos=nil X.Lock.lastSeen=0
        X.Lock.headIdx=nil X.Lock.bodyIdx=nil
        rel() cown(false)
        return
    end
    local myChar=lp.Character
    if not myChar or not alv(myChar) then
        X.Lock.player=nil X.Lock.pos=nil X.Lock.lastSeen=0
        X.Lock.headIdx=nil X.Lock.bodyIdx=nil
        rel() cown(false)
        return
    end
    local L=X.Lock
    local now=tick()
    local t=L.player
    local currentPoint=nil
    if t and t.Character and alv(t.Character) and ok(t,tid(lp)) then
        local hp,part,idx,mode=bestPointForChar(t.Character,origins,L)
        if hp then
            currentPoint=hp
            if mode=="Head" then L.headIdx=idx else L.bodyIdx=idx end
            L.lastSeen=now
        end
    else
        t=nil
    end
    if not currentPoint then
        local nt=pickTarget(origins)
        if not nt then
            L.player=nil L.pos=nil L.lastSeen=0
            L.headIdx=nil L.bodyIdx=nil
            rel() cown(false)
            return
        end
        t=nt
        L.player=t
        L.headIdx=nil
        L.bodyIdx=nil
        local hp,part,idx,mode=bestPointForChar(t.Character,origins,L)
        if not hp then
            rel() cown(false)
            return
        end
        currentPoint=hp
        if mode=="Head" then L.headIdx=idx else L.bodyIdx=idx end
        L.lastSeen=now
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
    local hp=X.Lock.pos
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
    X.Lock.headIdx=nil
    X.Lock.bodyIdx=nil
    rel() cown(false)
end)

getgenv().AimScriptStart=function()
    Settings.Aim=true
end

getgenv().AimScriptStop=function()
    Settings.Aim=false
    rel() cown(false)
    X.Lock.player=nil
    X.Lock.pos=nil
    X.Lock.lastSeen=0
    X.Lock.headIdx=nil
    X.Lock.bodyIdx=nil
end

getgenv().AimScriptSetBody=function(mode)
    if mode=="Head" or mode=="Body" then
        Settings.AimBody=mode
        X.headCache=setmetatable({},{__mode="k"})
        X.bodyCache=setmetatable({},{__mode="k"})
        X.Lock.player=nil
        X.Lock.pos=nil
        X.Lock.headIdx=nil
        X.Lock.bodyIdx=nil
        return true
    end
    return false
end

getgenv().AimScriptGetBody=function()
    return Settings.AimBody
end

getgenv().AimScriptDestroy=function()
    Settings.Aim=false
    pcall(function() RunService:UnbindFromRenderStep("AimView") end)
    pcall(function() if hbConn then hbConn:Disconnect() end end)
    pcall(function() if charAddedConn then charAddedConn:Disconnect() end end)
    getgenv().AimScriptStart=nil
    getgenv().AimScriptStop=nil
    getgenv().AimScriptSetBody=nil
    getgenv().AimScriptGetBody=nil
    getgenv().AimScriptDestroy=nil
end

warn("[Aim] loaded")
