local Players=game:GetService("Players")
local ReplicatedStorage=game:GetService("ReplicatedStorage")
local HttpService=game:GetService("HttpService")
local lp=Players.LocalPlayer

local hookmetamethod=hookmetamethod
local getgc=getgc
local newcclosure=newcclosure or function(f)return f end
local checkcaller=checkcaller or function()return false end
local getnamecallmethod=getnamecallmethod or function()return "" end

if getgenv and getgenv().FullSkinWeaponDestroy then
    pcall(getgenv().FullSkinWeaponDestroy)
end

local skinActive=false
local wepActive=false
local skinCleanup=nil
local sharedLoop=nil
local addedWeapons={}

local function isHandOrDefault(name)
    if type(name)~="string" then return false end
    local l=name:lower()
    return l=="fist" or l=="fists" or l=="hand" or l=="hands" or l=="arm" or l=="arms" or l=="unarmed" or l=="default" or l=="empty" or l:find("viewmodel")~=nil or l:find("hand")~=nil
end

local function getData()
    local ps=lp:FindFirstChild("PlayerScripts") or lp:WaitForChild("PlayerScripts",5)
    local ctrls=ps and (ps:FindFirstChild("Controllers") or ps:WaitForChild("Controllers",5))
    local module=ctrls and ctrls:FindFirstChild("PlayerDataController")
    if not module then return nil end
    local ctrl=require(module)
    local current=ctrl and ctrl.CurrentData
    if not current then return nil end
    local inner=rawget(current,"Data")
    if type(inner)~="table" then return nil end
    return current,inner
end

local function refreshWeapons(current)
    pcall(function()
        current:GetDataChangedSignal("WeaponInventory"):Fire(current:Get("WeaponInventory"),"WeaponInventory")
    end)
end

local function unlockAllWeapons()
    local current,inner=getData()
    if not current then return false,"資料未載入" end
    local ok,err=pcall(function()
        local ilib=require(ReplicatedStorage.Modules.ItemLibrary)
        local inv=inner.WeaponInventory
        if type(inv)~="table" then inv={} inner.WeaponInventory=inv end
        for name,info in pairs(ilib.Items or {}) do
            if type(info)=="table" and info.Class and not inv[name] then
                inv[name]={Name=name,Owned=true,Class=info.Class,Unlocked=true,Level=1,XP=0,IsFavorited=false}
                addedWeapons[name]=true
            end
        end
        refreshWeapons(current)
    end)
    if ok then return true end
    return false,tostring(err)
end

local function removeAllWeapons()
    local current,inner=getData()
    if not current then return false,"資料未載入" end
    local ok=pcall(function()
        local inv=inner.WeaponInventory
        if type(inv)=="table" then
            for name in pairs(addedWeapons) do inv[name]=nil end
        end
        addedWeapons={}
        refreshWeapons(current)
    end)
    return ok
end

local function startSharedLoop()
    if sharedLoop then return end
    sharedLoop=task.spawn(function()
        while skinActive or wepActive do
            task.wait(0.5)
            if not skinActive and not wepActive then break end
            pcall(function()
                local current,inner=getData()
                if not current then return end
                if skinActive then
                    local lib=require(ReplicatedStorage.Modules.CosmeticLibrary)
                    local inv=inner.CosmeticInventory
                    if type(inv)=="table" then
                        for name in pairs(lib.Cosmetics or {}) do
                            if inv[name]==nil then inv[name]=true end
                        end
                    end
                end
                if wepActive then
                    local ilib=require(ReplicatedStorage.Modules.ItemLibrary)
                    local inv=inner.WeaponInventory
                    if type(inv)=="table" then
                        local changed=false
                        for name,info in pairs(ilib.Items or {}) do
                            if type(info)=="table" and info.Class and not inv[name] then
                                inv[name]={Name=name,Owned=true,Class=info.Class,Unlocked=true,Level=1,XP=0,IsFavorited=false}
                                addedWeapons[name]=true
                                changed=true
                            end
                        end
                        if changed then refreshWeapons(current) end
                    end
                end
            end)
        end
        sharedLoop=nil
    end)
end

local function stopSharedLoop()
    if sharedLoop then pcall(task.cancel,sharedLoop) sharedLoop=nil end
end

