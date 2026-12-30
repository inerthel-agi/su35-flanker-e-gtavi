-- Exercise the exact packaged Luau script. The fake host issues string handles
-- and tracks asynchronous creation tickets and object ownership independently.
local tick,unload
local profile,events={},{}
local objects,tickets,errors={}, {}, {}
local time=0
local nextId,requested,deleted,retired=0,0,0,0
local actor="player"
local current,shot,side,kind="other",nil,1,0x45EAE10D
local vehicleModel={a="su35",b="su35",other="su57"}
local delay,refuse,dropPin,stream=2,false,false,true
local releaseLog={}
local function check(ok,why)
    if not ok then table.insert(errors,why) end
end
local function model(h)
    if objects[h] then return objects[h].model end
    return vehicleModel[h] or (h=="player" and "ped" or "projectile")
end
local function valid(h)
    return type(h)=="string" and (h=="player" or vehicleModel[h]~=nil or objects[h]~=nil or h:sub(1,5)=="shot-")
end
local function native(n,sig,...)
    local a,b,c,x,y,z,rx,ry,rz,g,h,i,j,o=...
    if n=="PLAYER::PLAYER_PED_ID" then return actor end
    if n=="PED::GET_VEHICLE_PED_IS_USING" then return current end
    if n=="ENTITY::GET_ENTITY_MODEL" then return string.upper(model(a)) end
    if n=="ENTITY::DOES_ENTITY_EXIST" then return valid(a) end
    if n=="ENTITY::GET_ENTITY_COORDS" then return side*6.275,0,1 end
    if n=="ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS" then return b,c,x end
    if n=="ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS" then
        check(vehicleModel[a]=="su35","foreign offset")
        return b,c,x
    end
    if n=="WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON" then
        check(a==actor and sig=="h,buf->b","weapon read")
        if not kind then return false end
        buffer.writeu32(b,0,kind)
        return true
    end
    if n=="WEAPON::_GET_PROJECTILE_LAUNCHED_BY_PED" then
        check(a==actor and vehicleModel[current]=="su35","unrelated projectile")
        return shot
    end
    if n=="STREAMING::IS_MODEL_VALID" then return stream end
    if n=="VISE::_CREATE_OBJECT_TRACKED" then
        check(sig=="u64,v3,b->u32" and y==false and a:sub(1,8)=="it_su35_","invalid spawn")
        requested+=1
        if refuse then return 0 end
        nextId+=1
        tickets[nextId]={model=a,ready=time+delay}
        return nextId
    end
    if n=="VISE::_CREATE_RESULT" then
        local t=tickets[a]
        if not t then return 0 end
        if t.ready>time then return 1 end
        if not t.handle then
            t.handle="store-"..a
            objects[t.handle]={model=t.model,visible=false}
        end
        return 2,t.handle
    end
    if n=="VISE::_CREATE_RELEASE" then
        local t=tickets[a]
        check(t and not objects[t.handle],"premature release")
        tickets[a]=nil
        return true
    end
    if n=="OBJECT::DELETE_OBJECT" then a=buffer.tostring(a) end
    local obj=objects[a]
    check(obj and obj.model:sub(1,8)=="it_su35_","foreign mutation "..n)
    if not obj then return nil end
    if n=="ENTITY::SET_ENTITY_COLLISION" then
        check(not b and not c and not x,"collision on")
        obj.safe=true
    elseif n=="ENTITY::SET_ENTITY_VISIBLE" then
        check(not b or (obj.safe and obj.parent),"visible before pin")
        obj.visible=b
    elseif n=="ENTITY::IS_ENTITY_VISIBLE" then return obj.visible
    elseif n=="ENTITY::ATTACH_ENTITY_TO_ENTITY" then
        check(obj.safe and not obj.visible and vehicleModel[b]=="su35","foreign attachment")
        check(c==-1 and rx==0 and ry==0 and rz==0 and not g and not h and not i and not j and o==2,"pin ABI")
        if dropPin then return false end
        obj.parent=b
        obj.x,obj.y,obj.z=x,y,z
    elseif n=="ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY" then return obj.parent==b
    elseif n=="ENTITY::DETACH_ENTITY" then obj.parent=nil
    elseif n=="OBJECT::DELETE_OBJECT" then
        check(not obj.visible and not obj.parent,"visible on delete")
        deleted+=1
        objects[a]=nil
    else table.insert(errors,"unknown "..n) end
