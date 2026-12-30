-- The Python test runner includes the matching packaged client at each injection marker.
-- Closed-loop kinematic fixture. Rates integrate into the next forward vector.
local function rotate(v,wx,wy,wz,dt,limit)
    local speed=math.sqrt(wx*wx+wy*wy+wz*wz)
    if speed<1e-10 then return v end
    local a=math.min(speed,limit)*dt
    local c,s=math.cos(a),math.sin(a)
    local x,y,z=wx/speed,wy/speed,wz/speed
    local i,j,k=v[1],v[2],v[3]
    local d=(i*x+j*y+k*z)*(1-c)
    return {i*c+(y*k-z*j)*s+x*d,j*c+(z*i-x*k)*s+y*d,k*c+(x*j-y*i)*s+z*d}
end
local function trial(case)
    local tick,frame,rate,writes,pitch,peak,final,low,seen=nil,0,0,0,0,0,0,math.huge,{}
    local dt=1/(case.fps or 60)
    local v="aircraft"
    local speed=case.speed or 90
    local east,north=math.sin(case.course or 0),math.cos(case.course or 0)
    local x,y,z=east*speed,north*speed,0
    local nose,wing={east,north,0},{north,-east,0}
    if case.approach then
        local slope=case.approach
        x,y,z=x*math.cos(slope),y*math.cos(slope),speed*math.sin(slope)
        nose=rotate(nose,north,-east,0,slope,1)
        wing=rotate(wing,nose[1],nose[2],nose[3],case.bank or 0,1)
    end
    local wy,wz=0,0
    local swept,prev,quarters=0,nil,0
    local upright,turnDone,level=false,false,false
    local height,forward,top,bottom,lowestPitch=0,0,0,0,0
    local tailStart,tailEnd,tailMin,tailMax
    local stopped,sliding=0,0
    local lateral,travel,peakRoll,peakTilt=0,0,0,0
    local lastRate,flatRate,peakChange=0,0,0
    local stopAngle
    local lostAt,airValid,zeroFrames=nil,true,0
    local launches={}
    local vise={
        log=function(message)
            if message:find("Kvochur upright") then upright=true end
            if message:find("Kvochur turn") then turnDone=true end
            if message:find("Kvochur level") then level=true end
            for _,kind in {"Cobra","Kulbit","Kvochur"} do
                if message=="[SU35TVC] "..kind then table.insert(launches,kind) end
            end
        end,
        mm3_64=function(s) assert(s=="su35") return "0x28743994888a203e" end,
        input={is_key_down=function(key)
            return not case.pad and not case.normal and frame>=4 and (key==0x11 or (key==0x10 and case.shift) or key==(if case.bell then 0x4C elseif case.loop then 0x4B else 0x4A))
        end},
        on_tick=function(fn)tick=fn end,
        native={
            available=function()return true end,
            handle_valid=function(h)return h=="p" or h==v end,
            call=function(n,sig,who,a,b,c)
                if n=="PLAYER::PLAYER_PED_ID" then return "p" end
                if n=="PED::GET_VEHICLE_PED_IS_USING" then return v end
                if n=="ENTITY::GET_ENTITY_MODEL" then return case.other and "0x0A0D29BF4543E2C7" or "0x28743994888A203E" end
                if n=="ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND" then
                    if case.lowDuringGap and lostAt then return 20 end
                    return (case.land and frame>=20) and 20 or case.h or 180
                end
                if n=="ENTITY::IS_ENTITY_IN_AIR" then return not case.ground and airValid end
                if n=="VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING" then return not case.off and not (case.offDuringGap and lostAt) end
                if n=="ENTITY::GET_ENTITY_FORWARD_VECTOR" then
                    if case.bell then return table.unpack(nose) end
                    return 0,math.cos(pitch),math.sin(pitch)
                end
                if n=="ENTITY::_GET_ENTITY_RIGHT_VECTOR" then
                    if case.fallback then return nil end
                    return table.unpack(wing)
                end
                if n=="ENTITY::GET_ENTITY_COORDS" then return 13,59,180 end
                if n=="ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS" then
                    assert(a==1 and b==0 and c==0)
                    return 13+wing[1],59+wing[2],180+wing[3]
                end
                if n=="ENTITY::GET_ENTITY_ROTATION" then return pitch,case.bank or 0,0 end
                if n=="ENTITY::GET_ENTITY_VELOCITY" then
                    if case.failure then error("missing vector") end
                    if case.zeroRoot and a==-1 then return 0,0,0 end
                    return x,y,z
                end
                writes+=1
                table.insert(seen,{frame,n,sig,who,a,b,c})
                if n=="ENTITY::SET_ENTITY_ANGULAR_VELOCITY" then rate,wy,wz=a,b,c
                elseif n=="ENTITY::SET_ENTITY_VELOCITY" then x,y,z=a,b,c end
            end
        }
    }
    local function padTime()
        return (frame-1)*dt
    end
    if case.pad then
        vise.input.is_key_down=nil
        vise.gameui={phone={is_open=function()return case.pad=="phone" end}}
        vise.input.pad_connected=function()return not (case.pad=="disconnect" and padTime()>=.18) end
        vise.input.pad_is_down=function(button)
            local t=padTime()
            if case.pad=="fault" then error("missing pad") end
            if button=="RS" then error("camera click must not be used") end
            if button=="LB" then return case.pad=="menu" or (case.pad=="menuBetween" and t>=.26) end
            if button=="DPAD_UP" then return case.pad=="diagonal" end
            if button~="DPAD_RIGHT" or case.pad=="look" then return false end
            if case.pad=="initial" then return true end
            if case.pad=="late" and t<1.6 then return false end
            if case.pad=="late" then return t<1.8 end
            if case.pad=="short" then return frame==9 end
            if case.pad=="hold" then return t>=.10 and t<.65 end
            if case.pad=="long" then return t>=.10 end
            if case.pad=="slowTap" then return t>=.10 and t<.42 end
            if case.pad=="longSecond" then return t>=.10 and t<.20 or t>=.33 and t<.93 end
            if case.pad=="longThird" then return t>=.10 and t<.20 or t>=.32 and t<.42 or t>=.54 and t<1.10 end
            if case.pad=="wide" then return t>=.10 and t<.20 or t>=.46 and t<.62 end
            return t>=.10 and t<.22 or ((case.loop==true or case.bell==true) and t>=.34 and t<.44)
                or (case.bell==true and t>=.56 and t<.66)
        end
    end
    do
        --[[__CLIENT__]]
    end
    for i=1,math.ceil((case.bell and 20 or 7)/dt) do
        frame=i
        if case.exit and i==20 or case.pad=="switch" and i==11 or case.pad=="switchBetween" and i==17 then v="other" end
        -- Replay the live false/true air flag at the top of the bell. The
        -- aircraft was vertical, 1116.2 m AGL, engine on and speed zero.
        if case.gap and upright and not lostAt and math.abs(z)<.35 then
            lostAt=frame
            x,y,z=0,0,0
        end
        airValid=not lostAt or frame-lostAt>=case.gap
        if lostAt and frame==lostAt+case.gap then z=-.1 end
        local writesBefore=writes
        local previousRate,previousY,previousZ=rate,wy,wz
        local step=if frame==lostAt then .016 elseif lostAt and frame==lostAt+1 then .010 else dt
        tick(step)
        if not airValid or (case.cancelGap and lostAt) then
            assert(writes==writesBefore,"flight write while air state was lost")
        end
        if case.bell then
            local limit=if upright then case.turnLimit or math.huge else case.limit or math.huge
            nose=rotate(nose,rate,wy,wz,dt,limit)
            wing=rotate(wing,rate,wy,wz,dt,limit)
            pitch=math.asin(math.clamp(nose[3],-1,1))
        else
            pitch+=rate*dt
        end
        if writes>0 then
            forward+=y*dt
            height+=z*dt
            top=math.max(top,height)
            bottom=math.min(bottom,height)
            lowestPitch=math.min(lowestPitch,pitch)
            if case.loop and pitch>=math.pi/2 and pitch<=1.5*math.pi then
                local tail=forward-8.968172*math.cos(pitch)-.596508*math.sin(pitch)
                local tailZ=height-8.968172*math.sin(pitch)+.596508*math.cos(pitch)
                tailStart=tailStart or tail
                tailEnd=tail
                tailMin=math.min(tailMin or tailZ,tailZ)
                tailMax=math.max(tailMax or tailZ,tailZ)
            elseif case.bell then
                local change=math.sqrt((rate-previousRate)^2+(wy-previousY)^2+(wz-previousZ)^2)/step
                local current=math.sqrt(rate*rate+wy*wy+wz*wz)
                peakChange=math.max(change,peakChange)
                if current>2 and math.abs(current-lastRate)<.0005 then flatRate+=dt end
                lastRate=current
                lateral+=(x*north-y*east)*dt
                travel=math.max(travel,math.abs(lateral))
                if sliding>.3 and not turnDone then
                    peakRoll=math.max(peakRoll,math.abs(wing[1]*east+wing[2]*north))
                    peakTilt=math.max(peakTilt,math.abs(nose[1]*east+nose[2]*north))
                end
                local horizontal=math.sqrt(x*x+y*y)
                if airValid and horizontal<.001 and math.abs(z)<.001 then zeroFrames+=1 end
                if not stopAngle and horizontal<1 and math.abs(z)<.35 then stopAngle=pitch end
                if math.abs(pitch-math.pi/2)<.04 and horizontal<1 then
                    if math.abs(z)<.35 then stopped+=dt end
                    if z< -3 and stopped>.15 then sliding+=dt end
                end
                if stopped>.15 and not turnDone then
                    local side=nose[1]*north-nose[2]*east
                    local angle=math.atan2(side,nose[3])
                    if prev then
                        local delta=angle-prev
                        swept+=math.atan2(math.sin(delta),math.cos(delta))
                    end
                    prev=angle
                    if quarters==0 and side>.95 then quarters=1
                    elseif quarters==1 and nose[3]<-.95 then quarters=2
                    elseif quarters==2 and side<-.95 then quarters=3
                    elseif quarters==3 and nose[3]>.95 then quarters=4 end
                end
            end
        end
        peak=math.max(peak,pitch-math.atan2(z,y))
        low=math.min(low,math.sqrt(x*x+y*y+z*z))
        final=pitch
    end
    for _,row in seen do
        assert(row[1]>=4 and row[3]=="h,v3->" and row[4]=="aircraft")
        if case.pad then
            local time=(row[1]-1)*dt
            local earliest=if case.bell then .66 elseif case.pad=="wide" then .94 elseif case.loop then .76 elseif case.pad=="short" then .46 elseif case.pad=="late" then 2.12 else .54
            assert(time+1e-6>=earliest and time<(if case.bell then 19 else 5.7),"early or repeated gesture: "..case.pad)
        end
        assert(row[2]=="ENTITY::SET_ENTITY_VELOCITY" or row[2]=="ENTITY::SET_ENTITY_ANGULAR_VELOCITY")
        if case.land or case.exit then assert(row[1]<20) end
        if not case.loop and not case.bell and row[2]=="ENTITY::SET_ENTITY_VELOCITY" then
            assert(row[5]==0 and row[6]>0 and row[7]==0)
        end
    end
    if case.reject then assert(writes==0 and #launches==0,"unexpected maneuver: "..tostring(case.pad)) return end
    if case.gap then
        assert(lostAt,"missed simulated air gap")
        if case.cancelGap then assert(not turnDone and not level) return end
        assert(turnDone and level,"bell cancelled at transient air=false")
    end
    assert(#launches==1 and launches[1]==(if case.bell then "Kvochur" elseif case.loop then "Kulbit" else "Cobra"),"wrong tap count")
    assert(writes>0,case.pad or "keyboard")
    if case.land or case.exit then return end
    assert(rate==0 and math.abs(final-(case.loop and 2*math.pi or 0))<.025)
    if case.bell then
        assert(stopAngle and math.abs(stopAngle-math.pi/2)<math.rad(4),"braked before reaching vertical")
        assert(upright and stopped>.18 and sliding>.3 and lowestPitch<math.rad(-74))
        assert(quarters==4 and swept>=2*math.pi-.001 and swept<math.rad(363) and turnDone and level,"incomplete pirouette")
        assert(zeroFrames==0 and low<=.36 and x*east+y*north>speed*.88 and math.abs(z)<.1 and top>25)
        assert(nose[1]*east+nose[2]*north>.999 and wing[1]*north-wing[2]*east>.995)
        assert(wy==0 and wz==0)
        assert(peakChange<=7.01,"abrupt change in angular velocity")
        if not case.turnLimit then
            assert(flatRate<.25 and travel>1 and travel<6,"rigid rotation or excessive drift")
            assert(peakTilt>.1 and peakTilt<.3 and peakRoll>.08 and peakRoll<.3,"missing or excessive bank")
        end
        print("Kvochur",case.pad or "keyboard",case.fps or 60,speed,top,stopped,sliding,math.deg(swept))
    elseif not case.loop then
        assert(math.deg(peak)>96 and math.deg(peak)<103)
        assert(low<speed*.48 and y>speed*.89 and y<speed)
        print("Cobra",case.pad or "keyboard",case.fps or 60,math.deg(peak),low,y,math.deg(final))
    else
        assert(low<speed*.67 and y>speed*.99)
        assert(top-bottom<2*math.sqrt(8.968172^2+.596508^2)+1 and tailEnd-tailStart<2.1 and tailEnd>=tailStart and tailMax-tailMin<.05)
        print("Kulbit",case.pad or "keyboard",case.fps or 60,speed,top-bottom,tailEnd-tailStart,low)
    end
end
for _,case in {{normal=true},{shift=true,bell=true},{h=30},{h=2},{ground=true},{other=true},{off=true},{speed=25},
    {speed=330},{failure=true},{bank=.8},{loop=true,h=99},{loop=true,speed=205},
    {bell=true,h=119},{bell=true,speed=44},{bell=true,speed=201}} do
    case.reject=true
    trial(case)
end
trial({land=true})
trial({exit=true})
trial({bell=true,land=true})
trial({bell=true,exit=true})
trial({pad="chord",bell=true,h=1116.2,fps=75,gap=1})
trial({bell=true,fps=60,gap=3})
trial({bell=true,fps=60,gap=18,cancelGap=true})
trial({bell=true,fps=60,gap=1,lowDuringGap=true,cancelGap=true})
trial({bell=true,fps=60,gap=1,offDuringGap=true,cancelGap=true})
for _,kind in {"hold","long","slowTap","longSecond","look","initial","menu","phone","disconnect","switch","diagonal","fault","menuBetween","switchBetween"} do
    trial({pad=kind,reject=true})
end
for _,case in {{other=true},{ground=true},{h=30},{loop=true,h=99},{speed=340},{off=true},{bell=true,h=119},{bell=true,ground=true}} do
    case.pad="chord"
    case.reject=true
    trial(case)
end
trial({pad="late",speed=275,bank=.42})
trial({pad="short",speed=50,zeroRoot=true})
trial({pad="wide",loop=true,speed=140})
trial({pad="chord",loop=true,speed=35})
trial({pad="chord",loop=true,speed=180})
trial({pad="chord",loop=true,speed=200})
trial({pad="chord",bell=true,speed=45,h=120})
trial({pad="chord",bell=true,speed=200})
trial({pad="chord",bell=true,fps=45,limit=.58,turnLimit=1.25,course=1.73})
trial({bell=true,fps=45,course=-2.6,turnLimit=1.05,fallback=true})
trial({bell=true,fps=45,course=1.1,approach=.24,bank=.35,speed=170})
trial({bell=true,fps=40,course=-1.3,approach=-.22,bank=-.32,speed=90})
trial({bell=true,fps=24,course=-.7,speed=140,pad="chord"})
for _,fps in {30,60,120} do
    trial({fps=fps})
    trial({fps=fps,loop=true})
    trial({fps=fps,pad="chord"})
    trial({fps=fps,loop=true,pad="chord"})
    trial({fps=fps,bell=true})
    trial({fps=fps,bell=true,pad="chord"})
    trial({fps=fps,pad="hold",reject=true})
    trial({fps=fps,pad="longSecond",reject=true})
    trial({fps=fps,pad="longThird",reject=true})
end
print("PASS cobra")