local function startSkin()
    if skinActive then return end
    skinActive=true
    task.spawn(function()
        local ok,err=pcall(function()
            local rs,http,plr=ReplicatedStorage,HttpService,lp
            local function waitFor(g)
                local d=os.clock()+60
                while os.clock()<d do
                    local ok2,v=pcall(g)
                    if ok2 and v then return v end
                    task.wait(0.5)
                end
            end
            local scripts=plr:WaitForChild("PlayerScripts")
            local lib=waitFor(function() return require(rs.Modules.CosmeticLibrary) end)
            local replicated=waitFor(function() return require(rs.Modules.ReplicatedClass) end)
            local vmClass=waitFor(function() return require(scripts.Modules.ClientReplicatedClasses.ClientFighter.ClientItem.ClientViewModel) end)
            local pdc=waitFor(function() return require(scripts.Controllers.PlayerDataController) end)
            local viewModels=waitFor(function() return scripts.Assets.ViewModels end)
            local classes=waitFor(function() return scripts.Modules.ViewModels end)
            local equipRemote=waitFor(function() return rs.Remotes.Data.EquipCosmetic end)
            if not (lib and replicated and vmClass and pdc and viewModels and classes and equipRemote) then error("初始化失敗") end
            local folder,file="Cryptic Hub","Cryptic Hub/Rivals Cosmetics.json"
            local slots={Skin=true,Wrap=true,Charm=true,Finisher=true}
            local added,saved={},{}
            local alive=true
            local swaps,swapping={},{}
            local moduleCache,modelCache={},{}
            local oldGet=replicated.Get
            local oldVmGet=rawget(vmClass,"Get")
            local function get(key)
                local ok2,v=pcall(pdc.CurrentData.Get,pdc.CurrentData,key)
                return (ok2 and v) or nil
            end
            waitFor(function() return get("CosmeticInventory") and get("WeaponInventory") end)
            if not skinActive then return end
            local function flush()
                pcall(function()
                    if not isfolder(folder) then makefolder(folder) end
                    writefile(file,http:JSONEncode(saved))
                end)
            end
            local function find(weapon)
                local list=get("WeaponInventory")
                if not list then return end
                for _,w in pairs(list) do if w.Name==weapon then return w end end
            end
            local inv=get("CosmeticInventory")
            for name in pairs(lib.Cosmetics) do
                if inv and inv[name]==nil then inv[name]=true added[name]=true end
            end
            pcall(function() if isfile(file) then saved=http:JSONDecode(readfile(file)) end end)
            if type(saved)~="table" then saved={} end
            for w,p in pairs(saved) do
                if type(p)~="table" or isHandOrDefault(w) then
                    saved[w]=nil
                else
                    for slot,entry in pairs(p) do
                        if slots[slot] then
                            if type(entry)~="table" or type(entry.Name)~="string" or not lib.Cosmetics[entry.Name] then
                                p[slot]=nil
                            else
                                local wObj=find(w)
                                if wObj then wObj[slot]=entry end
                            end
                        else
                            p[slot]=nil
                        end
                    end
                end
            end
            local function foreignFighter(obj)
                if type(obj)~="table" then return false end
                local item=rawget(obj,"ClientItem") or obj
                local f=(type(item)=="table") and rawget(item,"ClientFighter")
                if type(f)~="table" then return false end
                local o=rawget(f,"Player")
                return (o~=nil) and (o~=plr)
            end
            local function foreignArgs(...)
                for i=1,math.min(select("#",...),3) do
                    if foreignFighter((select(i,...))) then return true end
                end
                return false
            end
            local function baseOf(name)
                if type(name)~="string" then return name end
                local c=lib.Cosmetics[name]
                if c and c.Type=="Skin" and c.ItemName then return c.ItemName end
                return name
            end
            local function moduleOf(name)
                local c=moduleCache[name]
                if c==nil then
                    local f=classes:FindFirstChild(name,true)
                    c=(f and f:IsA("ModuleScript") and f) or false
                    moduleCache[name]=c
                end
                return c or nil
            end
            local function hasModel(name)
                local c=modelCache[name]
                if c==nil then c=viewModels:FindFirstChild(name,true)~=nil modelCache[name]=c end
                return c
            end
            local function skinClassFor(w,s)
                local dm=moduleOf(w)
                local sm=s and moduleOf(s.Name)
                if not (dm and sm and hasModel(s.Name)) then return end
                if (sm.Parent~=dm.Parent) and (sm.Parent~=dm) then return end
                local l,sc=pcall(require,sm)
                if l and type(sc)=="table" and type(sc.new)=="function" then return sc end
            end
            local function wantedSkin(w)
                local p=saved[w]
                local s=p and p.Skin
                if not s then return false end
                if skinClassFor(w,s) or (not moduleOf(s.Name) and hasModel(s.Name)) then return s.Name end
                return false
            end
            local function installSwap(w)
                if swaps[w] then return end
                local dm=moduleOf(w)
                if not dm then return end
                local ok2,class=pcall(require,dm)
                if not ok2 or type(class)~="table" or type(class.new)~="function" then return end
                local origNew=class.new
                swaps[w]={class=class,origNew=origNew,own=rawget(class,"new")~=nil}
                class.new=function(...)
                    local t=coroutine.running()
                    local mine=alive and not swapping[t] and not foreignArgs(...)
                    local p=mine and saved[w]
                    local s=p and p.Skin
                    local sc=s and skinClassFor(w,s)
                    if sc then
                        swapping[t]={weapon=w,skin=s.Name}
                        local b,o=pcall(sc.new,...)
                        swapping[t]=nil
                        if b and type(o)=="table" then
                            rawset(o,"_rivalsSkin",s.Name)
                            return o
                        end
                    end
                    local o=origNew(...)
                    if mine and type(o)=="table" then rawset(o,"_rivalsSkin",not sc and wantedSkin(w)) end
                    return o
                end
            end
            local function fixArms(f)
                if type(f)~="table" then return end
                local model=rawget(f,"Model")
                if not model or not model:IsA("Model") then return end
                local char=lp.Character
                local bc=char and char:FindFirstChildOfClass("BodyColors")
                local armColor=bc and bc.LeftArmColor3 or Color3.fromRGB(255,204,153)
                for _,part in ipairs(model:GetDescendants()) do
                    if part:IsA("BasePart") then
                        local nm=part.Name:lower()
                        if nm:find("arm") or nm:find("hand") then
                            if part.Color==Color3.new(0,0,0) or part.Color==Color3.fromRGB(0,0,0) then
                                part.Color=armColor
                            end
                        end
                    end
                end
            end
            local function rebuildHeld(w)
                if not alive or not getgc or isHandOrDefault(w) then return end
                local ok2,gc=pcall(getgc,true)
                if not ok2 or type(gc)~="table" then return end
                local w2=wantedSkin(w)
                for _,o in ipairs(gc) do
                    if type(o)=="table" and type(rawget(o,"Data"))=="table" and rawget(o,"Model") and not rawget(o,"_destroyed") then
                        local i=rawget(o,"ClientItem")
                        if type(i)=="table" and rawget(i,"ViewModel")==o and baseOf(o.Data.Name)==w and not foreignFighter(o) and (rawget(o,"_rivalsSkin") or false)~=w2 then
                            local s=swaps[w]
                            local c=(s and s.class) or getmetatable(o)
                            local sn=rawget(o,"_serial")
                            if type(c)=="table" and type(c.new)=="function" and sn then
                                pcall(function()
                                    local oldId
                                    if getthreadidentity and setthreadidentity then
                                        oldId=getthreadidentity()
                                        setthreadidentity(2)
                                    end
                                    local f=c.new(sn,i)
                                    if oldId and setthreadidentity then setthreadidentity(oldId) end
                                    if type(f)=="table" then
                                        if rawget(f,"_rivalsSkin")==nil then rawset(f,"_rivalsSkin",w2) end
                                        fixArms(f)
                                        i.ViewModel=f
                                        pcall(o.Destroy,o)
                                    end
                                end)
                            end
                        end
                    end
                end
            end
            for w,p in pairs(saved) do if p.Skin and not isHandOrDefault(w) then installSwap(w) end end
            replicated.Get=function(self,k)
                if alive and slots[k] and not foreignFighter(self) then
                    local d=rawget(self,"Data")
                    if type(d)=="table" and type(d.Name)=="string" and not isHandOrDefault(d.Name) then
                        local p=saved[baseOf(d.Name)]
                        local e=p and p[k]
                        if e~=nil then return e end
                    end
                end
                return oldGet(self,k)
            end
            vmClass.Get=function(self,k)
                if alive and k=="Name" and not foreignFighter(self) then
                    local d=rawget(self,"Data")
                    if type(d)=="table" and type(d.Name)=="string" and not isHandOrDefault(d.Name) then
                        local w=baseOf(d.Name)
                        local a=swapping[coroutine.running()]
                        if a and a.weapon==w then return a.skin end
                        if d.Class~=nil or d.ItemIndex~=nil then
                            local p=saved[w]
                            local s=p and p.Skin
                            if s and not moduleOf(s.Name) and hasModel(s.Name) and (d.Name==w or not moduleOf(d.Name)) then return s.Name end
                        end
                    end
                end
                return (oldVmGet or replicated.Get)(self,k)
            end
            local function refreshHeld(w,slot)
                if slot~="Wrap" and slot~="Charm" then return end
                if not getgc or isHandOrDefault(w) then return end
                local ok2,gc=pcall(getgc,true)
                if not ok2 or type(gc)~="table" then return end
                for _,o in ipairs(gc) do
                    if type(o)=="table" and type(rawget(o,"Data"))=="table" and rawget(o,"ClientItem") and rawget(o,"Model") and not rawget(o,"_destroyed") and not foreignFighter(o) and baseOf(o.Data.Name)==w then
                        local e=saved[w] and saved[w][slot]
                        o.Data[slot]=e
                        local sig=o._value_changed_events and o._value_changed_events[slot]
                        if sig then pcall(sig.Fire,sig,e) end
                        if slot=="Wrap" and o._UpdateWrap then pcall(o._UpdateWrap,o) end
                    end
                end
            end
            local function equip(w,slot,name,extra)
                local wObj=find(w)
                if not wObj or isHandOrDefault(w) then return false end
                local e
                if name then e={Name=name,Inverted=(slot=="Wrap" and extra and extra.IsInverted) or nil} end
                wObj[slot]=e
                saved[w]=saved[w] or {}
                saved[w][slot]=e
                if slot=="Skin" then installSwap(w) task.spawn(rebuildHeld,w) end
                flush()
                refreshHeld(w,slot)
                return true
            end
            getgenv().RivalsEquipHandler=function(self,...)
                if not alive or self~=equipRemote then return false end
                local w,slot,n,e=...
                return (slots[slot] and (n==nil or lib.Cosmetics[n]) and equip(w,slot,n,e)) or false
            end
            if not getgenv().RivalsNamecallOriginal then
                local orig
                orig=hookmetamethod(game,"__namecall",newcclosure(function(self,...)
                    local h=getgenv().RivalsEquipHandler
                    if h and not checkcaller() and getnamecallmethod()=="FireServer" and h(self,...) then return end
                    return orig(self,...)
                end))
                getgenv().RivalsNamecallOriginal=orig
            end
            skinCleanup=function()
                alive=false
                getgenv().RivalsEquipHandler=nil
                replicated.Get=oldGet
                vmClass.Get=oldVmGet
                for _,s in pairs(swaps) do s.class.new=(s.own and s.origNew) or nil end
                local c=get("CosmeticInventory")
                if c then for n in pairs(added) do c[n]=nil end end
            end
            task.spawn(function()
                for w,p in pairs(saved) do
                    if p.Skin and not isHandOrDefault(w) then rebuildHeld(w) end
                    refreshHeld(w,"Wrap")
                    refreshHeld(w,"Charm")
                end
            end)
        end)
        if not ok then skinActive=false
        elseif skinActive and not skinCleanup then skinActive=false end
    end)
