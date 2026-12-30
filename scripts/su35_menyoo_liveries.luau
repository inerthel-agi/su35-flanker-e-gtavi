-- Menyoo DX12 4.3.2 / VISE 1.1.0+ / GTA VI 1.0.2.1.
-- The first five captured Menyoo aliases and the dedicated paint menu share one queue.
local aliases = {
    [0xF39F2510] = {0x5430C695, 1},
    [0x4488C076] = {0xDE579E89, 2},
    [0xBA8C15B9] = {0x72B33383, 3},
    [0xAFAEFFFF] = {0x2B6DD60F, 4},
    [0xCF431576] = {0x991C9285, 5},
}
local defaultPaint = aliases[0xF39F2510]
local paints,known={},{}
for _,entry in aliases do
    paints[entry[2]]=entry
    known[entry[1]]=true
end
local request
if vise.events and vise.events.on then
    vise.events.on("su35_stores:paint",function(id)
        if type(id)=="number" and paints[id] then request={entry=paints[id],time=0} end
    end)
end
local model = vise.mm3_64("su35"):lower()
local slot = vise.joaat("livery")
local kit = 0xDBD08CC4
local function read(name, sig, ...)
    local ok, value = pcall(vise.native.call, name, sig, ...)
    if ok then return value end
end
local function log(msg) vise.log("[SU35Paint] "..msg) end
local function aircraft()
    local ped = read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) then return nil end
    local v = read("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ped,false)
    if not v or not vise.native.handle_valid(v) then return nil end
    local id = read("ENTITY::GET_ENTITY_MODEL","h->u64",v)
    if type(id)~="string" or id:lower()~=model then return nil end
    if read("VISE::_GET_VEHICLE_MOD_KIT_HASH","h->u32",v)~=kit then return nil end
    return v
end
local function current(v)
    return read("VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE","h,u32->u32",v,slot)
end
local function gear_state(v)
    local ok, value = pcall(vise.native.call,"VEHICLE::GET_LANDING_GEAR_STATE","h->i32",v)
    return ok, value
end
local function in_flight(v)
    local h = read("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h->f32",v)
    if type(h)=="number" and h>3.0 then return true end
    return read("ENTITY::IS_ENTITY_IN_AIR","h->b",v)==true
end
local function set_gear(v, state)
    local ok, err = pcall(vise.native.call,"VEHICLE::CONTROL_LANDING_GEAR","h,i32->",v,state)
    if not ok then
        log("CONTROL_LANDING_GEAR("..tostring(state)..") err="..tostring(err))
    end
    return ok
end
local wait, active, observed, stable, pending, attempted, gear_resync = 0, nil, nil, 0, nil, nil, false
local retries, waitingKit = 0, false
local function begin_gear_resync(v)
    -- Mod-item rebuilds on a plane in flight reset landing gear bay doors to
    -- their rest pose (open). On GTA VI 1.0.2.1, GET_LANDING_GEAR_STATE can
    -- return 0 even when retracted in flight (table only covers internal 5..13).
    -- Require airborne evidence even for a stale state 3 on the runway.
    local ok, g = gear_state(v)
    local air = in_flight(v)
    log(string.format("Gear check ok=%s state=%s air=%s",tostring(ok),tostring(g),tostring(air)))
    if not gear_resync and ok and air and (g==3 or g==0) then
        if set_gear(v, 0) then
            gear_resync = true
        end
    end
end
vise.on_tick(function(dt)
    wait += dt
    if wait<0.09 or not vise.native.available() then return end
    local elapsed=math.min(wait,0.2)
    wait=0
    local v=aircraft()
    if request then
        request.time+=elapsed
        if request.time>3 or (request.vehicle and request.vehicle~=v) then request=nil
        elseif v then request.vehicle=v end
    end
    if v~=active then
        active, observed, stable, pending, attempted, gear_resync=v, nil, 0, nil, nil, false
        retries,waitingKit=0,false
    end
    if not v then wait=-0.35; return end
    if gear_resync then
        gear_resync = false
        local ok, g = gear_state(v)
        if ok and type(g)=="number" and g>=0 and g<4 and in_flight(v) then
            if set_gear(v, 3) then
                log("Resynced gear doors (retracted, prev="..tostring(g)..")")
            end
        end
    end
    local selected=current(v)
    -- GTA VI returns 0 for an empty slot and UINT32_MAX for an invalid vehicle.
    if not selected or selected==0xFFFFFFFF then return end
    if pending then
        pending.time+=elapsed
        if selected==pending.target then
            log(string.format("Confirmed #%02d item=%08X",pending.index,selected))
            pending=nil
            begin_gear_resync(v)
        elseif selected~=pending.source and selected~=0 then
            pending=nil
        elseif pending.time>=1.8 then
            log(string.format("Not confirmed #%02d current=%08X",pending.index,selected))
            pending=nil
            if selected==0 and retries<2 then
                attempted,stable=nil,0
            end
        else
            return
        end
    end
    if observed~=selected then
        log(string.format("Livery slot=%08X",selected))
        observed,stable,attempted=selected,0,nil
        retries,waitingKit=0,false
        return
    end
    -- The initial mod load and Menyoo resets can both leave the layer empty.
    -- Wait for the mod queue to settle and never replace an unknown selection.
    if request and request.entry[1]==selected then request=nil end
    local entry=if selected==0 then defaultPaint else aliases[selected]
    if request then
        if selected~=0 and not known[selected] and not entry then return end
        entry=request.entry
    end
    if not entry or (not request and attempted==selected) then return end
    stable+=elapsed
    if stable<(if selected==0 then 0.65 else 0.25) then return end
    local target,index=entry[1],entry[2]
    if read("VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT","u32->u32",target)~=slot then
        if not waitingKit then log("Waiting for private livery #"..index) end
        waitingKit=true
        stable=-1
        return
    end
    if aircraft()~=v or current(v)~=selected then return end
    request=nil
    attempted=selected
    -- Menyoo replaces a non-empty slot by queuing removal and addition in
    -- the same tick. The old item must still be the captured menu choice.
    if selected~=0 then
        local removed=pcall(vise.native.call,"VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE","h,u32->",v,selected)
        if not removed then log("Unable to release menu item #"..index);return end
    else
        retries+=1
    end
    local ok=pcall(vise.native.call,"VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE","h,u32,b->",v,target,false)
    if not ok then
        if selected~=0 and aircraft()==v then
            local now=current(v)
            if now==0 or now==selected then
                pcall(vise.native.call,"VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE","h,u32,b->",v,selected,false)
            end
        elseif selected==0 and retries<2 then
            attempted,stable=nil,-1
        end
        log("Add failed #"..index)
        return
    end
    pending={target=target,index=index,source=selected,time=0}
    log(string.format("%s #%02d %08X -> %08X",if selected==0 then "Restore" else "Menu",index,selected,target))
end)
log("Ready: Su-35S Flanker-E, 5 menu choices")
