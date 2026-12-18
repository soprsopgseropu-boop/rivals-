local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local UIS=game:GetService("UserInputService")
local CoreGui=game:GetService("CoreGui")
local Workspace=game:GetService("Workspace")
local HttpService=game:GetService("HttpService")

local lp=Players.LocalPlayer
local PlayerGui=lp:WaitForChild("PlayerGui")

for _,nm in ipairs({"CompetitorCrosshairPanel","CompetitorCrosshairOverlay"}) do
pcall(function()local o=CoreGui:FindFirstChild(nm)if o then o:Destroy()end end)
pcall(function()local o=PlayerGui:FindFirstChild(nm)if o then o:Destroy()end end)
end

local W=Color3.new(1,1,1)
local BK=Color3.new(0,0,0)
local ELc=Color3.fromRGB(34,34,34)
local GR=Color3.fromRGB(150,150,150)
local BG=Color3.fromRGB(20,20,20)

local PRESET_FILE="CompetitorCrosshair_Presets.json"

local DEFAULTS={
enabled=true,
up=true,down=true,left=true,right=true,
ur=true,ul=true,dr=true,dl=true,
sur=true,sul=true,sdr=true,sdl=true,
dot=true,outline=true,ring=true,
ringSquare=false,ringSize=30,ringThick=2,ringRot=0,ringColor=W,
cLen=12,cThick=2,cGap=6,cRot=0,cColor=W,
xLen=10,xThick=2,xGap=6,xRot=0,xColor=W,
sLen=10,sThick=2,sGap=6,sRot=0,sColor=W,
spin=false,spinSpeed=90,
spinTrail=false,spinTrailCount=8,spinTrailOpacity=60,
opacity=100,
rainbowCrosshair=false,rainbowButtons=false,
extraComponents={},
}

local S={}
for k,v in pairs(DEFAULTS)do
if type(v)=="table"then
local nt={}
for i,item in ipairs(v)do nt[i]=item end
S[k]=nt
else
S[k]=v
end
end

local currentPresetName="預設"
local PresetStore={list={},order={}}
local refreshAllFns={}
local liveAutoApply=true
local LIMITS={min=-40,max=100}

local function serializeColor(c)return{R=c.R,G=c.G,B=c.B}end
local function deserializeColor(t)
if type(t)=="table"and type(t.R)=="number"and type(t.G)=="number"and type(t.B)=="number"then
return Color3.new(t.R,t.G,t.B)
end
return W
end

local function serializeState(st)
local out={}
for k,v in pairs(st)do
if typeof(v)=="Color3"then
out[k]=serializeColor(v)
elseif type(v)=="number"or type(v)=="boolean"or type(v)=="string"then
out[k]=v
elseif type(v)=="table"then
local arr={}
for i,item in ipairs(v)do
if type(item)=="table"then
local c={}
for ck,cv in pairs(item)do
if typeof(cv)=="Color3"then
c[ck]=serializeColor(cv)
elseif type(cv)=="number"or type(cv)=="boolean"or type(cv)=="string"then
c[ck]=cv
end
end
arr[i]=c
end
end
out[k]=arr
end
end
return out
end

local function deserializeState(t)
local out={}
for k,def in pairs(DEFAULTS)do
local v=t[k]
if v==nil then
out[k]=def
elseif typeof(def)=="Color3"then
out[k]=deserializeColor(v)
elseif type(def)=="table"then
local arr={}
if type(v)=="table"then
for i,item in ipairs(v)do
if type(item)=="table"then
local c={}
for ck,cv in pairs(item)do
if ck=="color"then
c[ck]=deserializeColor(cv)
elseif type(cv)=="number"or type(cv)=="boolean"or type(cv)=="string"then
c[ck]=cv
end
end
arr[i]=c
end
end
end
out[k]=arr
elseif type(def)==type(v)then
out[k]=v
else
out[k]=def
end
end
return out
end

local function savePresetFile()
if not writefile then return end
pcall(function()
local data={current=currentPresetName,presets={},limits={min=LIMITS.min,max=LIMITS.max}}
for name,st in pairs(PresetStore.list)do
data.presets[name]=serializeState(st)
end
writefile(PRESET_FILE,HttpService:JSONEncode(data))
end)
end

local function syncCurrentPreset()
if not liveAutoApply then return end
if not PresetStore.list[currentPresetName]then
PresetStore.list[currentPresetName]=deserializeState(serializeState(S))
table.insert(PresetStore.order,currentPresetName)
end
PresetStore.list[currentPresetName]=deserializeState(serializeState(S))
savePresetFile()
end

local rebuildExtraUI
local function applyStateToS(st)
for k in pairs(DEFAULTS)do
if st[k]~=nil then
if type(DEFAULTS[k])=="table"then
local arr={}
for i,item in ipairs(st[k])do arr[i]=item end
S[k]=arr
else
S[k]=st[k]
end
end
end
for _,fn in ipairs(refreshAllFns)do pcall(fn)end
if rebuildExtraUI then rebuildExtraUI() end
end

local function loadPresetFile()
if not(isfile and readfile)then return end
if not isfile(PRESET_FILE)then return end
local ok,raw=pcall(readfile,PRESET_FILE)
if not ok or type(raw)~="string"then return end
local ok2,data=pcall(function()return HttpService:JSONDecode(raw)end)
if not ok2 or type(data)~="table"then return end
if type(data.presets)=="table"then
for name,st in pairs(data.presets)do
if type(name)=="string"and type(st)=="table"then
if not PresetStore.list[name]then table.insert(PresetStore.order,name)end
PresetStore.list[name]=deserializeState(st)
end
end
end
if type(data.limits)=="table"then
if type(data.limits.min)=="number"then LIMITS.min=data.limits.min end
if type(data.limits.max)=="number"then LIMITS.max=data.limits.max end
end
if type(data.current)=="string"and PresetStore.list[data.current]then
currentPresetName=data.current
applyStateToS(PresetStore.list[currentPresetName])
end
end

local function N(c,p,par)
local o=Instance.new(c)
for k,v in pairs(p)do o[k]=v end
o.Parent=par
return o
end
local function RC(o,r)return N("UICorner",{CornerRadius=UDim.new(0,r)},o)end
local function STR(o,col,th,tr)
return N("UIStroke",{Color=col or GR,Thickness=th or 1,Transparency=tr or .5,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},o)
end
local function isPress(i)return i.UserInputType==Enum.UserInputType.Touch or i.UserInputType==Enum.UserInputType.MouseButton1 end
local function isMove(i)return i.UserInputType==Enum.UserInputType.Touch or i.UserInputType==Enum.UserInputType.MouseMovement end
local function sameMove(d,i)
if d.UserInputType==Enum.UserInputType.Touch then return i==d end
return i.UserInputType==Enum.UserInputType.MouseMovement
end
local function sameEnd(d,i)
if d.UserInputType==Enum.UserInputType.Touch then return i==d end
return i.UserInputType==Enum.UserInputType.MouseButton1
end