end
local vise={
    mm3_64=function(s) return s end,
    joaat=function(s) assert(s=="vehicle_weapon_missile_turret") return 0x45EAE10D end,
    log=function(msg) if string.find(msg,"Released") then table.insert(releaseLog,msg) end end,
    native={available=function()return true end,handle_valid=valid,call=native},
    on_tick=function(fn)tick=fn end,on_unload=function(fn)unload=fn end,
    events={
        on=function(n,fn)events[n]=fn end,
        emit=function(n,id)
            if n=="su35_stores:ready" then return end
            assert(n=="su35_stores:retire" and tickets[id])
            tickets[id]=nil
            retired+=1
        end
    }
}
do
--[[__CLIENT__]]
end
local function step(steps,dt)
    for _=1,steps do
        time+=1
        tick(dt or 1/60)
        assert(#errors==0,table.concat(errors," | "))
    end
end
local function choose(i)
    events["su35_stores:select"](i)
end
local function inventory(parent,counts)
    local left={}
    for k,v in counts do left[k]=v end
    local positions={}
    for _,obj in objects do
        local key=string.sub(obj.model,9)
        assert(obj.parent==parent and obj.safe,"invalid ownership")
        if not obj.visible then continue end
        local location=tostring(obj.x).."/"..tostring(obj.y)
        assert(not positions[location],"station collision")
        positions[location]=true
        assert(left[key] and left[key]>0,"unexpected "..key)
        left[key]-=1
    end
    for key,v in left do assert(v==0,key.." missing "..v) end
end
local function visible()
    local n=0
    for _,o in objects do if o.visible then n+=1 end end
    return n
end
local air={r73=2,r77=2,r77_in=2,pod=2}
local interceptor={r73=2,r77_in=2,r37_a=1,r37=1,pod=2}
local full={r73=2,r77=2,r77_in=2,r37_a=1,r37=1,kh31=2,pod=2}
local presets={{},air,interceptor,full}
for _,name in {"su57","maus","maus_desert","f16falcon","rafaleb","f15e","lazer"} do
    vehicleModel.other=name
    step(30)
end
assert(requested==0)
current="a"
step(100)
inventory("a",air)
assert(requested==8)
step(180)
assert(requested==8)
for _,n in {0,5,"bad",false} do choose(n) step(2) inventory("a",air) end
for i=1,4 do
    for j=1,4 do
        choose(i) step(75) inventory("a",presets[i])
        choose(j) step(75) inventory("a",presets[j])
    end
end
shot="shot-cannon" kind=123 step(10)
shot="shot-unknown" kind=nil step(1)
shot="shot-attachment" kind=0x0169C1CA step(1)
shot=actor step(3)
shot=current step(4)
inventory("a",full)
kind=0x750A50D2
shot="shot-1" side=1 step(5)
assert(visible()==11 and string.find(releaseLog[1],"outerR"))
kind=0x45EAE10D
shot="shot-2" side=-1 step(1)
assert(visible()==10 and string.find(releaseLog[2],"outerL"))
shot="shot-1" step(5)
assert(visible()==10)
for i=3,10 do
    side=if i%2==0 then -1 else 1
    shot="shot-"..i
    step(1)
    assert(visible()==12-i)
end
shot="shot-11" step(100)
inventory("a",{pod=2})
assert(#releaseLog==10)
choose(4) step(100)
inventory("a",full)
shot=nil step(1)
choose(1) step(3) inventory("a",{})
shot="shot-clean" step(2) assert(visible()==0)
shot=nil
delay=36 choose(2) step(7)
shot="shot-late" side=-1 step(1)
shot=nil step(110)
inventory("a",{r73=1,r77=2,r77_in=2,pod=2})
assert(retired>=1)
current=nil step(25)
current="a" step(25)
assert(visible()==7)
current="other" shot="shot-other" step(15)
assert(#releaseLog==11 and visible()==7)
current="b" shot=nil delay=1 step(100)
inventory("b",air)
choose(4) step(100)
inventory("b",full)
for _,obj in objects do obj.parent=nil break end
step(140)
inventory("b",full)
choose(1) step(1)
stream=false choose(3) step(10) assert(visible()==0)
stream=true step(140) inventory("b",interceptor)
choose(1) step(1)
refuse=true choose(4) step(35)
refuse=false step(300) inventory("b",full)
choose(1) step(2)
dropPin=true choose(2) step(12)
dropPin=false step(180) inventory("b",air)
-- Each rack returns on its own deadline. A held projectile cannot consume
-- it again. The same attached object is reused, including at a low frame rate.
for _,fps in {30,60,120} do
    local count=requested
    local dt=1/fps
    local first
    for id,obj in objects do if obj.x==6.275 then first=id end end
    shot="shot-right-"..fps side=1 step(1,dt)
    assert(visible()==7 and not objects[first].visible)
    step(fps-1,dt)
    shot="shot-left-"..fps side=-1 step(1,dt)
    assert(visible()==6)
    step(2*fps-1,dt)
    assert(visible()==6,"early reset")
    step(2,dt)
    assert(visible()==7 and objects[first].visible,"missing right rack")
    step(fps,dt)
    inventory("b",air)
    step(3*fps,dt)
    inventory("b",air)
    assert(requested==count,"spawn churn on normal reload")
end
-- All six can be absent, then come back without a single menu command.
for n=1,6 do
    shot="shot-volley-"..n side=if n%2==1 then -1 else 1
    step(1)
end
shot=nil step(150)
inventory("b",{pod=2})
step(40) inventory("b",air)
-- Losing the hidden prop during a paint rebuild must only replace that one.
shot="shot-lost" step(1)
for id,obj in objects do if not obj.visible then objects[id]=nil break end end
shot=nil step(240) inventory("b",air)
-- Clean and vehicle changes must cancel delayed returns. Selecting the
-- same loadout restores the rack immediately, without a second copy.
shot="shot-manual" step(1)
assert(visible()==7)
choose(2) step(2) inventory("b",air)
shot="shot-cleared" step(1)
choose(1) shot=nil step(230) inventory("b",{})
assert(not next(objects) and not next(tickets))
choose(3) step(80) inventory("b",interceptor)
shot="shot-swap" step(1)
choose(4) step(200) inventory("b",full)
shot="shot-despawn" step(1)
vehicleModel.b="su57" step(2)
assert(not next(objects) and not next(tickets))
choose(3) step(14)
-- The old owner result can still be returned when boarding the next jet.
current="a" step(160) inventory("a",interceptor)
choose(4) delay=35 step(4)
unload()
assert(not next(objects) and not next(tickets) and #errors==0)
print("PASS loadouts",#releaseLog,"releases",requested,"requests",retired,"late tickets",deleted,"cleaned props",time,"ticks")