end

local function stopSkin()
    if not skinActive then return end
    skinActive=false
    if skinCleanup then pcall(skinCleanup) skinCleanup=nil end
end

local function startWeapon()
    if wepActive then return end
    wepActive=true
    startSharedLoop()
    task.spawn(function()
        local ok,msg=unlockAllWeapons()
        if not wepActive then return end
        if not ok then
            wepActive=false
            if not skinActive then stopSharedLoop() end
        end
    end)
end

local function stopWeapon()
    if not wepActive then return end
    wepActive=false
    pcall(removeAllWeapons)
    if not skinActive then stopSharedLoop() end
end

local function destroyAll()
    stopSkin()
    stopWeapon()
    stopSharedLoop()
    if getgenv then
        getgenv().FullSkinStart=nil
        getgenv().FullSkinStop=nil
        getgenv().FullWeaponStart=nil
        getgenv().FullWeaponStop=nil
        getgenv().FullSkinWeaponDestroy=nil
    end
end

if getgenv then
    getgenv().FullSkinStart=function()
        startSkin()
        startSharedLoop()
    end
    getgenv().FullSkinStop=function()
        stopSkin()
        if not wepActive then stopSharedLoop() end
    end
    getgenv().FullWeaponStart=function()
        startWeapon()
    end
    getgenv().FullWeaponStop=function()
        stopWeapon()
    end
    getgenv().FullSkinWeaponDestroy=destroyAll
end