local scroll,gui
local Lock,LockFn,LockEnd
local function releaseLock()
local e=LockEnd
Lock,LockFn,LockEnd=nil,nil,nil
if scroll then scroll.ScrollingEnabled=true end
if e then e()end
end
local function acquire(i,mv,en)
if Lock then return false end
Lock,LockFn,LockEnd=i,mv,en
if scroll then scroll.ScrollingEnabled=false end
return true
end
UIS.InputChanged:Connect(function(i)
if Lock and LockFn and isMove(i)and sameMove(Lock,i)then LockFn(i)end
end)
UIS.InputEnded:Connect(function(i)
if Lock and isPress(i)and sameEnd(Lock,i)then releaseLock()end
end)
local function tap(btn,fn)
local down=false
btn.InputBegan:Connect(function(i)if isPress(i)then down=true end end)
btn.InputEnded:Connect(function(i)if isPress(i)then down=false end end)
btn.MouseButton1Click:Connect(function()
if down then down=false fn() end
end)
btn.Activated:Connect(function()
if down then down=false fn() end
end)
end

local FC
pcall(function()
local ps=lp:FindFirstChild("PlayerScripts")
local ctrls=ps and ps:FindFirstChild("Controllers")
local mod=ctrls and ctrls:FindFirstChild("FighterController")
if mod then FC=require(mod)end
end)
local function inCombat()
local ok,res=pcall(function()
return FC and FC.LocalFighter and FC.LocalFighter.EquippedItem~=nil
end)
if ok and res then return true end
local ch=lp.Character
return ch~=nil and ch:FindFirstChildOfClass("Tool")~=nil
end

local overlayGui=N("ScreenGui",{Name="CompetitorCrosshairOverlay",ResetOnSpawn=false,IgnoreGuiInset=true,DisplayOrder=2147483646})
if not pcall(function()overlayGui.Parent=CoreGui end)then overlayGui.Parent=PlayerGui end

local HS=170
local C=HS/2
local holder=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(HS,HS),BackgroundTransparency=1},overlayGui)
local function newHolder()
return N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(1,1),BackgroundTransparency=1},holder)
end
local cHolder=newHolder()
local xHolder=newHolder()
local sHolder=newHolder()

local outlines={}
local function newRingPart(col)
local f=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),BackgroundTransparency=1,BorderSizePixel=0},holder)
local cr=RC(f,999)
local st=N("UIStroke",{Color=col,Thickness=1.2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},f)
return f,cr,st
end
local ringOut,ringOutC,ringOutS=newRingPart(BK)
local ringIn,ringInC,ringInS=newRingPart(BK)
local ringFrame,ringCorner,ringStroke=newRingPart(W)
table.insert(outlines,ringOutS)
table.insert(outlines,ringInS)

local dotFrame=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),BackgroundColor3=W,BorderSizePixel=0},holder)
table.insert(outlines,N("UIStroke",{Color=BK,Thickness=1.2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},dotFrame))

local function newBar(par)
local b=N("Frame",{AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=W,BorderSizePixel=0},par)
RC(b,1)
table.insert(outlines,N("UIStroke",{Color=BK,Thickness=1.2,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},b))
return b
end
local cb={up=newBar(cHolder),down=newBar(cHolder),left=newBar(cHolder),right=newBar(cHolder)}
local xb={up=newBar(xHolder),down=newBar(xHolder),left=newBar(xHolder),right=newBar(xHolder)}
local sb={ur=newBar(sHolder),ul=newBar(sHolder),dr=newBar(sHolder),dl=newBar(sHolder)}

local extraHolder=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(HS,HS),BackgroundTransparency=1},overlayGui)
local trailRoot=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(HS,HS),BackgroundTransparency=1},overlayGui)

local function newGhostBar(par)
local b=N("Frame",{AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=W,BorderSizePixel=0},par)
RC(b,1)
return b
end

local trailGhosts={}
local function newTrailGhost()
local g={}
g.root=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(HS,HS),BackgroundTransparency=1},trailRoot)
g.cSub=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(1,1),BackgroundTransparency=1},g.root)
g.xSub=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(1,1),BackgroundTransparency=1},g.root)
g.sSub=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromScale(1,1),BackgroundTransparency=1},g.root)
g.cBars={up=newGhostBar(g.cSub),down=newGhostBar(g.cSub),left=newGhostBar(g.cSub),right=newGhostBar(g.cSub)}
g.xBars={up=newGhostBar(g.xSub),down=newGhostBar(g.xSub),left=newGhostBar(g.xSub),right=newGhostBar(g.xSub)}
g.sBars={ur=newGhostBar(g.sSub),ul=newGhostBar(g.sSub),dr=newGhostBar(g.sSub),dl=newGhostBar(g.sSub)}
local rg=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),BackgroundTransparency=1,BorderSizePixel=0},g.root)
g.ringCorner=RC(rg,999)
local rst=N("UIStroke",{Color=W,Thickness=1.5,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},rg)
g.ring=rg
g.ringStroke=rst
g.root.Visible=false
return g
end
for i=1,20 do trailGhosts[i]=newTrailGhost() end

local extraFrames={}

local hiddenVanilla={}
local vanillaHidden=false
local function hideVanilla()
if vanillaHidden then return end
vanillaHidden=true
pcall(function()UIS.MouseIconEnabled=false end)
for _,d in ipairs(PlayerGui:GetDescendants())do
if d:IsA("GuiObject")then
local nm=d.Name:lower()
if(nm:find("crosshair")or nm:find("reticle")or nm:find("aimpoint"))and d.Visible and not d:IsDescendantOf(overlayGui)and not(gui and d:IsDescendantOf(gui))then
d.Visible=false
hiddenVanilla[d]=true
end
end
end
end
local function restoreVanilla()
if not vanillaHidden then return end
vanillaHidden=false
pcall(function()UIS.MouseIconEnabled=true end)
for d in pairs(hiddenVanilla)do if d.Parent then d.Visible=true end end
table.clear(hiddenVanilla)
end

local function layoutBars(bars,lenRaw,thickRaw,gapRaw,color,trans,vis,center)
local len=math.abs(lenRaw)
local thick=math.abs(thickRaw)
local show=len>0.05 and thick>0.05
local gap=gapRaw
bars.up.Visible=vis.up and show
bars.down.Visible=vis.down and show
bars.left.Visible=vis.left and show
bars.right.Visible=vis.right and show
bars.up.Size=UDim2.fromOffset(math.max(thick,0.01),math.max(len,0.01))
bars.up.Position=UDim2.fromOffset(center,center-gap-len/2)
bars.down.Size=UDim2.fromOffset(math.max(thick,0.01),math.max(len,0.01))
bars.down.Position=UDim2.fromOffset(center,center+gap+len/2)
bars.left.Size=UDim2.fromOffset(math.max(len,0.01),math.max(thick,0.01))
bars.left.Position=UDim2.fromOffset(center-gap-len/2,center)
bars.right.Size=UDim2.fromOffset(math.max(len,0.01),math.max(thick,0.01))
bars.right.Position=UDim2.fromOffset(center+gap+len/2,center)
for _,b in pairs(bars)do
b.BackgroundColor3=color
b.BackgroundTransparency=trans
end
end

local slashDefs={ur={1,-1,45},ul={-1,-1,-45},dr={1,1,-45},dl={-1,1,45}}
local function layoutSlash(bars,lenRaw,thickRaw,gapRaw,color,trans,center,visKeys)
local len=math.abs(lenRaw)
local thick=math.abs(thickRaw)
local gap=gapRaw
local step=1/math.sqrt(2)
local innerOff=gap*step
for k,d in pairs(slashDefs)do
local b=bars[k]
b.Visible=(not visKeys or visKeys[k])and len>0.05 and thick>0.05
b.Size=UDim2.fromOffset(math.max(len,0.01),math.max(thick,0.01))
local centerDist=innerOff+len/2*step
b.Position=UDim2.fromOffset(center+d[1]*centerDist,center+d[2]*centerDist)
b.Rotation=d[3]
b.BackgroundColor3=color
b.BackgroundTransparency=trans
end
end

