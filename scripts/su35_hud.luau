-- Su-35S Flanker-E vehicle card. Only the private Workshop make key is replaced.
-- Built from Sukhoi-Logo.png. Each run stores length, logo coverage and total alpha.
local make=0xBF6F730C
local aliases={"BLIP_SU35SK01","BLIP_SU35SK02","BLIP_SU35SK03","BLIP_SU35SK04"}
local tiles={} -- Logo artwork is excluded from this source distribution.

local function decode(data,emblem)
    local runs,total={},0
    local function byte(i)
        return tonumber(string.sub(data,i,i+1),16)
    end
    for i=1,#data,6 do
        local count,ink,alpha=byte(i),byte(i+2),byte(i+4)
        total+=count
        assert(count>0 and total<=16384 and ink<=alpha)
        local color="\0\0\0\0"
        if alpha>0 then
            if emblem then
                color=string.char(154,154,154,alpha)
            else
                local edge=1-ink/alpha
                color=string.char(math.round(213*edge),math.round(57+158*edge),math.round(112+111*edge),alpha)
            end
        end
        table.insert(runs,string.rep(color,count))
    end
    assert(total==16384)
    return {rgba=table.concat(runs),width=128,height=128,frame="none"}
end

local ids,bound={},{}
local function release(map)
    for i=#ids,1,-1 do
        if map then
            if bound[i] then pcall(map.sprite_swap,aliases[i],nil) end
            pcall(map.sprite_remove,ids[i])
        end
        bound[i],ids[i]=nil,nil
    end
end
local function install(ui)
    local map=ui.map
    if #tiles ~= #aliases or not map or not map.sprite_add or not map.sprite_remove or not map.sprite_swap then return false end
    local tokens={}
    for i,alias in ipairs(aliases) do
        local id=map.sprite_add("su35_sk_"..i,decode(tiles[i],i==1))
        if type(id)~="number" or id<=0 then return false end
        ids[i]=id
        if not map.sprite_swap(alias,id) then return false end
        bound[i]=true
        tokens[i]="~"..alias.."~"
    end
    return ui.text_set(make,table.concat(tokens))
end

-- Let Workshop register the plain make first, regardless of script load order.
local delay,ready,done,attempts=0,false,false,0
vise.on_tick(function(dt)
    if done then return end
    delay-=dt
    local ui=vise.gameui
    if delay>0 or not ui or not ui.text_set then return end
    delay=1.5
    if not ready then
        local ok,value=pcall(ui.text_set,make,"Sukhoi")
        ready=ok and value
        return
    end
    local ok,value=pcall(install,ui)
    if ok and value then done=true return end
    release(ui.map)
    pcall(ui.text_set,make,"Sukhoi")
    attempts+=1
    done=attempts>=3
end)
vise.on_unload(function()
    local ui=vise.gameui
    if ui and ui.text_set then pcall(ui.text_set,make,"Sukhoi") end
    release(ui and ui.map)
end)
