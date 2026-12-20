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
    AimRange=1000,
    AimSpeed=10,
    AimLockTime=1.2,
    AimRepickInterval=0.04,
    RagebotEnabled=true,
    RagebotCooldown=0.05,
}

local X={
    TK={"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    dead=setmetatable({},{__mode="k"}),
    tc=setmetatable({},{__mode="k"}),
    rq=RaycastParams.new(),
    co=false,ct=nil,
    lk=false,sa=true,
    dirs360={},
    Lock={player=nil,pos=nil,until_=0,lastRepick=0}
}
X.rq.FilterType=Enum.RaycastFilterType.Exclude
X.rq.RespectCanCollide=true
for i=1,12 do
    local a=(i-1)*math.pi/6
    table.insert(X.dirs360,Vector3.new(math.cos(a),0,math.sin(a)))
end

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

local function hitsTarget(origin,pos,targetChar)
    local dv=pos-origin
    local l=dv.Magnitude
    if l<0.5 then return true end
    X.rq.FilterDescendantsInstances=lp.Character and {lp.Character} or {}
    local res=Workspace:Raycast(origin,dv.Unit*l,X.rq)
    if not res then return false end
    local inst=res.Instance
    return inst and (inst==targetChar or inst:IsDescendantOf(targetChar))
end

local function getOrigins()
    local char=lp.Character
    local o={}
    if not char then return o end
    local head=char:FindFirstChild("Head")
    local root=char:FindFirstChild("HumanoidRootPart")
    if head then table.insert(o,head.Position) end
    if root then
        local base=root.Position+Vector3.new(0,1.5,0)
        local right=root.CFrame.RightVector
        local look=root.CFrame.LookVector
        table.insert(o,base)
        table.insert(o,base+right*0.6)
        table.insert(o,base-right*0.6)
        table.insert(o,base+look*0.5)
    end
    return o
end

local function bestPointForChar(char,origins)
    if not char then return nil,false end
    local head=char:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        local hp=head.CFrame.Position
        for _,o in ipairs(origins) do
            if hitsTarget(o,hp,char) then return hp,true end
        end
        local hx,hz=head.Size.X*0.5,head.Size.Z*0.5
        for _,d in ipairs(X.dirs360) do
            local p=hp+Vector3.new(d.X*hx,0,d.Z*hz)
            for _,o in ipairs(origins) do
                if hitsTarget(o,p,char) then return p,true end
            end
        end
    end
    local ok1,bcf,bsz=pcall(function() return char:GetBoundingBox() end)
    if ok1 and bcf and bsz then
        local hx,hy,hz=bsz.X*0.5,bsz.Y*0.5,bsz.Z*0.5
        local c=bcf.Position
        for _,yy in ipairs({hy*0.3,0,-hy*0.3}) do
            for _,d in ipairs(X.dirs360) do
                local p=c+Vector3.new(d.X*hx,yy,d.Z*hz)
                for _,o in ipairs(origins) do
                    if hitsTarget(o,p,char) then return p,true end
                end
            end
        end
    end
    return nil,false
end

local function pickTarget(origins)
    local m=tid(lp)
    local myRoot=rt()
    if not myRoot then return nil end
    local best,bd=nil,math.huge
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and ok(p,m) then
            local char=p.Character
            local head=char and char:FindFirstChild("Head")
            if head then
                local hp=head.Position
                for _,o in ipairs(origins) do
                    if hitsTarget(o,hp,char) then
                        local root=char:FindFirstChild("HumanoidRootPart")
                        local d=root and (root.Position-myRoot.Position).Magnitude or 9999
                        if d<bd then best,bd=p,d end
                        break
                    end
                end
            end
        end
    end
    if best then return best end
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=lp and ok(p,m) then
            local char=p.Character
            if char then
                local _,vis=bestPointForChar(char,origins)
                if vis then
                    local root=char:FindFirstChild("HumanoidRootPart")
                    local d=root and (root.Position-myRoot.Position).Magnitude or 9999
                    if d<bd then best,bd=p,d end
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

local function look(cam,tp,dt)
    local cpos=cam.CFrame.Position
    local dir=tp-cpos
    if dir.Magnitude<.1 then return end
    local desired=CFrame.lookAt(cpos,tp)
    local alpha=1-0.5^(dt*Settings.AimSpeed)
    cam.CFrame=cam.CFrame:Lerp(desired,alpha)
end

local function fc(tp,dt)
    local r,h=rt(),hm()
    if not(r and h)then return end
    if not X.lk then X.lk=true X.sa=h.AutoRotate end
    if h.AutoRotate then h.AutoRotate=false end
    local p=r.Position
    local f=Vector3.new(tp.X,p.Y,tp.Z)
    if(f-p).Magnitude<.1 then return end
    local alpha=1-0.5^(dt*Settings.AimSpeed)
    r.CFrame=r.CFrame:Lerp(CFrame.lookAt(p,f),alpha)
end

local function rel()
    if not X.lk then return end
    X.lk=false
    local h=hm()
    if h then h.AutoRotate=X.sa end
end

local function updateAim(dt)
    local now=os.clock()
    local cam=Workspace.CurrentCamera
    local origins=getOrigins()
    if #origins==0 then rel() cown(false) return false end
    local myChar=lp.Character
    if not myChar or not alv(myChar) then X.Lock.player=nil rel() cown(false) return false end
    local L=X.Lock
    local valid=false
    if L.player and L.player.Parent and L.player.Character then
        local char=L.player.Character
        local root=char:FindFirstChild("HumanoidRootPart")
        local myRoot=rt()
        if alv(char) and root and myRoot and now<L.until_ then
            if (root.Position-myRoot.Position).Magnitude<=Settings.AimRange then valid=true end
        end
    end
    if not valid then
        local p=pickTarget(origins)
        L.player=p
        L.pos=nil
        L.until_=now+Settings.AimLockTime
        L.lastRepick=0
    end
    if not L.player or not L.player.Character then rel() cown(false) return false end
    local char=L.player.Character
    if not L.pos or now-L.lastRepick>=Settings.AimRepickInterval then
        L.lastRepick=now
        local head=char:FindFirstChild("Head")
        local aimPos=nil
        if head then
            local hp=head.Position
            for _,o in ipairs(origins) do
                if hitsTarget(o,hp,char) then aimPos=hp break end
            end
        end
        if not aimPos then
            local pt,vis=bestPointForChar(char,origins)
            if vis then aimPos=pt end
        end
        L.pos=aimPos
    end
    if not L.pos then rel() cown(false) return false end
    cown(true)
    look(cam,L.pos,dt)
    fc(L.pos,dt)
    return true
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
    local aimPos=nil
    local head=char:FindFirstChild("Head")
    if head then
        local hp=head.Position
        for _,o in ipairs(origins) do
            if hitsTarget(o,hp,char) then aimPos=hp break end
        end
    end
    if not aimPos then
        local pt,vis=bestPointForChar(char,origins)
        if vis then aimPos=pt end
    end
    if not aimPos then return end
    rageLastFire=tick()
    local originPos=myRoot.Position+Vector3.new(0,1,0)
    local aimCF=CFrame.lookAt(originPos,aimPos)
    local targetCF=head and head.CFrame or CFrame.new(aimPos)
    local offset=Vector3.new((math.random()-0.5)*0.02,(math.random()-0.5)*0.02,(math.random()-0.5)*0.02)
    local aimedPos=aimPos+offset
    local objSpace=targetCF:ToObjectSpace(CFrame.new(aimedPos))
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
    if Settings.Aim and alv(lp.Character) then updateAim(dt) else rel() cown(false) end
end)

RunService.Heartbeat:Connect(function()
    if Settings.Aim then RagebotFire() end
end)

lp.CharacterAdded:Connect(function()
    X.Lock.player=nil
    X.Lock.pos=nil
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
