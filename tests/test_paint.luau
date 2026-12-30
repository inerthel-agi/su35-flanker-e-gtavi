-- Direct Menyoo paint requests and stock menu aliases use one livery state machine.
local paints={0x5430C695,0xDE579E89,0x72B33383,0x2B6DD60F,0x991C9285}
local tests=0
local function trial(a,b,mode)
    local current=if mode=="unknown" then 0x1234 else paints[a]
    local tick,selectPaint
    local gear,writes,notifications={},0,0
    local vehicle="plane"
    local age=0
    local vise={
        mm3_64=function(tag)assert(tag=="su35") return "su35hash" end,
        joaat=function(s)assert(s=="livery") return 0x805D8F10 end,
        on_tick=function(f)tick=f end,
        events={on=function(name,fn)assert(name=="su35_stores:paint") selectPaint=fn end},
        log=function(s)if string.find(s,"Confirmed #") then notifications+=1 end end,
        native={
            available=function()return true end,
            handle_valid=function(h)return h=="p" or h==vehicle end,
            call=function(name,sig,v,slot,value)
                if name=="PLAYER::PLAYER_PED_ID" then return "p" end
                if name=="PED::GET_VEHICLE_PED_IS_USING" then return vehicle end
                if name=="ENTITY::GET_ENTITY_MODEL" then return if mode=="foreign" then "su57" else "SU35HASH" end
                if name=="VISE::_GET_VEHICLE_MOD_KIT_HASH" then return 0xDBD08CC4 end
                if name=="VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE" then return current end
                if name=="VEHICLE::_GET_VEHICLE_MOD_ITEM_SLOT" then return 0x805D8F10 end
                if name=="VEHICLE::GET_LANDING_GEAR_STATE" then return if mode=="broken" then 4 else 3 end
                if name=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then return if mode=="ground" then 0 else 20 end
                if name=="ENTITY::IS_ENTITY_IN_AIR" then return mode~="ground" end
                if name=="VEHICLE::CONTROL_LANDING_GEAR" then table.insert(gear,slot) return end
                if name=="VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE" then
                    assert(slot==current and v=="plane")
                    current=0 writes+=1 return
                end
                if name=="VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE" then
                    assert(current==0 and v=="plane" and value==false)
                    current=slot writes+=1 return
                end
                error(name)
            end
        }
    }
    do
        --[[__CLIENT__]]
    end
    for i=1,70 do
        if i==4 then selectPaint(b) end
        if i==5 and mode=="switch" then vehicle="new" end
        if i==5 and mode=="fast" then selectPaint(5) b=5 end
        tick(.10)
    end
    if mode=="unknown" or mode=="foreign" or mode=="switch" or a==b then
        assert(writes==0 and #gear==0,"unexpected change "..mode)
    else
        assert(writes==2 and notifications==1 and current==paints[b],"missing change "..mode)
        assert(table.concat(gear,",")== (if mode=="ground" or mode=="broken" then "" else "0,3"))
    end
    tests+=1
end
for a=1,5 do for b=1,5 do
    for _,mode in {"air","ground","broken","foreign","unknown"} do trial(a,b,mode) end
end end
trial(1,2,"switch")
trial(1,3,"fast")
print("PASS",tests,"direct paint cases")
