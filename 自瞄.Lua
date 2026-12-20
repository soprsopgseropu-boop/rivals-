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
    RagebotCooldown=0.03,
}

local X={
    TK={"Team","TeamName","TeamId","TeamID","TeamColor","Side","Squad"},
    dead=setmetatable({},{__mode="k"}),
    tc=setmetatable({},{__mode="k"}),
    rq=RaycastParams.new(),
    co=false,ct=nil,
    lk=false,sa=true,
    dirs360={},
    Lock={player=nil,pos=nil},
}

X.rq.FilterType=Enum.RaycastFilterType.Exclude
X.rq.RespectCanCollide=false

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
    if not inst then return false end
    return inst==targetChar or inst:IsDescendantOf(targetChar)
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

-- 头部多點：真實頭位置優先、滑鏟時頭高度會變、邊緣取樣
local function getHeadPoints(head)
    local hp=head.Position
    local sz=head.Size
    local pts={}
    table.insert(pts, hp)                                        -- 中心
    table.insert(pts, hp+Vector3.new(0, sz.Y*0.35, 0))           -- 上中
    table.insert(pts, hp+Vector3.new(0, -sz.Y*0.35, 0))          -- 下中
    table.insert(pts, hp+Vector3.new(0, sz.Y*0.5-0.05, 0))       -- 頂
    table.insert(pts, hp+Vector3.new(0, -sz.Y*0.5+0.05, 0))      -- 底
    local hx=sz.X*0.5-0.05
    local hz=sz.Z*0.5-0.05
    for i=1,12 do
        local d=X.dirs360[i]
        table.insert(pts, hp+Vector3.new(d.X*hx, 0, d.Z*hz))     -- 水平 12 方向邊緣
    end
    for i=1,12 do
        local d=X.dirs360[i]
        table.insert(pts, hp+Vector3.new(d.X*hx, sz.Y*0.3, d.Z*hz))   -- 上半邊緣
        table.insert(pts, hp+Vector3.new(d.X*hx, -sz.Y*0.3, d.Z*hz))  -- 下半邊緣
    end
    return pts
end

-- 按順序：中心 → 上下 → 邊緣。回傳第一個可見
local function headBestPoint(char,head,origins)
    if not head or not head:IsA("BasePart") then return nil end
    local pts=getHeadPoints(head)
    for _,p in ipairs(pts) do
        for _,o in ipairs(origins) do
            if hitsTarget(o,p,char) then return p,head end
        end
    end
    return nil
end

local function bodyBestPoint(char,origins)
    local order={"UpperTorso","LowerTorso","Torso","LeftUpperArm","RightUpperArm","Left Arm","Right Arm","LeftUpperLeg","RightUpperLeg","Left Leg","Right Leg","HumanoidRootPart"}
    for _,name in ipairs(order) do
        local part=char:FindFirstChild(name)
        if part and part:IsA("BasePart") then
            for _,o in ipairs(origins) do
                if hitsTarget(o,part.Position,char) then return part.Position,part end
            end
        end
    end
    return nil
end

local function bestPointForChar(char,origins)
    local head=char:FindFirstChild("Head")
    local p,part=headBestPoint(char,head,origins)
    if p then return p,true end
    local bp,bpart=bodyBestPoint(char,origins)
    if bp then return bp,false end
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
            local root=char and char:FindFirstChild("HumanoidRootPart")
            if root then
                local hp,isHead=bestPointForChar(char,origins)
                if hp then
                    local d=(root.Position-myRoot.Position).Magnitude
                    local score=d
                    if not isHead then score=score+5000 end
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

-- 直接強鎖：不平滑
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

-- 每幀重算、直鎖、不打空槍
local function updateAim(dt)
    local cam=Workspace.CurrentCamera
    local origins=getOrigins()
    if #origins==0 then
        X.Lock.player=nil X.Lock.pos=nil
        rel() cown(false)
        return
    end
    local myChar=lp.Character
    if not myChar or not alv(myChar) then
        X.Lock.player=nil X.Lock.pos=nil
        rel() cown(false)
        return
    end
    local L=X.Lock
    local t=L.player
    if t and (not t.Character or not alv(t.Character)) then t=nil end
    if t and not ok(t,tid(lp)) then t=nil end
    if not t then
        t=pickTarget(origins)
        L.player=t
        L.pos=nil
    end
    if not t or not t.Character then
        rel() cown(false)
        return
    end
    local char=t.Character
    local hp,isHead=bestPointForChar(char,origins)
    if not hp then
        rel() cown(false)
        return
    end
    L.pos=hp
    cown(true)
    lookLock(cam,hp)
    fcLock(hp)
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
    local hp=bestPointForChar(char,origins)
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