local function renderExtraComponents(trans,rbOn,rbColor)
for i=#extraFrames,1,-1 do
local ef=extraFrames[i]
if ef and ef.parent then ef.parent:Destroy() end
extraFrames[i]=nil
end
for idx,comp in ipairs(S.extraComponents)do
local cont=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),Size=UDim2.fromOffset(HS,HS),BackgroundTransparency=1},extraHolder)
local kind=comp.kind or "circle"
local sz=math.abs(comp.size or 30)
local th=math.abs(comp.thick or 2)
local gap=math.abs(comp.gap or 0)
local rot=comp.rot or 0
local col=comp.color or W
if rbOn then col=rbColor end

if kind=="circle" then
if sz>0.05 and th>0.05 then
local f=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(C,C),Size=UDim2.fromOffset(sz,sz),BackgroundTransparency=1,BorderSizePixel=0},cont)
RC(f,comp.square and 0 or 999)
N("UIStroke",{Color=col,Thickness=th,Transparency=trans,ApplyStrokeMode=Enum.ApplyStrokeMode.Border},f)
cont.Rotation=rot
end
elseif kind=="cross" then
local bars={}
for j=1,4 do
local b=N("Frame",{AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=col,BorderSizePixel=0},cont)
RC(b,1)
b.BackgroundTransparency=trans
bars[j]=b
end
layoutBars({up=bars[1],down=bars[2],left=bars[3],right=bars[4]},comp.size,comp.thick,comp.gap,col,trans,{up=true,down=true,left=true,right=true},C)
cont.Rotation=rot
elseif kind=="slash" then
local len=sz
local step=1/math.sqrt(2)
for j,d in ipairs(slashDefs)do
local b=N("Frame",{AnchorPoint=Vector2.new(.5,.5),BackgroundColor3=col,BorderSizePixel=0},cont)
RC(b,1)
b.BackgroundTransparency=trans
b.Size=UDim2.fromOffset(math.max(len,0.01),math.max(th,0.01))
local cd=gap*step+len/2*step
b.Position=UDim2.fromOffset(C+d[1]*cd,C+d[2]*cd)
b.Rotation=d[3]
end
cont.Rotation=rot
elseif kind=="dot" then
if sz>0.05 then
local d=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(C,C),Size=UDim2.fromOffset(sz,sz),BackgroundColor3=col,BorderSizePixel=0},cont)
RC(d,999)
d.BackgroundTransparency=trans
cont.Rotation=rot
end
end
table.insert(extraFrames,{parent=cont,comp=comp})
end
end

local spinAngle=0
local function updateCrosshair(dt)
if not S.enabled or not inCombat()then
holder.Visible=false
extraHolder.Visible=false
trailRoot.Visible=false
restoreVanilla()
return
end
hideVanilla()
holder.Visible=true
extraHolder.Visible=true
if S.spin or S.spinTrail then
spinAngle=(spinAngle+(dt or 0)*S.spinSpeed)%360
end
holder.Rotation=S.spin and spinAngle or 0
local trans=1-math.clamp(S.opacity/100,0,1)
local rb=Color3.fromHSV((tick()*.35)%1,.85,1)
local rbOn=S.rainbowCrosshair
local cc=rbOn and rb or S.cColor
local xc=rbOn and rb or S.xColor
local sc=rbOn and rb or S.sColor
local rcol=rbOn and rb or S.ringColor

cHolder.Rotation=S.cRot
xHolder.Rotation=45+S.xRot
sHolder.Rotation=S.sRot
layoutBars(cb,S.cLen,S.cThick,S.cGap,cc,trans,{up=S.up,down=S.down,left=S.left,right=S.right},C)
layoutBars(xb,S.xLen,S.xThick,S.xGap,xc,trans,{up=S.ur,right=S.dr,down=S.dl,left=S.ul},C)
layoutSlash(sb,S.sLen,S.sThick,S.sGap,sc,trans,C,{ur=S.sur,ul=S.sul,dr=S.sdr,dl=S.sdl})

local ds=math.max(math.abs(S.cThick),2)+1
dotFrame.Visible=S.dot and math.abs(S.cThick)>0.05
dotFrame.Size=UDim2.fromOffset(math.max(ds,0.01),math.max(ds,0.01))
dotFrame.BackgroundColor3=cc
dotFrame.BackgroundTransparency=trans

local rs,rt=math.abs(S.ringSize),math.abs(S.ringThick)
local cr=S.ringSquare and UDim.new(0,0)or UDim.new(1,0)
local ringVis=S.ring and rs>0.05 and rt>0.05
ringFrame.Visible=ringVis
ringOut.Visible=ringVis and S.outline
ringIn.Visible=ringVis and S.outline
ringFrame.Size=UDim2.fromOffset(math.max(rs,0.01),math.max(rs,0.01))
ringOut.Size=UDim2.fromOffset(math.max(rs+rt*2,0.01),math.max(rs+rt*2,0.01))
ringIn.Size=UDim2.fromOffset(math.max(rs-2.4,0.01),math.max(rs-2.4,0.01))
for _,f in ipairs({ringFrame,ringOut,ringIn})do f.Rotation=S.ringRot end
ringCorner.CornerRadius=cr
ringOutC.CornerRadius=cr
ringInC.CornerRadius=cr
ringStroke.Thickness=rt
ringStroke.Color=rcol
ringStroke.Transparency=trans

for _,stk in ipairs(outlines)do
stk.Enabled=S.outline
stk.Transparency=trans
end

renderExtraComponents(trans,rbOn,rb)

local trailOn=S.spinTrail and math.abs(S.spinSpeed)>0.01
trailRoot.Visible=trailOn
if trailOn then
local cnt=math.clamp(math.floor(S.spinTrailCount),1,20)
local baseOp=math.clamp(S.spinTrailOpacity/100,0,1)*(1-trans)
local delay=math.max(4,360/math.max(cnt,1)*0.3)
local col=rbOn and rb or cc
local colX=rbOn and rb or xc
local colS=rbOn and rb or sc
local rsz=math.abs(S.ringSize)
local rth=math.abs(S.ringThick)
local ringVisT=S.ring and rsz>0.05 and rth>0.05
for i=1,20 do
local g=trailGhosts[i]
if i<=cnt then
g.root.Visible=true
g.root.Rotation=spinAngle-i*delay
local alpha=baseOp*(1-(i-1)/math.max(cnt,1))
local bt=math.clamp(1-alpha,0,1)
g.cSub.Rotation=S.cRot
g.xSub.Rotation=45+S.xRot
g.sSub.Rotation=S.sRot
layoutBars(g.cBars,S.cLen,S.cThick,S.cGap,col,bt,{up=S.up,down=S.down,left=S.left,right=S.right},C)
layoutBars(g.xBars,S.xLen,S.xThick,S.xGap,colX,bt,{up=S.ur,right=S.dr,down=S.dl,left=S.ul},C)
layoutSlash(g.sBars,S.sLen,S.sThick,S.sGap,colS,bt,C,{ur=S.sur,ul=S.sul,dr=S.sdr,dl=S.sdl})
if ringVisT then
g.ring.Visible=true
g.ring.Size=UDim2.fromOffset(rsz,rsz)
g.ring.Rotation=S.ringRot
g.ringCorner.CornerRadius=S.ringSquare and UDim.new(0,0)or UDim.new(1,0)
g.ringStroke.Thickness=rth
g.ringStroke.Color=rbOn and rb or rcol
g.ringStroke.Transparency=bt
else
g.ring.Visible=false
end
else
g.root.Visible=false
end
end
else
for i=1,20 do trailGhosts[i].root.Visible=false end
end
end

