-- Click-through on the game's own toriui and menu code, with a stand-in game and server (env.lua)
local out = io.stdout
local function say(...) out:write(table.concat({ ... }, " "), "\n") end
local drawn = {}
draw_text = function(s) drawn[#drawn + 1] = s end
draw_text_angle_scale = draw_text
for _, m in ipairs({ "toriui.uielement", "toriui.uitween", "system.iofiles", "system.menu_defines", "system.menu_manager", "system.playerinfo_manager" }) do
    local ok, err = pcall(require, m)
    if not ok then say("LOAD", m, tostring(err)) end
end
if not (TBMenu and TBMenu.spawnMoveableWindow and UIElement.handleMouseDn) then error("the game's UI code didn't load") end
local SCRIPT_REL, DAT = "am/am.lua", "am/accounts.dat"
local passed, failed = 0, 0
local function ok(cond, what) if cond then passed = passed + 1 else failed = failed + 1; say("  FAIL", what) end end
local function eq(a, b, what) ok(a == b, what .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end
TB_MENU_MAIN_ISOPEN = 0
TB_MENU_LOCALIZED = setmetatable({}, { __index = function(_, k) return k end })
local HUB = TB_MENU_HUB_GLOBALID
local function frame()
    drawn = {}
    UIElement.clock = UIElement.clock + 0.016
    local hooks = {}
    for _, f in pairs(HOOKS.draw2d or {}) do hooks[#hooks + 1] = f end
    for _, f in ipairs(hooks) do f() end
    for _, f in pairs(HOOKS.pre_draw or {}) do f() end
    UIElement.drawVisuals(HUB)
end
local function shows(text) frame() for _, s in ipairs(drawn) do if tostring(s):find(text, 1, true) then return true end end return false end
local function find(text, nth)
    local n = 0
    for _, e in ipairs(UIVisualManager[HUB]) do
        if e.str == text then n = n + 1; if n == (nth or 1) then return e end end
    end
end
local function click(text, nth)
    frame()
    local e = find(text, nth)
    if not e then ok(false, "nothing to click: " .. text) return end
    local x, y = e.pos.x + e.size.w / 2, e.pos.y + e.size.h / 2
    UIElement.handleMouseHover(x, y); UIElement.handleMouseDn(1, x, y); UIElement.handleMouseUp(1, x, y)
end
IMAGES, LOADED = setmetatable({}, { __mode = "k" }), {}
local updateImage = UIElement.updateImage
UIElement.updateImage = function(self, image, default, noreload)
    IMAGES[self] = image
    if image then LOADED[#LOADED + 1] = { image, noreload } end
    return updateImage(self, image, default, noreload)
end
local function findIcon(name, nth)
    local n = 0
    for _, e in ipairs(UIVisualManager[HUB]) do
        if e.displayed and IMAGES[e] and IMAGES[e]:sub(-#name) == name then n = n + 1; if n == (nth or 1) then return e end end
    end
end
local function clickIcon(name, nth)
    frame()
    local e = findIcon(name, nth)
    if not e then ok(false, "no icon to click: " .. name) return end
    local x, y = e.pos.x + e.size.w / 2, e.pos.y + e.size.h / 2
    UIElement.handleMouseHover(x, y); UIElement.handleMouseDn(1, x, y); UIElement.handleMouseUp(1, x, y)
end
local function key(k) if TB_MENU_INPUT_ISACTIVE then UIElement.handleKeyDown(k); UIElement.handleKeyUp(k) end end
local function typeText(t) for c in t:gmatch(".") do if TB_MENU_INPUT_ISACTIVE then UIElement.handleInput(c) end end end
local function dat() local f = io.open(DAT, "rb"); if not f then return "" end local t = f:read("*a"); f:close(); return (t:gsub("\r", "")) end
local BACKUP = "am/accounts_backup.dat"
local function backup() local f = io.open(BACKUP, "rb"); if not f then return "" end local t = f:read("*a"); f:close(); return (t:gsub("\r", "")) end
local function put(path, text) local f = io.open(path, "wb"); f:write(text); f:close() end
local answer, sent, silenced = true, {}, nil
local gameType, now = 0, 100
me, specWorks = { spectator = false }, true
-- the room's queue: somebody else, then this player unless spectating; nobody at a password prompt (me = nil)
get_current_netid = function() return 7 end
get_bouts = function() return not me and {} or me.spectator and { "Other" } or { "Other", "Me" } end
get_bout_info = function(id) return { netid = id == 1 and 7 or 3 } end
get_world_state = function() return { game_type = gameType } end
os.clock_real = function() return now end
local function commands() local t = {} for i, c in ipairs(sent) do t[i] = c[1]:gsub("%s+$", "") end return table.concat(t, ", ") end
local deaf, connectSilenced = false, nil
local nick = "[tag]Current" -- the game's own name for who's logged in
local chat = {} -- as in the game: nothing arrives while a console hook returns 1
echo = function(text) if not (HOOKS.console and HOOKS.console.__uiManager) then chat[#chat + 1] = text end end
local function said(text) -- one line since the last look, with that text
    local lines = chat; chat = {}
    return #lines == 1 and lines[1]:find("^%^%d%d%[AccountManager%] %^%d%d%u") ~= nil and lines[1]:find(text, 1, true) ~= nil
end
local function quiet() local n = #chat; chat = {}; return n == 0 end
get_master = function() return { master = { nick = nick } } end
start_new_game = function() sent[#sent + 1] = { "new" }; gameType = 0 end
run_cmd = function(cmd, online, silent)
    sent[#sent + 1] = { cmd, online, silent }
    silenced = HOOKS.console and HOOKS.console.__uiManager and HOOKS.console.__uiManager("x") == 1
    if cmd:find("^spec") and specWorks and gameType == 1 then me.spectator = true end
    -- the game's own gate: login, spec and enter only run in a room
    if cmd:find("^connect") then gameType = 1; connectSilenced = HOOKS.console.__uiManager ~= nil end
    if answer ~= nil and not deaf and gameType == 1 and cmd:find("^login") then HOOKS.login.account_manager(answer) end
end
local f = io.open(DAT, "w"); f:close()

-- the script's own state, through the debug library the game doesn't have
function M() local f, i = HOOKS.login.account_manager, 1
    while true do local n, v = debug.getupvalue(f, i); if n == "Manager" then return v end; if not n then error("no Manager") end; i = i + 1 end end
PATCH = function(path, code) -- the key made quickly: how it's made is checked on its own
    if not path:find("crypto.lua", 1, true) then return code end
    local n, m; code, n = code:gsub("MIN_ROUNDS = 5000", "MIN_ROUNDS = 5"); code, m = code:gsub("UNLOCK_TIME = 1 ", "UNLOCK_TIME = 0 ")
    local l; code, l = code:gsub("SAMPLE = 500 ", "SAMPLE = 1 "); assert(n == 1 and m == 1 and l == 1); return code end
local function run(path) assert(loadfile(path or SCRIPT_REL))() end
-- what another script can find: everything reachable from a global, without the debug library
local function reach(secret)
    local seen, todo = {}, { { _G, "_G" } }
    while #todo > 0 do
        local v, path = unpack(table.remove(todo))
        if type(v) == "string" then if v:find(secret, 1, true) then return path end
        elseif (type(v) == "table" or type(v) == "function") and not seen[v] then
            seen[v] = true
            if type(v) == "function" then local ok, env = pcall(getfenv, v); if ok then todo[#todo + 1] = { env, path .. "<env>" } end
            else
                todo[#todo + 1] = { getmetatable(v), path .. "<meta>" }
                for k, x in next, v do todo[#todo + 1] = { k, path .. "<key>" }; todo[#todo + 1] = { x, path .. "." .. tostring(k) } end
            end
        end
    end
end
local function hidden(secret, what) local at = reach(secret); ok(not at, what .. ": reachable at " .. tostring(at)) end
PLANTED = { { "xx find-me xx" } }; ok(reach("find-me"), "the scan finds a planted password"); PLANTED = nil
local function wait() for _ = 1, 5 do frame() end end
local function fieldText(nth)
    local n = 0
    for _, e in ipairs(UIVisualManager[HUB]) do if e.textfieldstr then n = n + 1; if n == nth then return e.textfieldstr[1] end end end
end
local before = #UIElementManager
run()
ok(shows("No accounts yet"), "empty list text"); ok(shows("Account Manager") and shows("script by joopez"), "title and credit")
local DATA = ROOT .. "/.."
ok(shows("Logged in as Current"), "current user without the clan tag")
local function f1() HOOKS.key_up.account_manager(282) end
f1(); ok(not shows("Logged in as") and not shows("Add account") and not findIcon("locked.tga"), "F1 hides"); f1(); ok(shows("Logged in as") and shows("Add account") and findIcon("locked.tga") and shows("F1 shows/hides window"), "F1 shows"); ok(not shows("Set a master password"), "F1 leaves the tooltip hidden")
click("Add account"); f1(); ok(shows("Username") and shows("Logged in as"), "F1 does nothing while a form is open"); key(27); eq(M().overlay, nil, "form closed")

-- not logged in: the status says what to do; the lock's tooltip and brightness follow the master password
local function status() for _, text in ipairs({ "Not logged in", "Click an account to log in", "Logged in as Current" }) do if shows(text) then return text end end end
local getUser = PlayerInfo.Get
PlayerInfo.Get = function() return { username = "" } end
run(); eq(status(), "Not logged in", "logged out, empty list")
f = io.open(DAT, "w"); f:write("Some 00\n"); f:close(); run(); eq(#M().accounts, 1, "one account read")
eq(status(), "Click an account to log in", "logged out, accounts in the list")
PlayerInfo.Get = getUser; f = io.open(DAT, "w"); f:close(); run()
local function lockAlpha() local e = findIcon("locked.tga"); return e and e.imageColor[4] end
local function lockTip(text)
    frame(); local e = findIcon("locked.tga"); if not e then return false end
    UIElement.handleMouseHover(1, 1); UIElement.handleMouseHover(e.pos.x + 9, e.pos.y + 9)
    frame(); now = now + 1; frame()
    local shown = shows(text)
    local tip = find(text); ok(tip and tip.pos.y > e.pos.y + e.size.h and tip.pos.x + tip.size.w <= WIN_W, "tooltip under the lock, on screen")
    UIElement.handleMouseHover(1, 1); frame(); ok(not shows(text), "tooltip gone")
    return shown
end
ok(lockTip("Set a master password"), "tooltip while off"); ok(lockAlpha() < 0.5, "lock dimmed while off")

-- add by keyboard: name, Tab, password, Enter
click("Add account"); ok(shows("Username"), "form opens"); eq(find("Show").bgColor, TB_MENU_DEFAULT_DARKER_COLOR, "usual button color in a form")
typeText("Zed"); key(9); typeText("Pa^ss%1"); frame()
ok(not shows("Pa^"), "password hidden"); ok(shows("*******"), "stars drawn")
click("Show"); ok(shows("Pa^ss%1"), "password shown after Show"); ok(find("Hide"), "Hide after Show"); eq(TB_MENU_INPUT_ISACTIVE, true, "still typing after Show")
typeText("!"); key(13)
eq(#M().accounts, 1, "saved by Enter"); eq(M().accounts[1].pass, "Pa^ss%1!", "password text")
eq(M().overlay, nil, "form closed"); eq(TB_MENU_INPUT_ISACTIVE, false, "keyboard released")
ok(shows("Zed") and shows("Logged in as Current") and quiet(), "saved: in the list, no message"); ok(not dat():find("Pa^ss", 1, true), "password not readable in the file")

-- refused input, then the mouse
click("Add account"); click("Save"); ok(shows("Fill in both fields"), "empty form refused")
click("Cancel"); eq(M().overlay, nil, "cancel"); eq(TB_MENU_INPUT_ISACTIVE, false, "keyboard released by cancel")
click("Add account"); typeText("Amy"); key(13); typeText("a b"); click("Save")
ok(shows("can't take spaces"), "space refused"); key(27)
eq(M().overlay, nil, "Esc closes after a refused save")
click("Add account"); key(27); eq(M().overlay, nil, "Esc closes")
click("Add account"); UIElement.handleMouseDn(1, 5, 5); UIElement.handleMouseUp(1, 5, 5); frame()
eq(TB_MENU_INPUT_ISACTIVE, true, "a click beside the form keeps the keyboard"); key(27); eq(M().overlay, nil, "and Esc closes it")
click("Add account"); typeText("Amy"); key(13); typeText(" pw2 "); key(13)
eq(M().accounts[1].name, "Amy", "sorted"); eq(M().accounts[1].pass, "pw2", "trimmed")

-- single player: room mode, login, remember, back to free play
local SOLO = "connect 127.0.0.1 0, login %s, rememberme, new"
click("Zed"); ok(shows("Current isn't in the list"), "single player: warns too"); click("BUTTONCANCEL"); for _ = 1, 5 do frame() end
eq(#sent, 0, "single player: nothing sent on cancel")
click("Zed"); click("BUTTONCONTINUE"); ok(shows("Logging in as Zed..."), "single player: text first"); for _ = 1, 5 do frame() end
eq(commands(), SOLO:format("Zed Pa^ss%1!"), "single player: order"); eq(gameType, 0, "single player: back in free play")
ok(connectSilenced, "failed connect not shown in chat"); ok(shows("Logged in as Zed"), "single player: success text"); eq(M().asked, nil, "single player: not stuck")
sent = {}; answer = false; click("Amy"); for _ = 1, 5 do frame() end
eq(commands(), "connect 127.0.0.1 0, login Amy pw2, new", "single player: failed login not remembered, free play again")
ok(said("Couldn't log in: "), "single player: failure in chat"); ok(shows("Logged in as Zed"), "single player: failure, still on Zed"); eq(M().current, "Zed", "single player: current kept"); answer = true
sent = {}; deaf = true; click("Amy"); for _ = 1, 5 do frame() end
ok(said("didn't take the login"), "no answer reported"); ok(shows("Logged in as Zed"), "no answer: login state back"); eq(gameType, 0, "no answer: free play again"); eq(M().asked, nil, "no answer: not stuck"); deaf = false
M().current = "Current"; sent = {}

hidden("Pa^ss%1!", "saved and logged in"); hidden("pw2", "second account")

-- login, already spectating in a room
gameType, me.spectator = 1, true
click("Zed"); ok(shows("Current isn't in the list"), "warns about an unsaved account"); click("BUTTONCANCEL")
for _ = 1, 5 do frame() end eq(#sent, 0, "nothing sent on cancel")
click("Zed"); click("BUTTONCONTINUE"); ok(shows("Logging in as Zed..."), "waiting text drawn first"); eq(#sent, 0, "not sent before it's drawn")
for _ = 1, 5 do frame() end
eq(commands(), "login Zed Pa^ss%1!, rememberme", "spectating: login, then remember"); eq(sent[1] and sent[1][1], "login Zed Pa^ss%1!\n", "command"); ok(silenced, "chat silenced"); eq(sent[1] and sent[1][3], true, "silent")
ok(shows("Logged in as Zed"), "success text"); eq(M().current, "Zed", "current")
sent = {}; answer = false; click("Amy"); for _ = 1, 5 do frame() end
eq(commands(), "login Amy pw2", "a failed login isn't remembered")
ok(said("Couldn't log in: "), "failure in chat"); eq(M().current, "Zed", "current kept"); eq(M().asked, nil, "not stuck")
answer = true

-- the room is left while the login waits: done the single player way
sent = {}; click("Amy"); gameType = 0; for _ = 1, 5 do frame() end
eq(commands(), SOLO:format("Amy pw2"), "left the room meanwhile"); eq(M().current, "Amy", "left the room: switched")
gameType, sent = 1, {}; click("Zed"); for _ = 1, 5 do frame() end; eq(M().current, "Zed", "back in a room")

-- in a room: spectate, wait for the server, log in
gameType, sent, specWorks, me.spectator = 1, {}, false, false
click("Amy"); ok(shows("Logging in as Amy..."), "text while waiting to spectate"); for _ = 1, 20 do frame() end
eq(commands(), "spec", "waits for the server"); eq(sent[1][2], 1, "spec is sent to the server")
me.spectator = true; for _ = 1, 5 do frame() end
eq(commands(), "spec, login Amy pw2, rememberme", "room: spectate, login, remember")
sent = {}; click("Zed"); for _ = 1, 5 do frame() end
eq(commands(), "login Zed Pa^ss%1!, rememberme", "already spectating: no spec")
sent = {}; me.spectator = false; click("Amy"); for _ = 1, 5 do frame() end; eq(commands(), "spec", "no answer yet")
now = now + 4; for _ = 1, 5 do frame() end; eq(commands(), "spec, login Amy pw2, rememberme", "tried anyway after the wait")
sent, me.spectator = {}, true; clickIcon("arrowright.tga"); wait(); eq(commands(), "login Zed Pa^ss%1!, rememberme", "a click on the row's icon logs in")
local mark, zedName, other = findIcon("checkmark.tga"), find("Zed"), find("Amy"); ok(mark and not findIcon("checkmark.tga", 2), "one checkmark")
ok(mark and math.abs(mark.pos.y + mark.size.h / 2 - zedName.pos.y - zedName.size.h / 2) < 1, "on the account logged in"); ok(mark and mark.pos.x + mark.size.w <= zedName.pos.x and zedName.pos.x == other.pos.x, "names lined up")
local use = findIcon("arrowright.tga"); ok(use and use.size.h == use.size.w * 2, "arrow in its own shape")
local name = find("Amy"); ok(use and name and name.pos.x >= use.pos.x + use.size.w, "name right of the icon")
local fh
for _, n in ipairs({ "arrowright.tga", "edit.tga", "trash.tga", "checkmark.tga", "locked.tga" }) do fh = REAL_OPEN(DATA .. "/textures/menu/general/buttons/" .. n, "rb"); ok(fh, "game icon exists: " .. n); if fh then fh:close() end end
gameType, specWorks = 0, true

-- the account logged in: nothing sent, unless the game's menu logged it out
gameType, me.spectator, nick, sent = 1, false, "[tag]Zed", {}
eq(M().current, "Zed", "on Zed"); click("Zed"); ok(shows("Logged in as Zed") and quiet(), "no message"); wait()
eq(#sent, 0, "already logged in: nothing sent"); eq(me.spectator, false, "still playing"); eq(M().asked, nil, "already logged in: not stuck")
me.spectator, nick = true, ""; click("Zed"); wait(); eq(commands(), "login Zed Pa^ss%1!, rememberme", "logged out in the game's menu: logs in")
me, sent = nil, {}; click("Amy"); wait(); eq(commands(), "login Amy pw2, rememberme", "a room's password prompt: no spectating, no wait")
me = { spectator = true }; click("Zed"); wait(); quiet()
-- > in a password: the game would cut the command there and write a file named after the rest
sent = {}; local amy = M().accounts[1]; amy.pass = "~a>#b'&>"; click("Amy"); wait()
local hidden3 = "\239\191\190" .. "\227\184\128" .. "\239\187\191" -- U+FFFE, U+3E00, U+FEFF
eq(commands(), "login Amy ~a" .. hidden3 .. "#b'&" .. hidden3 .. ", rememberme", "> hidden from the game's parser, the rest as it is")
eq(amy.pass, "~a>#b'&>", "saved as typed"); eq(M().current, "Amy", "logged in with >")
amy.pass = "pw2"; click("Zed"); wait(); quiet()
gameType, nick = 0, "[tag]Current"

-- a name that's saved already: asks first, Cancel goes back to what was typed
click("Add account"); typeText("aMY"); key(13); typeText("other"); key(13)
ok(shows("Amy is already saved. Replace it?") and not shows("Username"), "asks before replacing"); eq(M().accounts[1].pass, "pw2", "nothing replaced yet")
click("BUTTONCANCEL"); ok(shows("Add account") and shows("Username"), "back in the form"); eq(fieldText(1), "aMY", "typed name kept"); eq(fieldText(2), "other", "typed password kept"); eq(TB_MENU_INPUT_ISACTIVE, true, "ready to type")
key(27); eq(M().overlay, nil, "Esc closes it"); eq(M().accounts[1].name .. M().accounts[1].pass, "Amypw2", "old one kept")
click("Add account"); typeText("aMY"); key(13); typeText("other"); key(13); hidden("other", "typed password while asking"); click("BUTTONCONTINUE")
eq(#M().accounts, 2, "replaced, not doubled"); eq(M().accounts[1].name .. M().accounts[1].pass, "aMYother", "replaced"); ok(quiet(), "replaced: no message")
clickIcon("edit.tga"); for _ = 1, 3 do key(8) end typeText("Zed"); key(13); key(13); ok(shows("Zed is already saved"), "rename onto another asks"); click("BUTTONCANCEL"); ok(shows("Edit account"), "back in the edit form")
for _ = 1, 3 do key(8) end typeText("Amy"); key(13); for _ = 1, 5 do key(8) end typeText("pw2"); key(13); eq(M().overlay, nil, "own name in other letters: not asked"); eq(#M().accounts, 2, "both there")
eq(M().accounts[1].name .. M().accounts[1].pass, "Amypw2", "renamed back")

-- edit, remove
clickIcon("edit.tga"); ok(shows("Edit account"), "edit form"); ok(shows("Amy"), "name filled in"); ok(shows("***") and not shows("pw2"), "saved password as stars")
click("Show"); ok(shows("pw2"), "Show reveals the saved one"); key(13); eq(M().accounts[1].pass, "pw2", "unchanged password kept")
clickIcon("edit.tga"); key(13); typeText("x"); key(13); eq(M().accounts[1].pass, "pw2x", "edited from the saved one")
clickIcon("edit.tga"); key(13); for _ = 1, 4 do key(8) end key(13); ok(shows("Fill in both fields"), "emptied password refused"); key(27)
clickIcon("trash.tga"); ok(shows("Remove Amy from the list?"), "asks first"); click("BUTTONCANCEL"); eq(#M().accounts, 2, "kept on cancel")
clickIcon("trash.tga"); click("BUTTONCONTINUE"); eq(#M().accounts, 1, "removed"); ok(not dat():find("Amy"), "gone from the file"); ok(quiet(), "removed: no message")

-- questions: Enter and Esc answer them, and the game never sees either key
local function taken(k) if not TB_MENU_INPUT_ISACTIVE then return false end; UIElement.handleKeyDown(k); return TB_MENU_INPUT_ISACTIVE and UIElement.handleKeyUp(k) == 1 end
local function strays() local n = 0 for _, e in ipairs(UIKeyboardHandler) do if e.destroyed then n = n + 1 end end return n end
click("Add account"); typeText("Gone"); key(13); typeText("g"); key(13); eq(#M().accounts, 2, "one to remove")
clickIcon("trash.tga"); ok(shows("Remove Gone from the list?"), "asks"); ok(taken(27), "Esc taken"); eq(M().overlay, nil, "Esc cancels"); eq(#M().accounts, 2, "Esc: kept"); eq(TB_MENU_INPUT_ISACTIVE, false, "Esc: keys free"); eq(strays(), 0, "Esc: no dead field")
clickIcon("trash.tga"); frame(); UIElement.handleMouseDn(1, 5, 5); UIElement.handleMouseUp(1, 5, 5); frame(); ok(taken(13), "Enter taken, also after a click beside the question"); eq(M().overlay, nil, "Enter closes it"); eq(#M().accounts, 1, "Enter: removed"); eq(TB_MENU_INPUT_ISACTIVE, false, "Enter: keys free"); eq(strays(), 0, "Enter: no dead field")
click("Add account"); typeText("zed"); key(13); typeText("new"); key(13); ok(shows("Zed is already saved"), "the form's Enter only opens the question"); eq(M().accounts[1].pass, "Pa^ss%1!", "not replaced by the same Enter")
key(27); eq(fieldText(1), "zed", "Esc: back in the form"); eq(TB_MENU_INPUT_ISACTIVE, true, "and typing"); key(27); eq(M().overlay, nil, "Esc again closes the form"); eq(TB_MENU_INPUT_ISACTIVE, false, "keys free")

-- reload: one window, accounts read back; unreadable lines survive a save
f = io.open(DAT, "a"); f:write("broken line here\n"); f:close()
run()
eq(#UIElementManager, before + 1, "one window after a reload"); eq(M().accounts[1].pass, "Pa^ss%1!", "read back")
ok(said("Couldn't read 1 saved"), "unreadable line reported")
-- the scroll bar comes with the ninth account
local function right() frame(); local e, l = findIcon("trash.tga"), findIcon("locked.tga"); return e.pos.x + e.size.w - l.pos.x - l.size.w end
local listed = M().accounts
for i = 1, 7 do listed[#listed + 1] = { name = "Fill" .. i, pass = "p" } end
HOOKS.login.account_manager(true); ok(find("Zed") and find("Fill7") and find("Fill7").displayed, "8 rows fit"); eq(#UIScrollbarHandler, 0, "no scroll bar for 8"); eq(math.abs(right()) < 5, true, "row buttons under the lock")
listed[#listed + 1] = { name = "Fill8", pass = "p" }
HOOKS.login.account_manager(true); eq(#UIScrollbarHandler, 1, "scroll bar for 9"); ok(right() < -10, "room for it")
for _ = 1, 8 do table.remove(listed) end
for i = 1, 30 do table.insert(M().accounts, { name = ("User%02d"):format(i), pass = "p" .. i }) end
click("Add account"); typeText("Last"); key(13); typeText("q"); key(13)
ok(dat():find("broken line here", 1, true), "unreadable line kept"); eq(#M().accounts, 32, "all kept")

-- scrolling: every row drawn stays inside the list
local function rowsInside(what)
    frame()
    local n, bad = 0, 0
    for _, e in ipairs(UIVisualManager[HUB]) do
        if type(e.str) == "string" and (e.str:find("^User%d") or e.str == "Last" or e.str == "Zed") and e.displayed then
            n = n + 1
            local top = find("Account Manager").pos.y + 66
            local bottom = find("Add account").pos.y
            if e.pos.y < top - 1 or e.pos.y + e.size.h > bottom then bad = bad + 1 end
        end
    end
    ok(n >= 5 and bad == 0, what .. ": " .. n .. " rows, " .. bad .. " outside"); return n
end
rowsInside("top"); ok(find("Last"), "first row"); ok(not find("Zed"), "last row not shown at the top")
local r = find("User03"); UIElement.handleMouseHover(r.pos.x + 5, r.pos.y + 5)
for _ = 1, 60 do UIElement.handleMouseDn(4, 0, -1); frame() end
rowsInside("scrolled"); ok(find("Zed"), "last row reached by the wheel")
f1(); HOOKS.login.account_manager(true); ok(not shows("User03") and not shows("Add account"), "rebuilt while hidden: stays hidden"); f1(); rowsInside("rebuilt while hidden, then shown"); ok(shows("Add account"), "buttons back")

-- master password: set
local function save3(...) for i, text in ipairs({ ... }) do typeText(text); key(13) end end
clickIcon("locked.tga"); ok(shows("Set a master password"), "master form"); ok(shows("If you forget it"), "warns")
save3("long words here", "other"); wait(); ok(shows("aren't the same"), "different repeat refused"); ok(not shows("long words here") and not shows("other"), "both as stars")
click("Show", 2); ok(shows("other") and not shows("long words here"), "the repeat's own Show"); click("Show"); ok(shows("long words here") and shows("other"), "and the first one's"); click("Hide", 2); ok(shows("long words here") and not shows("other"), "hidden again on its own"); eq(TB_MENU_INPUT_ISACTIVE, true, "still typing"); ok(not M().vault, "not set")
key(27); eq(M().overlay, nil, "Esc closes the master form")
clickIcon("locked.tga"); key(13); key(13); wait(); ok(shows("Fill in both fields"), "empty master refused"); key(27)
clickIcon("locked.tga"); typeText("long words here"); ok(not shows("long words here"), "master drawn as stars"); key(13); typeText("long words here"); key(13)
ok(shows("Saving..."), "says it's busy"); key(13); wait(); eq((chat[1] or ""):find("longer"), nil, "long enough: no tip"); ok(said("Master password set"), "set"); eq(M().overlay, nil, "master form closed")
ok(lockTip("Change the master password"), "tooltip while on"); eq(lockAlpha(), 1, "lock bright while on")
local sealed = dat()
ok(sealed:find("\nlocked %d+ %x+ %x+ %x+ %x+\n"), "encrypted line"); ok(not sealed:find("Zed") and not sealed:find("User03"), "names encrypted too"); ok(not sealed:find("broken line", 1, true), "unreadable line encrypted too"); eq(backup(), sealed .. "# complete\n", "same in the backup")
hidden("long words here", "master password"); hidden("Pa^ss%1!", "account behind the master password"); hidden(M().vault.key, "key")
click("Add account"); typeText("Later"); key(13); typeText("lpw"); key(13); ok(dat() ~= sealed and dat():find("\nlocked "), "still encrypted after adding")
eq(dat():match("locked %d+ (%x+)"), sealed:match("locked %d+ (%x+)"), "same salt"); ok(dat():match("locked %d+ %x+ (%x+)") ~= sealed:match("locked %d+ %x+ (%x+)"), "new nonce on every save")

-- reload: locked
local count = #M().accounts
run(); eq(#M().accounts, 0, "nothing loaded while locked"); ok(shows("The list is locked") and shows("Logged in as"), "locked list, login state above it"); eq(M().overlay, nil, "no popup"); eq(TB_MENU_INPUT_ISACTIVE, true, "ready to type")
local function wipe() for _ = 1, 20 do key(8) end end
local function mouse(e) frame(); local x, y = e.pos.x + e.size.w / 2, e.pos.y + e.size.h / 2; UIElement.handleMouseHover(x, y); UIElement.handleMouseDn(1, x, y); UIElement.handleMouseUp(1, x, y); frame() end
local function field() for _, e in ipairs(UIVisualManager[HUB]) do if e.textfieldstr then return e end end end
local function deadFields() local n = 0 for _, e in ipairs(UIKeyboardHandler) do if e.destroyed then n = n + 1 end end return n end
-- the real key: a focused field takes it, else it goes to every script
local function pressF1() if TB_MENU_INPUT_ISACTIVE then UIElement.handleKeyDown(282) end; if not (TB_MENU_INPUT_ISACTIVE and UIElement.handleKeyUp(282) == 1) then f1() end end
local file = dat()
key(13); wait(); ok(shows("The list is locked") and M().locked, "Enter on an empty field does nothing"); eq(TB_MENU_INPUT_ISACTIVE, true, "still typing")
typeText("wrong"); ok(not shows("wrong") and shows("*****"), "drawn as stars"); click("Show"); ok(shows("wrong"), "Show"); click("Hide"); ok(not shows("wrong"), "Hide"); eq(TB_MENU_INPUT_ISACTIVE, true, "still typing after Show")
key(13); ok(shows("Unlocking...") and not shows("The list is locked"), "busy text, in the same place"); wait()
ok(shows("Wrong password"), "wrong password"); ok(M().locked, "still locked"); eq(TB_MENU_INPUT_ISACTIVE, true, "typing goes on"); eq(fieldText(1), "wrong", "text kept to check it")
ok(not find("Zed") and not findIcon("edit.tga"), "no rows"); ok(not shows("Add account") and not findIcon("locked.tga", 2), "buttons hidden while locked"); eq(dat(), file, "file untouched while locked")

-- the field gives the keyboard back
key(27); frame(); eq(TB_MENU_INPUT_ISACTIVE, false, "Esc: keys go to the game"); ok(shows("Wrong password"), "Esc: field still there")
mouse(field()); eq(TB_MENU_INPUT_ISACTIVE, true, "a click on the field takes them"); typeText("!"); eq(fieldText(1), "wrong!", "and typing goes on")
UIElement.handleMouseDn(1, 5, 5); UIElement.handleMouseUp(1, 5, 5); frame(); eq(TB_MENU_INPUT_ISACTIVE, false, "a click elsewhere gives them back")
mouse(field()); pressF1(); frame(); ok(not shows("Wrong password") and not shows("Account Manager"), "F1 hides while typing"); eq(TB_MENU_INPUT_ISACTIVE, false, "F1: keys go to the game")
pressF1(); ok(shows("Wrong password") and not shows("Add account"), "F1 shows it, buttons stay hidden"); eq(TB_MENU_INPUT_ISACTIVE, false, "and doesn't take the keys"); eq(field().keyboard and true or false, false, "nor looks like it")
mouse(field()); eq(TB_MENU_INPUT_ISACTIVE, true, "typing works after F1"); eq(fieldText(1), "wrong!", "text kept")
HOOKS.login.account_manager(true); eq(fieldText(1), "wrong!", "a login elsewhere keeps the typed text"); eq(TB_MENU_INPUT_ISACTIVE, true, "and the cursor")
run(); ok(shows("The list is locked"), "reload while typing"); eq(fieldText(1), "", "empty again"); eq(deadFields(), 0, "no dead field left by a reload"); ACCOUNT_MANAGER.quit(); eq(TB_MENU_INPUT_ISACTIVE, false, "quit while typing: keys go to the game"); eq(deadFields(), 0, "no dead field")
run(); key(27); ACCOUNT_MANAGER.quit(); eq(deadFields(), 0, "quit without typing: no dead field"); eq(TB_MENU_INPUT_ISACTIVE, false, "keys free"); run()

typeText("long words here"); key(27); click("Unlock"); ok(shows("Unlocking..."), "the button too"); pressF1(); wait(); eq(M().locked, nil, "hidden while it works: unlocked"); ok(not shows("Add account") and not shows("User03"), "and stays hidden"); pressF1(); ok(shows("Add account"), "shown again"); eq(deadFields(), 0, "no dead field after unlocking")
chat = {}; run(); typeText(" long words here "); key(13); wait(); eq(M().locked, nil, "unlocked"); eq(#M().accounts, count, "all accounts back"); eq(M().overlay, nil, "no popup")
eq(TB_MENU_INPUT_ISACTIVE, false, "unlocked: keys go to the game"); eq(deadFields(), 0, "no dead field after Enter")
local zed for _, a in ipairs(M().accounts) do if a.name == "Zed" then zed = a end end; eq(zed and zed.pass, "Pa^ss%1!", "password back"); ok(not shows("The list is locked"), "list shown"); ok(shows("Add account") and findIcon("locked.tga"), "buttons back")
hidden("Pa^ss%1!", "unlocked"); hidden("long words here", "unlocked master")
clickIcon("edit.tga"); ok(shows("Edit account"), "unlocked: edit opens at once"); eq(fieldText(1), "Last", "name filled in"); eq(fieldText(2), "q", "saved password filled in")
key(27); eq(M().overlay, nil, "edit form closes")
gameType, me.spectator, sent = 1, true, {}; click("Last"); if M().overlay then click("BUTTONCONTINUE") end; wait(); eq(commands(), "login Last q, rememberme", "login after unlocking"); gameType = 0

-- change it, a file that can't be written, turn it off
clickIcon("locked.tga"); ok(shows("Change the master password"), "change form"); eq(fieldText(3), nil, "no current password asked"); key(27)
clickIcon("locked.tga"); save3("", ""); chat = {}; local open = Files.Open; Files.Open = function() return {} end; wait(); Files.Open = open
ok(said("Couldn't write"), "write error, and nothing about turning it off"); eq(lockAlpha(), 1, "lock still bright"); ok(M().vault, "master password kept when the file can't be written")
clickIcon("locked.tga"); save3("second one", "second one"); wait(); ok(said("Master password set"), "changed"); chat = {}
run(); typeText("long words here"); key(13); wait(); ok(shows("Wrong password"), "old one no longer works"); wipe(); typeText("second one"); key(13); wait(); eq(#M().accounts, count, "new one works"); ok(said("Couldn't read 1 saved"), "reported on every load")
clickIcon("locked.tga"); save3("", ""); wait(); ok(said("Master password turned off"), "turned off"); ok(lockAlpha() < 0.5, "lock dimmed again"); ok(not dat():find("\nlocked ") and dat():find("Zed ", 1, true), "plain list again")
run(); eq(M().overlay, nil, "no question without a master password"); eq(#M().accounts, count, "all there")

-- damaged file, forgotten password
chat = {}; clickIcon("locked.tga"); save3("abc", "abc"); wait(); ok(said("Master password set, a longer one is safer"), "short one: set, with a tip"); ok(M().vault, "and used"); local good = dat()
local bad = good:gsub("(locked %d+ %x+ %x+ )(%x)", function(a, c) return a .. (c == "0" and "1" or "0") end); ok(bad ~= good, "damaged")
f = io.open(DAT, "w"); f:write(bad); f:close()
run(); typeText("abc"); key(13); wait(); ok(shows("Wrong password"), "changed file refused")
do -- layout: one column, all centered
    frame(); local title, lock, line, entry, button, link = find("Account Manager"), findIcon("locked.tga"), find("Wrong password"), field(), find("Unlock"), find("Forgot it?")
    local middle = title.pos.x + title.size.w / 2
    for i, e in ipairs({ lock, line, button, link }) do ok(math.abs(e.pos.x + e.size.w / 2 - middle) < 1, "centered: " .. i) end
    local stack = { lock, line, entry, button, link, find("F1 shows/hides window") }
    for i = 2, #stack do ok(stack[i].pos.y >= stack[i - 1].pos.y + stack[i - 1].size.h, "below the one before: " .. i) end
    -- the panel: the window's red darkened by 0.15
    for _, text in ipairs({ "Unlock", "Show" }) do ok(find(text).bgColor[1] - TB_MENU_DEFAULT_BG_COLOR[1] * 0.85 > 0.08, text .. " stands out on the panel") end
    eq(link.uiColor[4], 0.75, "link dimmed"); UIElement.handleMouseHover(middle, link.pos.y + 9); frame(); eq(link.uiColor[4], 1, "brighter under the mouse"); UIElement.handleMouseHover(1, 1); frame(); eq(link.uiColor[4], 0.75, "dimmed again")
end
click("Forgot it?"); ok(shows("Delete the locked list"), "asks before deleting"); click("BUTTONCANCEL"); eq(dat(), bad, "kept on cancel"); eq(TB_MENU_INPUT_ISACTIVE, true, "back in the field"); eq(fieldText(1), "abc", "text kept")
click("Forgot it?"); key(27); eq(dat(), bad, "Esc keeps it"); eq(TB_MENU_INPUT_ISACTIVE, true, "Esc: back in the field"); eq(fieldText(1), "abc", "Esc: text kept")
click("Unlock"); click("Forgot it?"); eq(M().overlay, nil, "not while it unlocks"); wait()
click("Forgot it?"); click("BUTTONCONTINUE"); ok(shows("No accounts yet"), "new list"); ok(not dat():find("\nlocked "), "locked list gone"); eq(M().locked, nil, "not locked"); eq(TB_MENU_INPUT_ISACTIVE, false, "keys free"); eq(deadFields(), 0, "no dead field")
click("Add account"); typeText("Fresh"); key(13); typeText("f"); key(13); eq(#M().accounts, 1, "works again")

-- a save that was cut off is finished from the backup, only then
do
    local whole, saved = dat(), backup(); eq(saved, whole .. "# complete\n", "backup of a plain list"); ok(whole:find("Fresh "), "with the account")
    for _, size in ipairs({ 0, 1, 40, #whole - 1 }) do
        put(DAT, whole:sub(1, size)); run(); eq(#M().accounts, 1, "cut off after " .. size .. " bytes: read"); eq(#M().unread, 0, "nothing unread"); eq(dat(), whole, "and written")
    end
    put(DAT, whole .. "Other 00\n"); run(); eq(#M().accounts, 2, "another list is left alone"); eq(#dat(), #whole + 9, "file untouched")
    put(DAT, whole:sub(1, 40)); put(BACKUP, saved:sub(1, -5)); run(); eq(#M().accounts, 0, "a backup cut off itself isn't used"); eq(dat(), whole:sub(1, 40), "file untouched")
    put(DAT, saved); run(); eq(#M().accounts, 1, "the backup put in place by hand"); eq(#M().unread, 0, "nothing unread")
    -- the backup can't be written, or not all of it: accounts.dat stays
    chat = {}; put(DAT, whole); local open = Files.Open
    for what, broken in pairs({ closed = function() return {} end, cut = function(...) local f = open(...); f.writeLine = function() end; return f end }) do
        Files.Open = function(path, mode) return (path == BACKUP and mode and broken or open)(path, mode) end
        click("Add account"); typeText(what); key(13); typeText("x"); key(13); Files.Open = open
        ok(said("Couldn't write"), what .. " backup: says so"); eq(dat(), whole, what .. " backup: list untouched")
    end
    put(BACKUP, saved); run()
end

-- a graphics reload loads every icon again; killed ones are left out
LOADED = {}; call_hook("resolution_changed"); frame()
local again = 0 for _, l in ipairs(LOADED) do if l[2] then again = again + 1 end end
local live = 0 for e in pairs(IMAGES) do if not e.destroyed and IMAGES[e] and e.parent then live = live + 1 end end
eq(again, #LOADED, "reloaded without unloading"); eq(again, 3 * #M().accounts + 1, "the rows' icons and the lock"); ok(again <= live, "only live icons")

-- the folder: the loaded file's own, also beside a copy in am/
local function addIn(folder, what)
    run(folder .. "am.lua"); eq(M().folder, folder, what); eq(#M().accounts, 0, what .. ": its own list")
    click("Add account"); typeText("Moved"); key(13); typeText("m"); key(13)
    local fh = io.open(folder .. "accounts.dat", "rb"); ok(fh and fh:read("*a"):find("Moved "), what .. ": saved there"); if fh then fh:close() end
end
local exists, folders = Files.Exists, get_folders
get_folders = function() error("searched") end
addIn("renamed/", "renamed, beside am/")
run("renamed\\am.lua"); eq(M().folder, "renamed/", "typed with a backslash")
run(); eq(M().folder, "am/", "am/ again"); eq(#M().accounts, 1, "am/ again: its own list"); ok(not dat():find("Moved"), "am/ list untouched")
-- a path too long for Lua to tell: searched, also one level down
get_folders = function(dir) if dir == "data/script" then return { ".git", "a", "zips" } elseif dir == "data/script/zips" then return { "x", LONG } end return {} end
Files.Exists = function(path) return path:find("^zips/" .. LONG .. "/") ~= nil end
addIn("zips/" .. LONG .. "/", "path too long")
Files.Exists, get_folders = exists, folders
run()

-- a file is missing: says so, the open window and the list stay as they are
do
    local list, open = dat(), ACCOUNT_MANAGER; chat = {}
    Files.Exists = function(path) return path ~= "am/ui/list.lua" and exists(path) end; run(); Files.Exists = exists
    ok(said("Some files are missing"), "missing file: says so"); eq(ACCOUNT_MANAGER, open, "the open one stays"); eq(#UIElementManager, before + 1, "no second window"); eq(dat(), list, "list untouched")
end

-- quit
click("Add account"); ACCOUNT_MANAGER.quit()
eq(ACCOUNT_MANAGER, nil, "global cleared"); eq(#UIElementManager, before, "no elements left"); eq(TB_MENU_INPUT_ISACTIVE, false, "keyboard free")
for e, t in pairs(HOOKS) do ok(not t.account_manager, "hook left: " .. e) end
return passed, failed
