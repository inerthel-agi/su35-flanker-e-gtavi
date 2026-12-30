local tick, unload, label
local vise = {
    on_tick = function(fn) tick = fn end,
    on_unload = function(fn) unload = fn end,
    gameui = {
        text_set = function(key, text)
            assert(key == 0xBF6F730C)
            label = text
            return true
        end,
    },
}
do
    --[[__CLIENT__]]
end
for _ = 1, 12 do tick(1) end
assert(label == "Sukhoi")
unload()
assert(label == "Sukhoi")
print("PASS HUD text fallback")