gui=N("ScreenGui",{Name="CompetitorCrosshairPanel",ResetOnSpawn=false,IgnoreGuiInset=true,DisplayOrder=2147483647})
if not pcall(function()gui.Parent=CoreGui end)then gui.Parent=PlayerGui end

local main=N("Frame",{Size=UDim2.fromOffset(270,200),Position=UDim2.fromOffset(30,60),BackgroundColor3=BG,BorderSizePixel=0,Active=true},gui)
RC(main,10)
local rainbowTargets={}
local function regRainbow(stroke,tr)table.insert(rainbowTargets,{stroke,tr or .5})end
regRainbow(STR(main,GR,1.2,.35),.35)

local titleBar=N("Frame",{Size=UDim2.new(1,0,0,26),BackgroundColor3=Color3.fromRGB(28,28,28),BorderSizePixel=0,Active=true},main)
RC(titleBar,10)
N("TextLabel",{Size=UDim2.new(1,-36,1,0),Position=UDim2.fromOffset(12,0),BackgroundTransparency=1,Text="競爭者準心",TextColor3=W,TextSize=12,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left},titleBar)
local closeBtn=N("TextButton",{Size=UDim2.fromOffset(22,18),Position=UDim2.new(1,-26,.5,-9),BackgroundColor3=ELc,Text="X",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0},titleBar)
RC(closeBtn,4)
STR(closeBtn)

local topBar=N("Frame",{Size=UDim2.new(1,-8,0,26),Position=UDim2.fromOffset(4,30),BackgroundColor3=Color3.fromRGB(26,26,26),BorderSizePixel=0},main)
RC(topBar,6)
STR(topBar,GR,1,.5)

local topScroll=N("ScrollingFrame",{Size=UDim2.new(1,0,1,0),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=2,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.X,ScrollingDirection=Enum.ScrollingDirection.X},topBar)
N("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,Padding=UDim.new(0,3),SortOrder=Enum.SortOrder.LayoutOrder,VerticalAlignment=Enum.VerticalAlignment.Center},topScroll)
N("UIPadding",{PaddingLeft=UDim.new(0,4),PaddingRight=UDim.new(0,4),PaddingTop=UDim.new(0,3),PaddingBottom=UDim.new(0,3)},topScroll)

local function topBtn(text,order,width)
local b=N("TextButton",{Size=UDim2.fromOffset(width or 60,18),BackgroundColor3=ELc,Text=text,TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,LayoutOrder=order},topScroll)
RC(b,4)
STR(b,GR,1,.5)
return b
end

local presetSelectBtn=topBtn("▽ 預設",1,110)
local saveAsBtn=topBtn("創建",2,50)
local overwriteBtn=topBtn("覆蓋",3,50)
local liveMonitorBtn=topBtn("實時更新：開",4,100)
local limitBtn=topBtn("上下限",5,55)
local resetBtn=topBtn("重置預設",6,80)

local function setBtnState(b,active)
if active then
b.BackgroundColor3=W
b.TextColor3=BK
else
b.BackgroundColor3=ELc
b.TextColor3=W
end
end

local function refreshPresetBtn()
presetSelectBtn.Text="▽ "..currentPresetName
end

local function openPresetList()
local old=gui:FindFirstChild("PresetListPopup")
if old then old:Destroy() return end
local listFrame=N("Frame",{Name="PresetListPopup",Size=UDim2.fromOffset(220,200),Position=UDim2.fromOffset(main.AbsolutePosition.X,main.AbsolutePosition.Y+62),BackgroundColor3=Color3.fromRGB(22,22,22),BorderSizePixel=0,Active=true,ZIndex=50},gui)
RC(listFrame,8)
STR(listFrame,GR,1.2,.3)
N("TextLabel",{Size=UDim2.new(1,-34,0,22),Position=UDim2.fromOffset(10,4),BackgroundTransparency=1,Text="選擇設置",TextColor3=W,TextSize=12,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=51},listFrame)
local closeList=N("TextButton",{Size=UDim2.fromOffset(22,18),Position=UDim2.new(1,-26,0,4),BackgroundColor3=ELc,Text="X",TextColor3=W,TextSize=10,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=51},listFrame)
RC(closeList,4)
tap(closeList,function()listFrame:Destroy()end)
local scrollList=N("ScrollingFrame",{Size=UDim2.new(1,-8,1,-32),Position=UDim2.fromOffset(4,28),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ZIndex=51},listFrame)
N("UIListLayout",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder},scrollList)

for _,name in ipairs(PresetStore.order)do
local row=N("Frame",{Size=UDim2.new(1,-4,0,22),BackgroundTransparency=1,LayoutOrder=1,ZIndex=52},scrollList)
local selBtn=N("TextButton",{Size=UDim2.new(1,-22,1,0),BackgroundColor3=name==currentPresetName and W or ELc,Text=name,TextColor3=name==currentPresetName and BK or W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=53},row)
RC(selBtn,4)
STR(selBtn,GR,1,.5)
tap(selBtn,function()
currentPresetName=name
applyStateToS(PresetStore.list[name])
refreshPresetBtn()
savePresetFile()
listFrame:Destroy()
end)
local delBtn=N("TextButton",{Size=UDim2.fromOffset(20,20),Position=UDim2.new(1,-22,.5,-10),BackgroundColor3=ELc,Text="×",TextColor3=W,TextSize=12,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=54},row)
RC(delBtn,4)
STR(delBtn,GR,1,.5)
tap(delBtn,function()
if PresetStore.list[name]then
PresetStore.list[name]=nil
for i,n in ipairs(PresetStore.order)do
if n==name then table.remove(PresetStore.order,i)break end
end
if currentPresetName==name then currentPresetName="預設"end
refreshPresetBtn()
savePresetFile()
listFrame:Destroy()
end
end)
end
end

tap(presetSelectBtn,openPresetList)

