-- GTA VI 1.0.2.1 / VISE. Both outlets share one throttle sample and lifetime.
-- The private rig omits the stock single-burner lookup. The LAZER's
-- veh_plane_afterburner effect uses the "throttle" evolution (0xEA0151DC).
local model = vise.mm3_64("su35"):lower()
local asset = vise.joaat("core")
local effect = vise.joaat("veh_plane_afterburner")
local input = vise.joaat("INPUT_VEH_FLY_THROTTLE_UP")
local evolution = vise.joaat("throttle")
-- Model-space origin, pitch and yaw in radians, effect scale.
local port = {-1.1901180, -8.3200432, 0.5965099, 0.0000029, -0.0000001, 0.7000000}
local starboard = {1.1901185, -8.3200436, 0.5965087, 0.0000016, 0.0000000, 0.7000000}
local owner, left, right, requested = nil, nil, nil, false
local wait, retry, heartbeat, last = 0, 0, 0, nil
local warned = false

local function read(n, sig, ...)
    local ok, value = pcall(vise.native.call, n, sig, ...)
    if ok then return value end
end
local function invoke(n, sig, ...)
    local ok, value = pcall(vise.native.call, n, sig, ...)
    return ok and value ~= false
end
local function stop()
    local name = "GRAPHICS::STOP_PARTICLE_FX_LOOPED"
    if left then invoke(name, "i32->", left) end
    if right and right ~= left then invoke(name, "i32->", right) end
    left, right, last = nil, nil, nil
end
local function leave()
    stop()
    if requested then
        invoke("STREAMING::REMOVE_NAMED_PTFX_ASSET", "u32->", asset)
    end
    owner, requested, retry, warned = nil, false, 0, false
end
local function failure(reason)
    stop()
    retry = 1.5
    if not warned then vise.log("[SU35FX] "..reason) end
    warned = true
end
local function aircraft()
    local ped = read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) then return nil end
    local v = read("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ped,false)
    if not v or not vise.native.handle_valid(v) then return nil end
    local id = read("ENTITY::GET_ENTITY_MODEL","h->u64",v)
    if type(id)=="string" and id:lower()==model then return v end
end
local function attach(v,outlet)
    local x,y,z,pitch,yaw,scale=table.unpack(outlet)
    -- USE_PARTICLE_FX_ASSET applies to one start only.
    if not invoke("GRAPHICS::USE_PARTICLE_FX_ASSET","u32->",asset) then return nil end
    local id = read("GRAPHICS::_START_PTFX_LOOPED_ON_ENTITY",
        "u32,h,v3,v3,f32,b,b,b,b,i32->i32",effect,v,x,y,z,
        pitch,0,yaw,scale,false,false,false,false,0)
    if type(id)=="number" and id>0 then return id end
end
local function drive(handle,power)
    return invoke("GRAPHICS::SET_PARTICLE_FX_LOOPED_EVOLUTION","i32,u32,f32->",handle,evolution,power)
end
vise.on_unload(leave)
vise.on_tick(function(dt)
    wait -= dt
    retry -= dt
    heartbeat -= dt
    if wait>0 or not vise.native.available() then return end
    local v=aircraft()
    if v~=owner then
        leave()
        owner=v
    end
    wait=if v then 1/30 else 0.3
    if not v or retry>0 then return end
    if read("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING","h->b",v)~=true then
        stop()
        wait=0.15
        return
    end
    local power=read("PAD::GET_CONTROL_NORMAL","i32,u32->f32",0,input)
    if type(power)~="number" or power~=power then return failure("Throttle unavailable") end
    power=math.clamp(power,0,1)
    if not left then
        if read("STREAMING::HAS_NAMED_PTFX_ASSET_LOADED","u32->b",asset)~=true then
            if not requested then
                requested=invoke("STREAMING::REQUEST_NAMED_PTFX_ASSET","u32->",asset)
                retry=0.25
            else
                failure("Particle dictionary unavailable")
            end
            return
        end
        left=attach(v,port)
        if left then right=attach(v,starboard) end
        if not left or not right or left==right then return failure("Could not start both outlets") end
        heartbeat=0.25
    elseif heartbeat<=0 then
        local exists="GRAPHICS::DOES_PARTICLE_FX_LOOPED_EXIST"
        if read(exists,"i32->b",left)~=true or read(exists,"i32->b",right)~=true then
            return failure("Emitter lost, resetting both outlets")
        end
        heartbeat=0.25
    elseif last==power then
        return
    end
    -- At idle keep both rings alive. Drive jet length, including the return
    -- to zero, instead of repeatedly starting an effect at its default value.
    if not drive(left,power) or not drive(right,power) then
        return failure("Failed to update paired throttle")
    end
    if last==nil then
        vise.log(string.format("[SU35FX] Pair active left=%d right=%d throttle=%.2f",left,right,power))
    elseif (last>=0.95)~=(power>=0.95) then
        vise.log(string.format("[SU35FX] Pair throttle=%.2f",power))
    end
    last, warned = power, false
end)
