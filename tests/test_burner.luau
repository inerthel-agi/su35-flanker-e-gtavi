-- The Python test runner includes the matching packaged client at each injection marker.
-- Paired particle calls are captured by frame, with failures on either side.
local tick,unload
local model, vehicle, power, engine, loaded = "other", "plane", 1, true, true
local requests, releases, starts, stops = 0, 0, 0, 0
local live, values, writes, faults = {}, {}, {}, {}
local selected, failStart, failDrive, missing = false, false, false, nil
local function expect(ok,reason)
    if not ok then table.insert(faults,reason) end
end
local function count()
    local n=0
    for _ in pairs(live) do n+=1 end
    return n
end
local vise={
    mm3_64=function(s)assert(s=="su35")return "0x28743994888A203E" end,
    joaat=function(s)return assert(({core=0xC27BFEA1,veh_plane_afterburner=0xF9CAF3EA,INPUT_VEH_FLY_THROTTLE_UP=0x7232BAB3,throttle=0xEA0151DC})[s]) end,
    log=function() end,
    on_unload=function(fn)unload=fn end,
    on_tick=function(fn)tick=fn end,
    native={
        available=function()return true end,
        handle_valid=function(h)return h=="p" or h==vehicle end,
        call=function(n,sig,...)
            local a,b,x,y,z,rx,ry,rz,scale,fx,fy,fz,reserved,flags=...
            if n=="PLAYER::PLAYER_PED_ID" then return "p" end
            if n=="PED::GET_VEHICLE_PED_IS_USING" then return vehicle end
            if n=="ENTITY::GET_ENTITY_MODEL" then return model end
            if n=="VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING" then return engine end
            if n=="PAD::GET_CONTROL_NORMAL" then expect(a==0 and b==0x7232BAB3,"control") return power end
            if n=="STREAMING::HAS_NAMED_PTFX_ASSET_LOADED" then return loaded end
            if n=="STREAMING::REQUEST_NAMED_PTFX_ASSET" then requests+=1 return end
            if n=="STREAMING::REMOVE_NAMED_PTFX_ASSET" then releases+=1 return end
            if n=="GRAPHICS::USE_PARTICLE_FX_ASSET" then
                expect(a==0xC27BFEA1 and not selected,"asset")
                selected=true
                return
            end
            if n=="GRAPHICS::_START_PTFX_LOOPED_ON_ENTITY" then
                expect(sig=="u32,h,v3,v3,f32,b,b,b,b,i32->i32" and select("#",...)==14,"signature")
                expect(model=="0x28743994888A203E" and b==vehicle and engine and loaded and selected,"scope")
                expect(a==0xF9CAF3EA and math.abs(math.abs(x)-1.190118)<.00001 and math.abs(y+8.320043)<.00002 and math.abs(z-.596509)<.000001,"outlet")
                -- Rotate local -Y with the angles actually sent to PTFX, in radians.
                -- The previous degree values put both plumes through the top skin.
                local dx,dy,dz=math.sin(rz)*math.cos(rx),-math.cos(rz)*math.cos(rx),-math.sin(rx)
                local side=math.sign(x)
                expect(dy<-.998 and math.abs(dx-0)<.000002 and math.abs(dz+.000002)<.000002,"plume direction")
                local distance=((-8.968172)-y)/dy
                expect(distance>0 and math.abs(x+distance*dx-side*1.190118)<.00001
                    and math.abs(z+distance*dz-.596508)<.00001,"missed nozzle rim")
                expect(ry==0 and math.abs(scale-0.700)<1e-6 and not fx and not fy and not fz and not reserved and flags==0,"options")
                selected=false
                starts+=1
                if failStart and x>0 then return 0 end
                for _,prev in pairs(live) do expect(prev*x<0,"duplicate side") end
                live[starts]=x
                return starts
            end
            if n=="GRAPHICS::DOES_PARTICLE_FX_LOOPED_EXIST" then
                expect(live[a]~=nil,"unexpected query")
                return a~=missing
            end
            if n=="GRAPHICS::SET_PARTICLE_FX_LOOPED_EVOLUTION" then
                expect(sig=="i32,u32,f32->" and b==0xEA0151DC,"evolution signature")
                expect(live[a]~=nil and x==math.clamp(power,0,1),"incorrect throttle")
                if failDrive and live[a]>0 then error("test") end
                writes[a]=x
                values[a]=x
                return
            end
            if n=="GRAPHICS::STOP_PARTICLE_FX_LOOPED" then
                expect(live[a]~=nil,"foreign emitter")
                live[a]=nil
                stops+=1
                return
            end
            table.insert(faults,n)
        end
    }
}
do
--[[__CLIENT__]]
end
local function step(n)
    for i=1,n do
        writes={}
        tick(.05)
        if count()~=0 then
            assert(count()==2 and values[starts]==values[starts-1],"asymmetric output")
            assert(writes[starts]==writes[starts-1],"non-synchronous frame")
        end
    end
end
step(10) assert(starts==0)
model="0x28743994888A203E" power=0 step(12) assert(count()==2 and values[2]==0)
for _,v in ipairs({.01,.35,.8,1,1.5,.75,.2,0,-.1}) do
    power=v step(1)
    assert(starts==2 and values[1]==math.clamp(v,0,1) and values[2]==values[1])
end
power=1 step(35) assert(count()==2 and starts==2)
engine=false step(2) assert(count()==0 and stops==2)
engine=true step(6) assert(count()==2)
model="0x0A0D29BF4543E2C7" step(20) assert(count()==0 and starts==4)
model="0x7233CDD79E40318D" step(20) assert(count()==0 and starts==4)
model="0x4DA4735A80D96174" step(20) assert(count()==0 and starts==4)
model="0x28743994888A203E" loaded=false step(20) assert(requests==1 and count()==0)
loaded=true step(50) assert(count()==2)
vehicle=nil step(4) assert(releases==1 and count()==0)
vehicle="other" failStart=true step(20) assert(count()==0 and starts==8)
failStart=false step(50) assert(count()==2 and starts==10)
missing=starts step(10) assert(count()==0)
missing=nil step(50) assert(count()==2 and starts==12)
failDrive=true power=.5 step(1) assert(count()==0)
failDrive=false step(50) assert(count()==2)
power=nil step(1) assert(count()==0)
power=1 step(50) assert(count()==2)
unload() assert(count()==0 and stops==starts-1 and releases==1)
assert(#faults==0,table.concat(faults,", "))
print("PASS burner")