local function openNameDialog(title,callback)
local old=gui:FindFirstChild("NameDialogPopup")
if old then old:Destroy()end
local dialog=N("Frame",{Name="NameDialogPopup",Size=UDim2.fromOffset(220,120),Position=UDim2.fromOffset(main.AbsolutePosition.X+50,main.AbsolutePosition.Y+120),BackgroundColor3=Color3.fromRGB(22,22,22),BorderSizePixel=0,Active=true,ZIndex=80},gui)
RC(dialog,10)
STR(dialog,GR,1.2,.3)
N("TextLabel",{Size=UDim2.new(1,-20,0,22),Position=UDim2.fromOffset(10,6),BackgroundTransparency=1,Text=title,TextColor3=W,TextSize=12,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=81},dialog)
local input=N("TextBox",{Size=UDim2.new(1,-20,0,22),Position=UDim2.fromOffset(10,32),BackgroundColor3=ELc,TextColor3=W,TextSize=12,PlaceholderText="設定名稱",ClearTextOnFocus=false,BorderSizePixel=0,ZIndex=81},dialog)
RC(input,4)
STR(input,GR,1,.5)
local ok=N("TextButton",{Size=UDim2.fromOffset(90,22),Position=UDim2.fromOffset(10,70),BackgroundColor3=ELc,Text="確認",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=81},dialog)
RC(ok,4)
STR(ok,GR,1,.5)
local cancel=N("TextButton",{Size=UDim2.fromOffset(90,22),Position=UDim2.fromOffset(120,70),BackgroundColor3=ELc,Text="取消",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=81},dialog)
RC(cancel,4)
STR(cancel,GR,1,.5)
tap(cancel,function()dialog:Destroy()end)
tap(ok,function()
local name=input.Text:gsub("^%s+",""):gsub("%s+$","")
if name==""then return end
callback(name)
dialog:Destroy()
end)
input:CaptureFocus()
end

tap(saveAsBtn,function()
openNameDialog("創建設置",function(name)
if not PresetStore.list[name]then table.insert(PresetStore.order,name)end
PresetStore.list[name]=deserializeState(serializeState(S))
currentPresetName=name
refreshPresetBtn()
savePresetFile()
end)
end)

tap(overwriteBtn,function()
if not PresetStore.list[currentPresetName]then table.insert(PresetStore.order,currentPresetName)end
PresetStore.list[currentPresetName]=deserializeState(serializeState(S))
savePresetFile()
end)

local function refreshLiveMonitorBtn()
liveMonitorBtn.Text="實時更新："..(liveAutoApply and "開" or "關")
setBtnState(liveMonitorBtn,liveAutoApply)
end
tap(liveMonitorBtn,function()
liveAutoApply=not liveAutoApply
refreshLiveMonitorBtn()
end)

tap(resetBtn,function()
for k,v in pairs(DEFAULTS)do
if type(v)=="table"then
local nt={}
for i,item in ipairs(v)do nt[i]=item end
S[k]=nt
else
S[k]=v
end
end
for _,fn in ipairs(refreshAllFns)do pcall(fn)end
rebuildExtraUI()
syncCurrentPreset()
end)

tap(limitBtn,function()
local old=gui:FindFirstChild("LimitPopup")
if old then old:Destroy() return end
local pop=N("Frame",{Name="LimitPopup",Size=UDim2.fromOffset(230,170),Position=UDim2.fromOffset(main.AbsolutePosition.X+50,main.AbsolutePosition.Y+120),BackgroundColor3=Color3.fromRGB(22,22,22),BorderSizePixel=0,Active=true,ZIndex=82},gui)
RC(pop,10)
STR(pop,GR,1.2,.3)
N("TextLabel",{Size=UDim2.new(1,-20,0,22),Position=UDim2.fromOffset(10,6),BackgroundTransparency=1,Text="上下限設定",TextColor3=W,TextSize=12,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=83},pop)
N("TextLabel",{Size=UDim2.fromOffset(50,20),Position=UDim2.fromOffset(10,36),BackgroundTransparency=1,Text="下限",TextColor3=GR,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=83},pop)
local minBox=N("TextBox",{Size=UDim2.fromOffset(130,22),Position=UDim2.fromOffset(70,34),BackgroundColor3=ELc,TextColor3=W,TextSize=11,ClearTextOnFocus=false,Font=Enum.Font.GothamBold,BorderSizePixel=0,Text=tostring(LIMITS.min),ZIndex=83},pop)
RC(minBox,4)
STR(minBox,GR,1,.5)
N("TextLabel",{Size=UDim2.fromOffset(50,20),Position=UDim2.fromOffset(10,66),BackgroundTransparency=1,Text="上限",TextColor3=GR,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=83},pop)
local maxBox=N("TextBox",{Size=UDim2.fromOffset(130,22),Position=UDim2.fromOffset(70,64),BackgroundColor3=ELc,TextColor3=W,TextSize=11,ClearTextOnFocus=false,Font=Enum.Font.GothamBold,BorderSizePixel=0,Text=tostring(LIMITS.max),ZIndex=83},pop)
RC(maxBox,4)
STR(maxBox,GR,1,.5)
local statusLbl=N("TextLabel",{Size=UDim2.new(1,-20,0,16),Position=UDim2.fromOffset(10,92),BackgroundTransparency=1,Text="",TextColor3=W,TextSize=10,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left,ZIndex=83},pop)
local applyBtn=N("TextButton",{Size=UDim2.fromOffset(95,22),Position=UDim2.fromOffset(10,114),BackgroundColor3=ELc,Text="套用",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=83},pop)
RC(applyBtn,4)
STR(applyBtn,GR,1,.5)
local closeBtn2=N("TextButton",{Size=UDim2.fromOffset(95,22),Position=UDim2.fromOffset(120,114),BackgroundColor3=ELc,Text="取消",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=83},pop)
RC(closeBtn2,4)
STR(closeBtn2,GR,1,.5)
closeBtn2.MouseButton1Click:Connect(function()pop:Destroy()end)
applyBtn.MouseButton1Click:Connect(function()
local mn=tonumber((minBox.Text:gsub("[^%-%d%.]","")))
local mx=tonumber((maxBox.Text:gsub("[^%-%d%.]","")))
if not mn or not mx then statusLbl.Text="請輸入有效數字" return end
if mn==mx then statusLbl.Text="下限不能等於上限" return end
if mn>mx then mn,mx=mx,mn end
LIMITS.min=mn
LIMITS.max=mx
for _,fn in ipairs(refreshAllFns)do pcall(fn)end
savePresetFile()
pop:Destroy()
end)
end)

scroll=N("ScrollingFrame",{Size=UDim2.new(1,-8,1,-66),Position=UDim2.fromOffset(4,62),BackgroundTransparency=1,BorderSizePixel=0,ScrollBarThickness=3,CanvasSize=UDim2.new(),AutomaticCanvasSize=Enum.AutomaticSize.Y,ScrollingDirection=Enum.ScrollingDirection.Y},main)
N("UIListLayout",{Padding=UDim.new(0,5),SortOrder=Enum.SortOrder.LayoutOrder},scroll)
N("UIPadding",{PaddingTop=UDim.new(0,3),PaddingBottom=UDim.new(0,6),PaddingLeft=UDim.new(0,4),PaddingRight=UDim.new(0,4)},scroll)
scroll.InputBegan:Connect(function(i)
if not isPress(i)then return end
task.defer(function()
if not Lock then Lock,LockFn,LockEnd=i,nil,nil end
end)
end)

local order=0
local function nextOrder()order+=1 return order end

local function makeSection(text)
N("TextLabel",{Size=UDim2.new(1,0,0,16),BackgroundTransparency=1,Text="── "..text.." ──",TextColor3=GR,TextSize=11,Font=Enum.Font.GothamBold,LayoutOrder=nextOrder()},scroll)
end

