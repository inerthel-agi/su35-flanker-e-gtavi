-- Optional, pilot-commanded pitch-rate assist. No persistent handling edits.
-- Ctrl+J/K/L or one, two or three taps of D-pad Right. Holds belong to the game.
local model=vise.mm3_64("su35"):lower()
local gestures={"Cobra","Kulbit","Kvochur"}
local previous, active, cooldown=false,nil,0
local function read(name,sig,...)
    local ok,a,b,c=pcall(vise.native.call,name,sig,...)
    if ok then return a,b,c end
end
local function valid(x)
    return type(x)=="number" and math.abs(x)<math.huge
end
local function airborne(m)
    local ped=read("PLAYER::PLAYER_PED_ID","->h")
    if not ped or not vise.native.handle_valid(ped) then return end
    local v=read("PED::GET_VEHICLE_PED_IS_USING","h,b->h",ped,false)
    if not v or not vise.native.handle_valid(v) then return end
    local hash=read("ENTITY::GET_ENTITY_MODEL","h->u64",v)
    if type(hash)~="string" or hash:lower()~=model then return end
    local h=read("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND","h->f32",v)
    if not valid(h) or h<=30 then return nil,"altitude" end
    if read("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING","h->b",v)~=true then return nil,"engine" end
    local air=read("ENTITY::IS_ENTITY_IN_AIR","h->b",v)
    if air~=true then
        -- At the apex the game briefly returned false at 1116 m AGL and
        -- zero speed. Only an already upright bell can wait for a fresh sample.
        if air==false and m and m.vehicle==v and m.phase=="stop" and h>=120 then
            local x,y,z=read("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
            local _,_,nose=read("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
            if valid(x) and valid(y) and valid(z) and x*x+y*y+z*z<1
                and valid(nose) and nose>=math.cos(math.rad(6)) then
                return nil,"apex"
            end
        end
        return nil,"air state"
    end
    return v,h
end
local function smooth(u)
    u=math.clamp(u,0,1)
    return u*u*(3-2*u)
end
local function write(name,v,x,y,z)
    local ok,result=pcall(vise.native.call,name,"h,v3->",v,x,y,z)
    return ok and result~=false
end

-- Accelerate into the somersault, keep a steady pitch rate, then ease out.
local function spinPhase(t)
    local duration,ramp=2.65,.38
    t=math.clamp(t,0,duration)
    local span=duration-ramp
    if t<ramp then return .5*t*t/(ramp*span) end
    if t>duration-ramp then return 1-.5*(duration-t)^2/(ramp*span) end
    return (t-.5*ramp)/span
end

-- Velocity of the centre when the nozzle midpoint advances slowly along
-- the entry heading. Use the measured pitch so a lagging jet stays on its arc.
local function kulbitVelocity(m,u,pitch,rate,dt)
    local brake=smooth(u/(m.lead+.76))
    local exit=smooth((u-m.lead-2.43)/1.22)
    local drift=1.5*brake*(1-exit)
    local flat=m.entry*(math.cos(m.climb)*(1-brake)+exit)+drift
    local vertical=m.entry*math.sin(m.climb)*(1-brake)
    local nextPitch=pitch+rate*dt
    local radius, height = 8.968172, .596508 -- midpoint of the two measured outlet rims
    local dc, ds = math.cos(nextPitch)-math.cos(pitch), math.sin(nextPitch)-math.sin(pitch)
    return flat+(radius*dc+height*ds)/dt, vertical+(radius*ds-height*dc)/dt
end

local function status(message)
    vise.log("[SU35TVC] "..message)
end

-- Bell with a nose pirouette in the right/up plane as seen from behind.
-- Work in the entry frame (right, forward, up), including at the vertical
-- where Euler yaw cannot distinguish a turn from a roll.
local function bell(m,dt,fx,fy,fz)
    local x,y=fx*m.y-fy*m.x,fx*m.x+fy*m.y
    local rx,ry,rz=read("ENTITY::_GET_ENTITY_RIGHT_VECTOR","h->v3",m.vehicle)
    if not (valid(rx) and valid(ry) and valid(rz)) or math.abs(rx*rx+ry*ry+rz*rz-1)>.05 then
        local ox,oy,oz=read("ENTITY::GET_ENTITY_COORDS","h,b->v3",m.vehicle,false)
        local px,py,pz=read("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS","h,v3->v3",m.vehicle,1,0,0)
        if not (valid(ox) and valid(oy) and valid(oz) and valid(px) and valid(py) and valid(pz)) then
            return nil,"wing vector unavailable"
        end
        rx,ry,rz=px-ox,py-oy,pz-oz
        if math.abs(rx*rx+ry*ry+rz*rz-1)>.05 then return nil,"invalid wing vector" end
    end
    rx,ry=rx*m.y-ry*m.x,rx*m.x+ry*m.y
    local u=m.phaseTime+dt
    local energy=math.clamp((m.entry-45)/155,0,1)
    local lift=math.min(72,.8*m.entry)
    local crest=lift*.82
    local lean=math.rad(1.7)
    local tx,ty,tz=0,0,1
    local wingX,wingY,wingZ=1,0,0
    local bank,side,flat,vertical=0,0,0,0
    m.phaseTime=u
    if m.phase=="rise" then
        -- Pick up the aircraft at its current attitude. The nose leads the
        -- velocity change and the wings settle as the climb develops.
        if not m.heading then
            m.heading=math.atan2(x,y)
            m.elevation=math.asin(math.clamp(fz,-1,1))
            m.bank=math.atan2(-rz,rx*math.cos(m.heading)-ry*math.sin(m.heading))
        end
        local rise=1.18+.58*energy
        local brake=smooth(u/rise)
        local up=smooth(u/(rise*.92))
        local pitch=m.elevation*(1-up)+math.pi/2*up
        local heading=m.heading*(1-up)
        tx,ty,tz=math.sin(heading)*math.cos(pitch),math.cos(heading)*math.cos(pitch),math.sin(pitch)
        wingX,wingY=math.cos(heading),-math.sin(heading)
        bank=m.bank*(1-brake)
        flat=2.4+(m.entry*math.cos(m.climb)-2.4)*(1-brake)
        vertical=m.entry*math.sin(m.climb)*(1-brake)+lift*brake*(1-.18*smooth((u/rise-.55)/.45))
        m.upright=if fz>=math.cos(math.rad(5)) then m.upright+dt else 0
        if u>=rise and m.upright>=.14 then
            m.phase,m.phaseTime="stop",0
            status(string.format("Kvochur upright %.1f deg",math.deg(math.asin(math.clamp(fz,-1,1)))))
        elseif u>4 then
            m.phase,m.phaseTime="recover",0
            status("Kvochur vertical timeout, recovering")
        end
    elseif m.phase=="stop" then
        local coast=.84+.26*energy
        local slide=smooth((u-coast-.18)/.78)
        -- Carry residual speed through the apex. A dead stop can drop the air flag.
        flat=.35+2.05*(1-smooth(u/coast))
        vertical=crest*(1-smooth(u/coast))-10*slide
        -- Let the nose carry slightly past vertical as lift fades.
        local pitchBack=math.sin(math.pi*smooth(u/coast))
        local tilt=lean*slide-math.rad(1.6)*pitchBack
        ty,tz=math.sin(tilt),math.cos(tilt)
        bank=.055*pitchBack
        if u>=coast+.96 and fz>=math.cos(math.rad(6)) then
            m.phase,m.phaseTime="turn",0
            m.lastAngle,m.turn=math.atan2(x,fz),0
            status("Kvochur starting pirouette")
        elseif u>2.6 then
            m.phase,m.phaseTime="recover",0
            status("Kvochur lost vertical, recovering")
        end
    elseif m.phase=="turn" then
        local angle=math.atan2(x,fz)
        local delta=angle-m.lastAngle
        if x*x+fz*fz>.6 then
            m.turn+=math.atan2(math.sin(delta),math.cos(delta))
        end
        m.lastAngle=angle
        -- Accelerate into the falling half, then unwind as the nose rises.
        -- Follow the measured turn for the drift, even under heavy damping.
        local q=math.min(u/(3.22+.25*energy),1)
        local turn=math.min(math.rad(362)*smooth(q+.1*q*(1-q)),m.turn+.26)
        local goal=m.lastAngle+(turn-m.turn)
        local progress=math.clamp(m.turn/(2*math.pi),0,1)
        local arc=math.sin(math.pi*progress)
        local tilt=lean+(.15+.04*energy)*arc*arc
        tx,ty,tz=math.sin(goal)*math.cos(tilt),math.sin(tilt),math.cos(goal)*math.cos(tilt)
        wingX,wingZ=math.cos(angle),-math.sin(angle)
        bank=.18*math.sin(angle)*arc
        side=(4.8+1.6*energy)*math.sin(angle)*arc
        flat=.35+3.65*smooth(progress)+2.6*arc*arc
        vertical=-10-3*arc+5*smooth(progress)
        if m.turn>=2*math.pi and fz>.99 then
            m.phase,m.phaseTime="recover",0
            m.exitAngle=angle
            status(string.format("Kvochur turn %.1f deg",math.deg(m.turn)))
        elseif u>9 then
            m.phase,m.phaseTime="recover",0
            status(string.format("Kvochur interrupted at %.1f deg",math.deg(m.turn)))
        end
    else
        -- Carry the final bank into a shallow dip, then ease onto the entry line.
        local duration=1.76+.62*energy
        local pull=smooth(u/(duration*.76))
        local settle=smooth((u/duration-.70)/.30)
        local pitch=(math.pi/2-lean)*(1-pull)-math.rad(6)*(pull-settle)
        local angle=(m.exitAngle or 0)*(1-smooth(u/.55))
        tx,ty,tz=math.sin(angle)*math.sin(pitch),math.cos(pitch),math.cos(angle)*math.sin(pitch)
        wingX,wingZ=math.cos(angle),-math.sin(angle)
        flat=4+(.9*m.entry-4)*smooth(u/duration)
        vertical=-5*(1-settle)-(.13*m.entry+3)*math.sin(math.pi*smooth(u/duration))
        if u>=duration and y>.9999 and rx>.999 and (m.rate or 0)<.045 then return nil,"level" end
        if u>4 then return nil,"recovery timeout" end
    end

    -- Shortest nose correction plus independent wing levelling about the nose.
    local ax,ay,az=y*tz-fz*ty,fz*tx-x*tz,x*ty-y*tx
    local roll=x*(ry*wingZ-rz*wingY)+y*(rz*wingX-rx*wingZ)+fz*(rx*wingY-ry*wingX)
    roll=math.sin(math.atan2(roll,rx*wingX+ry*wingY+rz*wingZ)+bank)
    ax,ay,az=ax+roll*x,ay+roll*y,az+roll*fz
    local gain=1/math.max(dt,.075,math.sqrt(ax*ax+ay*ay+az*az)/3.1)
    local wx,wy,wz=m.wx or 0,m.wy or 0,m.wz or 0
    local dx,dy,dz=ax*gain-wx,ay*gain-wy,az*gain-wz
    local step=math.min(1-math.exp(-dt/.035),7*dt/math.max(1e-8,math.sqrt(dx*dx+dy*dy+dz*dz)))
    wx,wy,wz=wx+dx*step,wy+dy*step,wz+dz*step
    m.wx,m.wy,m.wz=wx,wy,wz
    m.rate=math.sqrt(wx*wx+wy*wy+wz*wz)
    return m.y*wx+m.x*wy,-m.x*wx+m.y*wy,wz,flat,vertical,side
end

-- Only one button is used. Keep the VISE menu chord and phone navigation free.
local tapLimit,tapGap=.25,.32
local held,owner,latched,waiting,taps=0,nil,true,0,0
local function resetPad()
    held,owner,latched,waiting,taps=0,nil,true,0,0
end
local function padGesture(input,dt)
    if not input.pad_is_down then resetPad() return end
    local ok,down=pcall(input.pad_is_down,"DPAD_RIGHT")
    if not ok or type(down)~="boolean" then resetPad() return end
    if latched then
        latched=down
        return
    end
    if not down and not owner then return end
    if input.pad_connected then
        local known,connected=pcall(input.pad_connected)
        if not known or not connected then resetPad() return end
    end
    for _,button in {"LB","RB","DPAD_UP","DPAD_DOWN","DPAD_LEFT"} do
        local readOk,occupied=pcall(input.pad_is_down,button)
        if not readOk or occupied then resetPad() return end
    end
    local phone=vise.gameui and vise.gameui.phone
    if phone and phone.is_open then
        local known,open=pcall(phone.is_open)
        if not known or open then resetPad() return end
    end
    if not owner then
        owner=airborne()
        if not owner then resetPad() return end
    end
    if down then
        held+=dt
        -- A long press cancels the entire pending gesture.
        if held>=tapLimit then resetPad() end
        return
    end
    if held>0 then
        taps+=1
        held,waiting=0,tapGap
        if taps<#gestures then return end
    else
        waiting-=dt
        if waiting>0 then return end
    end
    local startedOn,kind=owner,gestures[taps]
    resetPad()
    latched=false
    return true,kind,startedOn
end
status("D-pad Right: 1 Cobra, 2 Kulbit, 3 Kvochur")
local function cancel(reason)
    if active and active.kind=="Kvochur" then
        status("Kvochur cancelled during "..active.phase.." ("..reason..")")
    end
    active=nil
end
vise.on_tick(function(dt)
    if not valid(dt) or dt<=0 or dt>.125 or not vise.native.available() then
        cancel("tick or native unavailable")
        resetPad()
        return
    end
    local input=vise.input
    local key=input and input.is_key_down
    local kind
    if key and key(0x11) and not key(0x10) then
        if key(0x4A) then kind="Cobra"
        elseif key(0x4B) then kind="Kulbit"
        elseif key(0x4C) then kind="Kvochur" end
    end
    local pressed=kind~=nil
    local start=pressed and not previous
    previous=pressed
    cooldown=math.max(0,cooldown-dt)
    local startedOn
    if active or cooldown>0 or start or not input then
        resetPad()
    else
        start,kind,startedOn=padGesture(input,dt)
    end
    if not active and not (start and cooldown==0) then return end
    local v,h=airborne(active)
    if not v and h=="apex" then
        -- Freeze the phase clock. Never command motion on an unconfirmed frame.
        active.airGap=(active.airGap or 0)+dt
        if active.airGap<=.10 then return end
        cancel("air flag did not recover")
        return
    end
    if not v or (active and v~=active.vehicle) or (startedOn and v~=startedOn) then
        cancel(if not v and h then h else "aircraft changed")
        return
    end
    if active and active.airGap then
        status(string.format("Kvochur air flag recovered after %.3f s",active.airGap))
        active.airGap=nil
    end
    local fx,fy,fz=read("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
    if not (valid(fx) and valid(fy) and valid(fz)) then cancel("nose vector") return end
    if not active then
        local x,y,z=read("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
        if valid(x) and valid(y) and valid(z) and x==0 and y==0 and z==0 then
            x,y,z=read("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,0)
        end
        if not (valid(x) and valid(y) and valid(z)) then return status("Velocity unavailable") end
        local speed=math.sqrt(x*x+y*y+z*z)
        local horizontal=math.sqrt(x*x+y*y)
        if speed<(if kind=="Kulbit" then 35 else 45) or speed>(if kind=="Cobra" then 320 else 200) then
            return status(string.format("Outside speed range: %.1f m/s",speed))
        end
        if kind=="Kulbit" and h<100 then return status("Kulbit needs 100 m AGL") end
        if kind=="Kvochur" and h<120 then return status("Kvochur needs 120 m AGL") end
        if math.abs(z)>.34*speed then
            return status(string.format("%s: flight path %.1f deg, level off",kind,math.deg(math.atan2(z,horizontal))))
        end
        local alignment=(fx*x+fy*y+fz*z)/speed
        if alignment<.91 then
            return status(string.format("%s: nose %.1f deg off flight path",kind,math.deg(math.acos(math.clamp(alignment,-1,1)))))
        end
        local _,bank=read("ENTITY::GET_ENTITY_ROTATION","h,i32->v3",v,2)
        if not valid(bank) or math.abs(bank)>.55 then return status("Level the wings") end
        status(kind)
        active={vehicle=v,x=x/horizontal,y=y/horizontal,climb=math.atan2(z,horizontal),
                initialPitch=math.atan2(fz,(fx*x+fy*y)/horizontal),
                entry=speed,elapsed=0,kind=kind,lead=math.max(0,speed-130)*.008}
        if kind=="Kvochur" then active.phase,active.phaseTime,active.upright="rise",0,0 end
        cooldown=6
    end
    local m=active
    if m.kind=="Kvochur" then
        local wx,wy,wz,flat,vertical,side=bell(m,dt,fx,fy,fz)
        if not wx or not write("ENTITY::SET_ENTITY_ANGULAR_VELOCITY",v,wx,wy,wz)
            or not write("ENTITY::SET_ENTITY_VELOCITY",v,m.x*flat+m.y*side,m.y*flat-m.x*side,vertical) then
            write("ENTITY::SET_ENTITY_ANGULAR_VELOCITY",v,0,0,0)
            status("Kvochur "..(if wx then "write failed" else wy))
            active=nil
        end
        return
    end
    local u=m.elapsed+dt
    local pitch=math.atan2(fz,fx*m.x+fy*m.y)
    local target,flat,vertical,duration
    if m.kind=="Kulbit" then
        target=m.initialPitch+(2*math.pi-m.initialPitch)*spinPhase(u-m.lead)
        duration=m.lead+3.85
    else
        local up=smooth(u/.94)
        local recovery=smooth((u-1.10)/1.44)
        local track=m.climb*(1-recovery)
        target=track+math.rad(100)*(up-recovery)
        local speed=m.entry*(1-.53*up+.43*smooth((u-1.32)/1.78))
        flat,vertical=speed*math.cos(track),speed*math.sin(track)
        duration=3.15
    end
    -- Wrap the measured angle through the inverted part of the loop.
    local errorAngle=math.atan2(math.sin(target-pitch),math.cos(target-pitch))
    local rate=math.clamp(errorAngle/math.max(dt,.045),-3.1,3.1)
    if u>=duration then
        write("ENTITY::SET_ENTITY_ANGULAR_VELOCITY",v,0,0,0)
        active=nil
        return
    end
    if not write("ENTITY::SET_ENTITY_ANGULAR_VELOCITY",v,m.y*rate,-m.x*rate,0) then
        active=nil
        return
    end
    if m.kind=="Kulbit" then flat,vertical=kulbitVelocity(m,u,pitch,rate,dt) end
    if not write("ENTITY::SET_ENTITY_VELOCITY",v,m.x*flat,m.y*flat,vertical) then
        write("ENTITY::SET_ENTITY_ANGULAR_VELOCITY",v,0,0,0)
        active=nil
        return
    end
    m.elapsed=u
end)
