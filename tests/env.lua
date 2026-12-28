-- Stand-in game: the engine stubs from system_defines.lua (run.lua then loads the real toriui and menu_manager).
-- Reads come from the box, this folder (the script) or the game's data/script (ROOT); writes only land in the box.
-- No .dat is ever read outside the box: the real accounts.dat holds the user's logins
local realOpen, realDofile = io.open, dofile
REAL_OPEN = realOpen -- for checks on real files, outside the box
package.path = ROOT .. "/?.lua"
realDofile(ROOT .. "/system/system_defines.lua")
utf8 = setmetatable({ len = function(s) local _, n = s:gsub("[^\128-\191]", "") return n end }, { __index = string })
-- as the game's: from data/script, which the chunk's name starts with. PATCH(path, code) can change a file's code first
loadfile = function(path)
    local file = io.open(path, "r")
    if not file then return nil, "cannot open " .. path end
    local code = file:read("*a")
    file:close()
    return loadstring(PATCH and PATCH(path, code) or code, "@./data/script/" .. path)
end
io.open = function(path, mode)
    path = path:gsub("\\", "/") -- as Windows takes it
    local boxed = BOX .. path:gsub("[/\\]", "_")
    if (mode or "r"):find("[wa+]") or path:find("%.dat$") then return realOpen(boxed, mode) end
    local own = path:match("^am/(.+%.lua)$") or path:match("^renamed/(.+%.lua)$") or path:match("^zips/" .. LONG .. "/(.+%.lua)$")
    return realOpen(boxed, mode) or (own and realOpen(REPO .. own, mode)) or realOpen(ROOT .. "/" .. path, mode)
end
bit = bit or {}
-- LuaJIT's BitOp: signed 32 bit results, any number of arguments. Byte tables for speed
do
    local floor, AND, XOR = math.floor, {}, {}
    for x = 0, 255 do for y = 0, 255 do
        local r, e, p, a, b = 0, 0, 1, x, y
        for _ = 1, 8 do
            local i, j = a % 2, b % 2
            if i + j == 2 then r = r + p elseif i + j == 1 then e = e + p end
            a, b, p = (a - i) / 2, (b - j) / 2, p * 2
        end
        AND[x * 256 + y], XOR[x * 256 + y] = r, e
    end end
    local function signed(n) n = n % 4294967296; return n >= 2147483648 and n - 4294967296 or n end
    local function two(T, a, b)
        a, b = a % 4294967296, b % 4294967296
        local a0, b0 = a % 256, b % 256; a, b = (a - a0) / 256, (b - b0) / 256
        local a1, b1 = a % 256, b % 256; a, b = (a - a1) / 256, (b - b1) / 256
        local a2, b2 = a % 256, b % 256; a, b = (a - a2) / 256, (b - b2) / 256
        return T[a0 * 256 + b0] + T[a1 * 256 + b1] * 256 + T[a2 * 256 + b2] * 65536 + T[a * 256 + b] * 16777216
    end
    local function fold(T) return function(a, b, c, ...)
        local r = b and two(T, a, b) or a
        if c then r = two(T, r, c) end
        for i = 1, select("#", ...) do r = two(T, r, (select(i, ...))) end
        return signed(r)
    end end
    bit.tobit, bit.band, bit.bxor = signed, fold(AND), fold(XOR)
    bit.bnot = function(a) return signed(-1 - a) end
    bit.bor = function(a, ...) for i = 1, select("#", ...) do a = bit.bnot(bit.band(bit.bnot(a), bit.bnot((select(i, ...))))) end return signed(a) end
    bit.lshift = function(a, n) return signed((a % 4294967296) * 2 ^ (n % 32)) end
    bit.rshift = function(a, n) return signed(floor((a % 4294967296) / 2 ^ (n % 32))) end
    bit.ror = function(a, n) a, n = a % 4294967296, 2 ^ (n % 32); local low = a % n; return signed((a - low) / n + low * (4294967296 / n)) end
end
os.clock_real = os.clock
get_window_size = function() return 1280, 720 end
get_window_safe_size = function() return 0, 0, 1280, 720 end
get_option = function() return 0 end
is_mobile = function() return false end
is_steam = function() return true end
get_downloads = function() return {} end
get_string_length = function(s) return #s * 10 end
get_maximum_dpi_scale = function() return 1 end
get_clipboard_text = function() return "" end
get_keyboard_ctrl = function() return 0 end
load_texture = function() return 1 end
get_world_state = function() return { game_type = 0 } end
get_master = function() return { master = { nick = "[tag]Current" } } end
HOOKS = {}
add_hook = function(e, s, f) HOOKS[e] = HOOKS[e] or {}; HOOKS[e][s] = f end
remove_hook = function(e, s) if HOOKS[e] then HOOKS[e][s] = nil end end
remove_hooks = function(s) for _, t in pairs(HOOKS) do t[s] = nil end end
call_hook = function(e, ...) for _, f in pairs(HOOKS[e] or {}) do f(...) end end