local function makeCheckRow(text,key,onToggle)
local row=N("Frame",{Size=UDim2.new(1,0,0,22),BackgroundTransparency=1,LayoutOrder=nextOrder()},scroll)
local box=N("TextButton",{Size=UDim2.fromOffset(16,16),Position=UDim2.new(0,2,.5,-8),BackgroundColor3=ELc,Text="",TextColor3=BK,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0},row)
RC(box,4)
local st=STR(box)
N("TextLabel",{Size=UDim2.new(1,-26,1,0),Position=UDim2.fromOffset(24,0),BackgroundTransparency=1,Text=text,TextColor3=W,TextSize=11,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},row)
local function refresh()
box.BackgroundColor3=S[key]and W or ELc
box.Text=S[key]and"✓"or""
box.TextColor3=BK
st.Color=S[key]and W or GR
end
refresh()
table.insert(refreshAllFns,refresh)
tap(box,function()
S[key]=not S[key]
refresh()
if onToggle then onToggle(S[key]) end
syncCurrentPreset()
end)
end

local function makeMiniRow()
local r=N("Frame",{Size=UDim2.new(1,0,0,21),BackgroundTransparency=1,LayoutOrder=nextOrder()},scroll)
N("UIListLayout",{FillDirection=Enum.FillDirection.Horizontal,Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder},r)
return r
end

local function makeMiniToggle(parent,text,key)
local b=N("TextButton",{Size=UDim2.fromOffset(46,21),Text=text,TextSize=10,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,BackgroundColor3=ELc},parent)
RC(b,4)
local st=STR(b,GR,1,.5)
local function refresh()
b.BackgroundColor3=S[key]and W or ELc
b.TextColor3=S[key]and BK or W
st.Color=S[key]and W or GR
end
refresh()
table.insert(refreshAllFns,refresh)
tap(b,function()S[key]=not S[key]refresh()syncCurrentPreset()end)
end

local function makeSlider(text,step,suffix,key)
local row=N("Frame",{Size=UDim2.new(1,0,0,30),BackgroundTransparency=1,LayoutOrder=nextOrder()},scroll)
N("TextLabel",{Size=UDim2.new(1,-54,0,12),BackgroundTransparency=1,Text=text,TextColor3=W,TextSize=10,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},row)
local vb=N("TextBox",{Size=UDim2.fromOffset(50,15),Position=UDim2.new(1,-50,0,0),BackgroundColor3=ELc,TextColor3=W,TextSize=10,ClearTextOnFocus=true,Font=Enum.Font.GothamBold,BorderSizePixel=0},row)
RC(vb,4)
STR(vb,GR,1,.5)
local tr=N("Frame",{Size=UDim2.new(1,-4,0,5),Position=UDim2.fromOffset(2,19),BackgroundColor3=ELc,BorderSizePixel=0},row)
RC(tr,3)
STR(tr,GR,1,.6)
local fl=N("Frame",{Size=UDim2.new(0,0,1,0),BackgroundColor3=W,BorderSizePixel=0},tr)
RC(fl,3)
local kn=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(10,10),BackgroundColor3=W,BorderSizePixel=0},tr)
RC(kn,5)
STR(kn,BK,1,.3)

local function show(v)
local mn,mx=LIMITS.min,LIMITS.max
local span=math.max(mx-mn,0.001)
local posVal=math.clamp(v,mn,mx)
local r=math.clamp((posVal-mn)/span,0,1)
fl.Size=UDim2.new(r,0,1,0)
kn.Position=UDim2.new(r,0,.5,0)
vb.Text=tostring(v)..suffix
end
local function set(v)
local mn,mx=LIMITS.min,LIMITS.max
local span=mx-mn
if span<=0 then span=0.001 end
v=math.clamp(math.floor((v-mn)/step+.5)*step+mn,mn,mx)
S[key]=v
show(v)
end

show(S[key])
table.insert(refreshAllFns,function()show(S[key])end)

vb.FocusLost:Connect(function()
local num=tonumber((vb.Text:gsub("[^%-%d%.]","")))
if num then set(num)syncCurrentPreset()else show(S[key])end
end)

local function fromX(x)
local mn,mx=LIMITS.min,LIMITS.max
set(mn+(mx-mn)*math.clamp((x-tr.AbsolutePosition.X)/math.max(tr.AbsoluteSize.X,1),0,1))
end
tr.InputBegan:Connect(function(i)
if not isPress(i)then return end
if acquire(i,function(j)fromX(j.Position.X)syncCurrentPreset()end)then fromX(i.Position.X)syncCurrentPreset()end
end)
end

local swatches={}
local function openColorPicker(key,onChange)
local old=gui:FindFirstChild("ColorPickerPopup")
if old then old:Destroy()end
local vs=Workspace.CurrentCamera.ViewportSize
local px=main.AbsolutePosition.X+main.AbsoluteSize.X+6
if px+200>vs.X then px=math.max(0,main.AbsolutePosition.X-206)end
local py=math.clamp(main.AbsolutePosition.Y,0,math.max(0,vs.Y-200))
local pop=N("Frame",{Name="ColorPickerPopup",Size=UDim2.fromOffset(190,190),Position=UDim2.fromOffset(px,py),BackgroundColor3=BK,BorderSizePixel=0,Active=true},gui)
RC(pop,10)
STR(pop,GR,1.2,.3)
local xBtn=N("TextButton",{Size=UDim2.fromOffset(20,18),Position=UDim2.new(1,-24,0,5),BackgroundColor3=ELc,Text="X",TextColor3=W,TextSize=10,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=10},pop)
RC(xBtn,4)
STR(xBtn,GR,1,.5)
tap(xBtn,function()pop:Destroy()end)

local initColor=(key and S[key])or W
local h,s,v=initColor:ToHSV()
local R=70
local area=N("Frame",{Size=UDim2.fromOffset(R*2,R*2),Position=UDim2.fromOffset(10,24),BackgroundTransparency=1},pop)
local gB=area
local ringCount=120
local rm=R-7
local rw=2*math.pi*rm/ringCount*1.5
for i=0,ringCount-1 do
local a=(i/ringCount)*math.pi*2
N("Frame",{AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromOffset(R+math.cos(a)*rm,R+math.sin(a)*rm),Size=UDim2.fromOffset(14,rw),BackgroundColor3=Color3.fromHSV(i/ringCount,1,1),BorderSizePixel=0,Rotation=math.deg(a)},gB)
end
local ringKnob=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(8,18),BackgroundColor3=W,BorderSizePixel=0,ZIndex=3},gB)
RC(ringKnob,3)
STR(ringKnob,Color3.fromRGB(60,60,60),1.2,0)
local SQ=80
local sq=N("Frame",{Position=UDim2.fromOffset(R-SQ/2,R-SQ/2),Size=UDim2.fromOffset(SQ,SQ),BackgroundColor3=Color3.fromHSV(h,1,1),BorderSizePixel=0},gB)
local wh=N("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=W,BorderSizePixel=0},sq)
N("UIGradient",{Rotation=0,Transparency=NumberSequence.new(0,1)},wh)
local bl=N("Frame",{Size=UDim2.fromScale(1,1),BackgroundColor3=BK,BorderSizePixel=0},sq)
N("UIGradient",{Rotation=90,Transparency=NumberSequence.new(1,0)},bl)
local svDot=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(10,10),BackgroundTransparency=1,ZIndex=3},sq)
RC(svDot,5)
N("UIStroke",{Color=W,Thickness=1.6},svDot)
N("UIStroke",{Color=BK,Thickness=.6},svDot)
local function refresh()
local ang=h*math.pi*2
ringKnob.Position=UDim2.fromOffset(R+math.cos(ang)*rm,R+math.sin(ang)*rm)
ringKnob.Rotation=math.deg(ang)
sq.BackgroundColor3=Color3.fromHSV(h,1,1)
svDot.Position=UDim2.fromOffset(s*SQ,(1-v)*SQ)
end
local function apply()
local c=Color3.fromHSV(h,s,v)
if key then
S[key]=c
if swatches[key]then swatches[key].BackgroundColor3=c end
end
if onChange then onChange(c) end
syncCurrentPreset()
end
local function handle(m,j)
local rx=j.Position.X-area.AbsolutePosition.X-R
local ry=j.Position.Y-area.AbsolutePosition.Y-R
if m=="hue"then
local a=math.atan2(ry,rx)
if a<0 then a+=math.pi*2 end
h=a/(math.pi*2)
elseif m=="sv"then
s=math.clamp((rx+SQ/2)/SQ,0,1)
v=1-math.clamp((ry+SQ/2)/SQ,0,1)
end
refresh()
apply()
end
local areaHit=N("TextButton",{Size=UDim2.fromScale(1,1),BackgroundTransparency=1,Text="",AutoButtonColor=false,ZIndex=6},area)
areaHit.InputBegan:Connect(function(i)
if not isPress(i)then return end
local rx=i.Position.X-area.AbsolutePosition.X-R
local ry=i.Position.Y-area.AbsolutePosition.Y-R
local d=math.sqrt(rx*rx+ry*ry)
local m
if d>=R-16 and d<=R+2 then m="hue"
elseif math.abs(rx)<=SQ/2+2 and math.abs(ry)<=SQ/2+2 then m="sv"end
if m and acquire(i,function(j)handle(m,j)end)then handle(m,i)end
end)
refresh()
end

