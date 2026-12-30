-- Su-35S visual loadouts. Uses the existing LAZER projectile. No fire, ammo,
-- physics or global weapon changes. Each prop has a private tracked request.
local racks = {
--[[__STATIONS__]]
}
local aircraft=vise.mm3_64("su35"):lower()
local missile=vise.joaat("vehicle_weapon_missile_turret")
local jetSpec=0x750A50D2
local weapon=buffer.create(8)
local rearmSeconds=3
local vehicle, pilot, pending, selected=nil,nil,nil,2
local now, nextSeat, nextStart, nextAudit, nextHeartbeat=0,0,0,0,0
local seen, last={},nil
local titles={"Clean","Air Superiority","Interceptor","Full Loadout"}
local valid=vise.native.handle_valid
local function log(s) vise.log("[SU35Stores] "..s) end
local function call(name,sig,...)
    local ok,a,b,c=pcall(vise.native.call,name,sig,...)
    if ok then return a,b,c end
end
local function invoke(name,sig,...)
    local ok,v=pcall(vise.native.call,name,sig,...)
    return ok and v~=false
end
local function number(v)
    return type(v)=="number" and math.abs(v)<math.huge
end
local function matches(h,hash)
    if not h or not valid(h) then return false end
    local actual=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    return type(actual)=="string" and actual:lower()==hash:lower()
end
local function owned(r)
    return r.obj and matches(r.obj,r.model)
        and call("ENTITY::DOES_ENTITY_EXIST","h->b",r.obj)==true
end
local function remove(r)
    local obj,ticket=r.obj,r.ticket
    if owned(r) then
        invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",obj,false)
        invoke("ENTITY::DETACH_ENTITY","h,b,b->",obj,false,false)
        invoke("OBJECT::DELETE_OBJECT","buf->",buffer.fromstring(obj))
    end
    if ticket then
        local gone=obj and call("ENTITY::DOES_ENTITY_EXIST","h->b",obj)==false
        if not gone or not call("VISE::_CREATE_RELEASE","u32->b",ticket) then
            -- Only the ASI retains exact tickets across a Luau reload.
            vise.events.emit("su35_stores:retire",ticket)
        end
    end
    r.obj,r.ticket,r.attached,r.readyAt=nil,nil,false,nil
end
local function rearm(r)
    if r.returnAt and r.obj then
        -- Keep a good attachment while hidden. The mount confirmation path
        -- checks its ownership and pin again before showing it.
        r.attached=false
        r.readyAt=now+.65
    end
    r.returnAt,r.retry,r.failures=nil,0,0
end
local function reset()
    for _,r in racks do
        remove(r)
        rearm(r)
    end
    -- A projectile still reported during a vehicle swap belongs to the old jet.
    vehicle,pilot=nil,nil
end
local function load(id)
    selected=id
    for _,r in racks do
        if not r.use[id] then remove(r) end
        rearm(r)
    end
    nextStart=now
    log("Selected "..titles[id])
end
vise.events.on("su35_stores:select",function(id)
    if type(id)=="number" and titles[id] then pending=id end
end)

local function failed(r,reason)
    remove(r)
    r.failures=(r.failures or 0)+1
    r.retry=now+math.min(8,.35*r.failures)
    if r.failures==1 or r.failures==5 then log(r.name.." "..reason) end
end
local function attach(r)
    if not owned(r) or not matches(vehicle,aircraft) then return false end
    local obj=r.obj
    if not invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",obj,false)
        or not invoke("ENTITY::SET_ENTITY_COLLISION","h,b,b,b->",obj,false,false,false) then return false end
    return invoke("ENTITY::ATTACH_ENTITY_TO_ENTITY","h,h,i32,v3,v3,b,b,b,b,i32->",
        obj,vehicle,-1,r.x,r.y,r.z,0,0,0,false,false,false,false,2)