local function makeColorButton(text,key)
local b=N("TextButton",{Size=UDim2.new(1,0,0,24),BackgroundColor3=ELc,Text=text,TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,LayoutOrder=nextOrder()},scroll)
RC(b,4)
regRainbow(STR(b,GR,1,.5),.5)
local sw=N("Frame",{Size=UDim2.fromOffset(14,14),Position=UDim2.fromOffset(6,5),BackgroundColor3=S[key],BorderSizePixel=0},b)
RC(sw,3)
STR(sw,W,1,.2)
swatches[key]=sw
table.insert(refreshAllFns,function()sw.BackgroundColor3=S[key]end)
tap(b,function()openColorPicker(key)end)
end

local function makeRingShapeButton()
local b=N("TextButton",{Size=UDim2.new(1,0,0,24),BackgroundColor3=ELc,TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,LayoutOrder=nextOrder()},scroll)
RC(b,4)
regRainbow(STR(b,GR,1,.5),.5)
local function refresh()b.Text=S.ringSquare and"形狀：正方形"or"形狀：圓圈"end
refresh()
table.insert(refreshAllFns,refresh)
tap(b,function()S.ringSquare=not S.ringSquare refresh()syncCurrentPreset()end)
end

local function makeDynSlider(parent,text,step,suffix,getter,setter)
local row=N("Frame",{Size=UDim2.new(1,0,0,28),BackgroundTransparency=1,LayoutOrder=nextOrder()},parent)
N("TextLabel",{Size=UDim2.new(1,-54,0,12),BackgroundTransparency=1,Text=text,TextColor3=W,TextSize=10,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left},row)
local vb=N("TextBox",{Size=UDim2.fromOffset(50,15),Position=UDim2.new(1,-50,0,0),BackgroundColor3=ELc,TextColor3=W,TextSize=10,ClearTextOnFocus=true,Font=Enum.Font.GothamBold,BorderSizePixel=0},row)
RC(vb,4)
STR(vb,GR,1,.5)
local tr=N("Frame",{Size=UDim2.new(1,-4,0,5),Position=UDim2.fromOffset(2,17),BackgroundColor3=ELc,BorderSizePixel=0},row)
RC(tr,3)
STR(tr,GR,1,.6)
local fl=N("Frame",{Size=UDim2.new(0,0,1,0),BackgroundColor3=W,BorderSizePixel=0},tr)
RC(fl,3)
local kn=N("Frame",{AnchorPoint=Vector2.new(.5,.5),Size=UDim2.fromOffset(10,10),BackgroundColor3=W,BorderSizePixel=0},tr)
RC(kn,5)
STR(kn,BK,1,.3)

local function show(v)
local mn,mx=LIMITS.min,LIMITS.max
local span=math.max(mx-mn,0.001)
local posVal=math.clamp(v,mn,mx)
local r=math.clamp((posVal-mn)/span,0,1)
fl.Size=UDim2.new(r,0,1,0)
kn.Position=UDim2.new(r,0,.5,0)
vb.Text=tostring(v)..suffix
end
local function set(v)
local mn,mx=LIMITS.min,LIMITS.max
local span=mx-mn
if span<=0 then span=0.001 end
v=math.clamp(math.floor((v-mn)/step+.5)*step+mn,mn,mx)
setter(v)
show(v)
end
show(getter())
vb.FocusLost:Connect(function()
local num=tonumber((vb.Text:gsub("[^%-%d%.]","")))
if num then set(num)syncCurrentPreset()else show(getter())end
end)
local function fromX(x)
local mn,mx=LIMITS.min,LIMITS.max
set(mn+(mx-mn)*math.clamp((x-tr.AbsolutePosition.X)/math.max(tr.AbsoluteSize.X,1),0,1))
end
tr.InputBegan:Connect(function(i)
if not isPress(i)then return end
if acquire(i,function(j)fromX(j.Position.X)syncCurrentPreset()end)then fromX(i.Position.X)syncCurrentPreset()end
end)
return {show=function()show(getter())end}
end

local extraListRef=N("Frame",{Size=UDim2.new(1,0,0,0),BackgroundTransparency=1,LayoutOrder=9999,AutomaticSize=Enum.AutomaticSize.Y},scroll)
N("UIListLayout",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder},extraListRef)

rebuildExtraUI=function()
for _,c in ipairs(extraListRef:GetChildren())do
if not c:IsA("UIListLayout") then c:Destroy() end
end
for idx,comp in ipairs(S.extraComponents)do
local hdr=N("Frame",{Size=UDim2.new(1,0,0,22),BackgroundTransparency=1,LayoutOrder=nextOrder()},extraListRef)
N("TextLabel",{Size=UDim2.new(1,-26,1,0),BackgroundTransparency=1,Text="部件 "..idx.."："..tostring(comp.kind),TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,TextXAlignment=Enum.TextXAlignment.Left},hdr)
local delBtn=N("TextButton",{Size=UDim2.fromOffset(22,18),Position=UDim2.new(1,-24,.5,-9),BackgroundColor3=ELc,Text="X",TextColor3=W,TextSize=10,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0},hdr)
RC(delBtn,4)
STR(delBtn,GR,1,.5)
tap(delBtn,function()
table.remove(S.extraComponents,idx)
rebuildExtraUI()
syncCurrentPreset()
end)
local kind=comp.kind or "circle"
if kind~="dot" then
makeDynSlider(extraListRef,"大小",1,"px",function()return comp.size or 30 end,function(v)comp.size=v end)
makeDynSlider(extraListRef,"粗細",1,"px",function()return comp.thick or 2 end,function(v)comp.thick=v end)
if kind=="cross" or kind=="slash" then
makeDynSlider(extraListRef,"間隔",1,"px",function()return comp.gap or 0 end,function(v)comp.gap=v end)
end
else
makeDynSlider(extraListRef,"大小",1,"px",function()return comp.size or 10 end,function(v)comp.size=v end)
end
makeDynSlider(extraListRef,"旋轉角度",1,"°",function()return comp.rot or 0 end,function(v)comp.rot=v end)
local cbBtn=N("TextButton",{Size=UDim2.new(1,0,0,22),BackgroundColor3=ELc,Text="顏色",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,LayoutOrder=nextOrder()},extraListRef)
RC(cbBtn,4)
STR(cbBtn,GR,1,.5)
local sw=N("Frame",{Size=UDim2.fromOffset(14,14),Position=UDim2.fromOffset(6,4),BackgroundColor3=comp.color or W,BorderSizePixel=0},cbBtn)
RC(sw,3)
STR(sw,W,1,.2)
tap(cbBtn,function()
openColorPicker(nil,function(c)
comp.color=c
sw.BackgroundColor3=c
end)
end)
end
end