end
local function update(r,audit)
    if r.attached then
        if not audit then return end
        if not owned(r) or call("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY","h,h->b",r.obj,vehicle)~=true then
            failed(r,"attachment lost")
        elseif call("ENTITY::IS_ENTITY_VISIBLE","h->b",r.obj)==false then
            invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",r.obj,true)
        end
        return
    end
    if r.obj then
        if owned(r) and call("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY","h,h->b",r.obj,vehicle)==true then
            if invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",r.obj,true) then
                r.attached,r.failures=true,0
                log("Mounted "..r.name)
                return
            end
        end
        if now>=r.readyAt then failed(r,"pin timeout") end
        return
    end
    if r.ticket then
        local state,obj=call("VISE::_CREATE_RESULT","u32->i32,h",r.ticket)
        if state==2 and matches(obj,r.model) then
            r.obj=obj
            r.readyAt=now+.65
            if not attach(r) then failed(r,"pin rejected") end
        elseif (state and state~=1 and state~=2) or now>=r.readyAt then
            failed(r,"spawn timeout or refusal")
        end
        return
    end
    if now<nextStart or now<r.retry then return end
    if call("STREAMING::IS_MODEL_VALID","u64->b",r.model)~=true then
        failed(r,"stream not ready")
        return
    end
    local x,y,z=call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS","h,v3->v3",vehicle,r.x,r.y,r.z)
    if not (number(x) and number(y) and number(z)) then return end
    nextStart=now+.035
    local id=call("VISE::_CREATE_OBJECT_TRACKED","u64,v3,b->u32",r.model,x,y,z,false)
    if not number(id) or id<=0 then failed(r,"spawn refused") return end
    r.ticket,r.readyAt=id,now+6
end
local function seat()
    local ped=call("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not valid(ped) then return end
    local v=call("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ped,false)
    if matches(v,aircraft) then return v,ped end
end

local function consume(shot)
    if not shot or shot==vehicle or shot==pilot or not valid(shot) then last=nil return end
    if shot==last or seen[shot] then return end
    if matches(shot,aircraft) then return end
    local v,p=seat()
    if v~=vehicle or p~=pilot then return end
    buffer.fill(weapon,0,0)
    if call("WEAPON::GET_CURRENT_PED_VEHICLE_WEAPON","h,buf->b",pilot,weapon)~=true then return end
    local key=buffer.readu32(weapon,0)
    if key~=missile and key~=jetSpec then return end
    last,seen[shot]=shot,now+5
    local side=0
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",shot,false)
    if number(x) and number(y) and number(z) then
        local dx=call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS","h,v3->v3",v,x,y,z)
        if number(dx) and math.abs(dx)>.35 then side=math.sign(dx) end
    end
    -- Prefer occupied racks on the launch side. A shot during streaming also
    -- consumes a station, so a late prop can never refill an expended round.
    local winner,best=nil,-1
    for _,r in racks do
        if r.use[selected] and not r.pod and not r.returnAt then
            local score=(if r.attached then 4 else 0)+(if r.side==side then 2 elseif r.side==0 then 1 else 0)
            if score>best then winner,best=r,score end
        end
    end
    if winner then
        winner.returnAt=now+rearmSeconds
        if not (winner.attached and owned(winner)
                and invoke("ENTITY::SET_ENTITY_VISIBLE","h,b->",winner.obj,false)) then
            remove(winner)
        end
        log("Released "..winner.name)
    end
end
vise.on_tick(function(dt)
    if not number(dt) or dt<=0 or not vise.native.available() then return end
    now+=math.min(dt,.5)
    if now>=nextHeartbeat then
        vise.events.emit("su35_stores:ready",true)
        nextHeartbeat=now+1
        for id,untilTime in seen do if now>untilTime then seen[id]=nil end end
    end
    if now>=nextSeat or pending or vehicle then
        local v,p=seat()
        if vehicle and (not matches(vehicle,aircraft) or (v and v~=vehicle)) then reset() end
        if v and not vehicle then
            vehicle=v
            load(pending or 2)
            pending=nil
        end
        pilot=p
        if pending and v then load(pending) pending=nil end
        nextSeat=now+.16
    end
    if not vehicle then return end
    if pilot then consume(call("WEAPON::_GET_PROJECTILE_LAUNCHED_BY_PED","h->h",pilot)) end
    local audit=now>=nextAudit
    if audit then nextAudit=now+.5 end
    for _,r in racks do
        if not r.use[selected] then continue end
        if r.returnAt then
            if now<r.returnAt then
                if audit and r.obj and (not owned(r)
                    or call("ENTITY::IS_ENTITY_ATTACHED_TO_ENTITY","h,h->b",r.obj,vehicle)~=true
                    or call("ENTITY::IS_ENTITY_VISIBLE","h->b",r.obj)==true) then
                    remove(r)
                end
                continue
            end
            rearm(r)
        end
        update(r,audit)
    end
end)
vise.on_unload(function()
    reset()
    vise.events.emit("su35_stores:ready",false)
end)
log("Ready. Air Superiority by default. Automatic visual rearm in 3 s. Select a loadout for immediate rearm.")