makeCheckRow("啟用準心","enabled")

makeSection("部件開關")
local r1=makeMiniRow()
makeMiniToggle(r1,"上","up")
makeMiniToggle(r1,"下","down")
makeMiniToggle(r1,"左","left")
makeMiniToggle(r1,"右","right")
local r2=makeMiniRow()
makeMiniToggle(r2,"右上","ur")
makeMiniToggle(r2,"左上","ul")
makeMiniToggle(r2,"右下","dr")
makeMiniToggle(r2,"左下","dl")
local r3=makeMiniRow()
makeMiniToggle(r3,"＼右上","sur")
makeMiniToggle(r3,"＼左上","sul")
makeMiniToggle(r3,"＼右下","sdr")
makeMiniToggle(r3,"＼左下","sdl")
local r4=makeMiniRow()
makeMiniToggle(r4,"中心","dot")
makeMiniToggle(r4,"外框","outline")
makeMiniToggle(r4,"圓圈","ring")

makeSection("旋轉")
makeCheckRow("旋轉準心","spin")
makeSlider("旋轉速度",5,"°/s","spinSpeed")
makeCheckRow("旋轉拖尾","spinTrail",function(v)
if v then
if not S.spin then
S.spin=true
end
if math.abs(S.spinSpeed)<1 then
S.spinSpeed=90
end
for _,fn in ipairs(refreshAllFns)do pcall(fn)end
end
end)
makeSlider("拖尾數量",1,"","spinTrailCount")
makeSlider("拖尾透明度",1,"%","spinTrailOpacity")

makeSection("圓圈")
makeRingShapeButton()
makeSlider("大小",1,"px","ringSize")
makeSlider("粗細",1,"px","ringThick")
makeSlider("旋轉角度",1,"°","ringRot")
makeColorButton("圓圈顏色","ringColor")

makeSection("經典十字")
makeSlider("長度",1,"px","cLen")
makeSlider("粗細",1,"px","cThick")
makeSlider("間隔",1,"px","cGap")
makeSlider("旋轉角度",1,"°","cRot")
makeColorButton("經典十字顏色","cColor")

makeSection("十字X")
makeSlider("長度",1,"px","xLen")
makeSlider("粗細",1,"px","xThick")
makeSlider("間隔",1,"px","xGap")
makeSlider("旋轉角度",1,"°","xRot")
makeColorButton("十字X顏色","xColor")

makeSection("斜線＼")
makeSlider("長度",1,"px","sLen")
makeSlider("粗細",1,"px","sThick")
makeSlider("間隔",1,"px","sGap")
makeSlider("旋轉角度",1,"°","sRot")
makeColorButton("斜線＼顏色","sColor")

makeSection("全域")
makeSlider("不透明度",1,"%","opacity")
makeCheckRow("準心彩虹色","rainbowCrosshair")
makeCheckRow("按鈕彩虹色","rainbowButtons")

makeSection("自訂部件")
local addBtn=N("TextButton",{Size=UDim2.new(1,0,0,26),BackgroundColor3=ELc,Text="＋ 新增部件",TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,LayoutOrder=nextOrder()},scroll)
RC(addBtn,4)
STR(addBtn,GR,1,.5)
tap(addBtn,function()
local old=gui:FindFirstChild("AddCompPopup")
if old then old:Destroy() return end
local pop=N("Frame",{Name="AddCompPopup",Size=UDim2.fromOffset(140,140),Position=UDim2.fromOffset(main.AbsolutePosition.X+60,main.AbsolutePosition.Y+120),BackgroundColor3=Color3.fromRGB(22,22,22),BorderSizePixel=0,Active=true,ZIndex=82},gui)
RC(pop,8)
STR(pop,GR,1.2,.3)
local kinds={{"circle","圓圈"},{"cross","十字"},{"slash","斜線"},{"dot","點"}}
for i,kd in ipairs(kinds)do
local b=N("TextButton",{Size=UDim2.new(1,-8,0,26),Position=UDim2.fromOffset(4,4+(i-1)*30),BackgroundColor3=ELc,Text=kd[2],TextColor3=W,TextSize=11,Font=Enum.Font.GothamBold,AutoButtonColor=false,BorderSizePixel=0,ZIndex=83},pop)
RC(b,4)
STR(b,GR,1,.5)
tap(b,function()
local comp={kind=kd[1],size=30,thick=2,gap=6,rot=0,color=W}
if kd[1]=="dot" then comp.size=8 end
table.insert(S.extraComponents,comp)
pop:Destroy()
rebuildExtraUI()
syncCurrentPreset()
end)
end
end)
rebuildExtraUI()

RunService.RenderStepped:Connect(function(dt)
if Lock and(Lock.UserInputState==Enum.UserInputState.End or Lock.UserInputState==Enum.UserInputState.Cancel)then
releaseLock()
end
local t=tick()*.35
for i,d in ipairs(rainbowTargets)do
local st=d[1]
if st.Parent then
if S.rainbowButtons then
st.Color=Color3.fromHSV((t+i*.07)%1,.75,1)
st.Transparency=0
else
st.Color=GR
st.Transparency=d[2]
end
end
end
updateCrosshair(dt)
end)

local function cleanupAll()
S.enabled=false
restoreVanilla()
pcall(function()overlayGui:Destroy()end)
pcall(function()gui:Destroy()end)
end
tap(closeBtn,cleanupAll)

local dragStart,startPos
titleBar.InputBegan:Connect(function(i)
if not isPress(i)then return end
local s0,p0=i.Position,main.Position
if acquire(i,function(j)
local d=j.Position-s0
main.Position=UDim2.new(p0.X.Scale,p0.X.Offset+d.X,p0.Y.Scale,p0.Y.Offset+d.Y)
end)then dragStart,startPos=s0,p0 end
end)

gui.Destroying:Connect(function()
restoreVanilla()
pcall(function()overlayGui:Destroy()end)
end)

if not PresetStore.list["預設"]then
PresetStore.list["預設"]=deserializeState(serializeState(S))
table.insert(PresetStore.order,"預設")
end

loadPresetFile()
refreshPresetBtn()
refreshLiveMonitorBtn()
updateCrosshair(0)