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
local SCRIPT_REL, DAT = "account_manager/account_manager.lua", "account_manager/accounts.dat"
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
local answer, sent, silenced = true, {}, nil
local gameType, now = 0, 100
me, specWorks = { spectator = false }, true
QueueList = { getCurrentPlayerInfo = function() return me end }
get_world_state = function() return { game_type = gameType } end
os.clock_real = function() return now end
local function commands() local t = {} for i, c in ipairs(sent) do t[i] = c[1]:gsub("%s+$", "") end return table.concat(t, ", ") end
local deaf, connectSilenced = false, nil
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
local function run() -- the key made quickly: how it's made is checked on its own
    local h = assert(io.open(SCRIPT_REL, "r")); local code = h:read("*a"); h:close()
    local n, m; code, n = code:gsub("MIN_ROUNDS = 1000", "MIN_ROUNDS = 5"); code, m = code:gsub("UNLOCK_TIME = 1 ", "UNLOCK_TIME = 0 ")
    assert(n == 1 and m == 1); assert(loadstring(code, "@account_manager.lua"))() end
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
f1(); ok(not shows("Click an account") and not shows("Add account"), "F1 hides"); f1(); ok(shows("Click an account") and shows("Add account") and shows("F1 shows/hides window"), "F1 shows")
click("Add account"); f1(); ok(shows("Username") and shows("Click an account"), "F1 does nothing while a form is open"); key(27); eq(M().overlay, nil, "form closed")

-- add by keyboard: name, Tab, password, Enter
click("Add account"); ok(shows("Username"), "form opens")
typeText("Zed"); key(9); typeText("Pa^ss%1"); frame()
ok(not shows("Pa^"), "password hidden"); ok(shows("*******"), "stars drawn")
click("Show"); ok(shows("Pa^ss%1"), "password shown after Show"); ok(find("Hide"), "Hide after Show"); eq(TB_MENU_INPUT_ISACTIVE, true, "still typing after Show")
typeText("!"); key(13)
eq(#M().accounts, 1, "saved by Enter"); eq(M().accounts[1].pass, "Pa^ss%1!", "password text")
eq(M().overlay, nil, "form closed"); eq(TB_MENU_INPUT_ISACTIVE, false, "keyboard released")
ok(shows("Saved Zed"), "saved message"); ok(not dat():find("Pa^ss", 1, true), "password not readable in the file")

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
ok(shows("Couldn't log in as Amy"), "single player: failure text"); eq(M().current, "Zed", "single player: current kept"); answer = true
sent = {}; deaf = true; click("Amy"); for _ = 1, 5 do frame() end
ok(shows("didn't take the login"), "no answer reported"); eq(gameType, 0, "no answer: free play again"); eq(M().asked, nil, "no answer: not stuck"); deaf = false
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
ok(shows("Couldn't log in as Amy"), "failure text"); eq(M().current, "Zed", "current kept"); eq(M().asked, nil, "not stuck")
answer = true

-- the room is left while the login waits: done the single player way
sent = {}; click("Amy"); gameType = 0; for _ = 1, 5 do frame() end
eq(commands(), SOLO:format("Amy pw2"), "left the room meanwhile"); eq(M().current, "Amy", "left the room: switched")
gameType, sent = 1, {}; click("Zed"); for _ = 1, 5 do frame() end; eq(M().current, "Zed", "back in a room")

-- in a room: spectate, wait for the server, log in
gameType, sent, specWorks, me.spectator = 1, {}, false, false
click("Amy"); ok(shows("Spectating first..."), "spectating text"); for _ = 1, 20 do frame() end
eq(commands(), "spec", "waits for the server"); eq(sent[1][2], 1, "spec is sent to the server")
me.spectator = true; for _ = 1, 5 do frame() end
eq(commands(), "spec, login Amy pw2, rememberme", "room: spectate, login, remember")
sent = {}; click("Zed"); for _ = 1, 5 do frame() end
eq(commands(), "login Zed Pa^ss%1!, rememberme", "already spectating: no spec")
sent = {}; me.spectator = false; click("Amy"); for _ = 1, 5 do frame() end; eq(commands(), "spec", "no answer yet")
now = now + 4; for _ = 1, 5 do frame() end; eq(commands(), "spec, login Amy pw2, rememberme", "tried anyway after the wait")
sent, me.spectator = {}, true; clickIcon("login.tga", 2); wait(); eq(commands(), "login Zed Pa^ss%1!, rememberme", "a click on the row's icon logs in")
local use = findIcon("login.tga", 2); eq(use and IMAGES[use], "account_manager/textures/login.tga", "login icon path")
local name = find("Zed"); ok(use and name and name.pos.x >= use.pos.x + use.size.w, "name right of the icon")
local fh = REAL_OPEN(REPO .. "textures/login.tga", "rb"); ok(fh, "login icon exists"); if fh then fh:close() end
for _, n in ipairs({ "edit.tga", "trash.tga" }) do fh = REAL_OPEN(DATA .. "/textures/menu/general/buttons/" .. n, "rb"); ok(fh, "game icon exists: " .. n); if fh then fh:close() end end
gameType, specWorks = 0, true

-- edit (rename onto another), remove
clickIcon("edit.tga"); ok(shows("Edit account"), "edit form"); ok(shows("Amy"), "name filled in"); ok(shows("***") and not shows("pw2"), "saved password as stars")
click("Show"); ok(shows("pw2"), "Show reveals the saved one"); key(13); eq(M().accounts[1].pass, "pw2", "unchanged password kept"); ok(shows("Saved Amy"), "saved message")
clickIcon("edit.tga"); key(13); typeText("x"); key(13); eq(M().accounts[1].pass, "pw2x", "edited from the saved one")
clickIcon("edit.tga"); key(13); for _ = 1, 4 do key(8) end key(13); ok(shows("Fill in both fields"), "emptied password refused"); key(27)
clickIcon("trash.tga"); ok(shows("Remove Amy from the list?"), "asks first"); click("BUTTONCANCEL"); eq(#M().accounts, 2, "kept on cancel")
clickIcon("trash.tga"); click("BUTTONCONTINUE"); eq(#M().accounts, 1, "removed"); ok(not dat():find("Amy"), "gone from the file")

-- reload: one window, accounts read back; unreadable lines survive a save
f = io.open(DAT, "a"); f:write("broken line here\n"); f:close()
run()
eq(#UIElementManager, before + 1, "one window after a reload"); eq(M().accounts[1].pass, "Pa^ss%1!", "read back")
ok(shows("Couldn't read 1 saved"), "unreadable line reported")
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
            local top = find("Click an account to log in").pos.y + 36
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
click("Master password"); ok(shows("Set a master password"), "master form"); ok(shows("If you forget it"), "warns")
save3("long words", "other"); wait(); ok(shows("aren't the same"), "different repeat refused"); ok(not M().vault, "not set")
key(27); eq(M().overlay, nil, "Esc closes the master form")
click("Master password"); key(13); key(13); wait(); ok(shows("Fill in both fields"), "empty master refused"); key(27)
click("Master password"); typeText("long words"); ok(not shows("long words"), "master drawn as stars"); key(13); typeText("long words"); key(13)
ok(shows("Saving..."), "says it's busy"); key(13); wait(); ok(shows("Master password set"), "set"); eq(M().overlay, nil, "master form closed")
local sealed = dat()
ok(sealed:find("\nlocked %d+ %x+ %x+ %x+ %x+\n"), "encrypted line"); ok(not sealed:find("Zed") and not sealed:find("User03"), "names encrypted too"); ok(sealed:find("broken line here", 1, true), "unreadable line kept beside it")
hidden("long words", "master password"); hidden("Pa^ss%1!", "account behind the master password"); hidden(M().vault.key, "key")
click("Add account"); typeText("Later"); key(13); typeText("lpw"); key(13); ok(dat() ~= sealed and dat():find("\nlocked "), "still encrypted after adding")
eq(dat():match("locked %d+ (%x+)"), sealed:match("locked %d+ (%x+)"), "same salt"); ok(dat():match("locked %d+ %x+ (%x+)") ~= sealed:match("locked %d+ %x+ (%x+)"), "new nonce on every save")

-- reload: locked
local count = #M().accounts
run(); eq(#M().accounts, 0, "nothing loaded while locked"); ok(shows("Unlock the list"), "asks at once"); eq(TB_MENU_INPUT_ISACTIVE, true, "ready to type")
local file = dat()
key(13); wait(); ok(shows("Type your master password"), "empty"); typeText("wrong"); key(13); ok(shows("Unlocking..."), "busy text"); wait()
ok(shows("Wrong password"), "wrong password"); ok(M().locked, "still locked")
key(27); eq(M().overlay, nil, "Esc"); ok(shows("The list is locked"), "locked list"); ok(not find("Zed") and not findIcon("edit.tga"), "no rows")
ok(not shows("Add account") and not shows("Master password"), "buttons hidden while locked"); eq(dat(), file, "file untouched while locked")
f1(); f1(); ok(shows("The list is locked") and not shows("Add account"), "F1: buttons stay hidden while locked")
click("Unlock"); typeText("long words"); key(13); key(27); wait(); ok(M().locked, "Esc while it works: stays locked"); eq(M().overlay, nil, "closed")
click("Unlock"); typeText(" long words "); key(13); wait(); eq(M().locked, nil, "unlocked"); eq(#M().accounts, count, "all accounts back")
local zed for _, a in ipairs(M().accounts) do if a.name == "Zed" then zed = a end end; eq(zed and zed.pass, "Pa^ss%1!", "password back"); ok(not shows("The list is locked"), "list shown"); ok(shows("Add account") and shows("Master password"), "buttons back")
hidden("Pa^ss%1!", "unlocked"); hidden("long words", "unlocked master")
clickIcon("edit.tga"); ok(shows("Edit account"), "unlocked: edit opens at once"); eq(fieldText(1), "Last", "name filled in"); eq(fieldText(2), "q", "saved password filled in")
key(27); eq(M().overlay, nil, "edit form closes")
gameType, me.spectator, sent = 1, true, {}; click("Last"); if M().overlay then click("BUTTONCONTINUE") end; wait(); eq(commands(), "login Last q, rememberme", "login after unlocking"); gameType = 0

-- change it, a file that can't be written, turn it off
click("Master password"); ok(shows("Change the master password"), "change form"); eq(fieldText(3), nil, "no current password asked"); key(27)
click("Master password"); save3("", ""); local open = Files.Open; Files.Open = function() return {} end; wait(); Files.Open = open
ok(shows("Couldn't write"), "write error shown"); ok(M().vault, "master password kept when the file can't be written")
click("Master password"); save3("second one", "second one"); wait(); ok(shows("Master password set"), "changed")
run(); typeText("long words"); key(13); wait(); ok(shows("Wrong password"), "old one no longer works"); key(27); click("Unlock"); typeText("second one"); key(13); wait(); eq(#M().accounts, count, "new one works")
click("Master password"); save3("", ""); wait(); ok(shows("turned off"), "turned off"); ok(not dat():find("\nlocked ") and dat():find("Zed ", 1, true), "plain list again")
run(); eq(M().overlay, nil, "no question without a master password"); eq(#M().accounts, count, "all there")

-- damaged file, forgotten password
click("Master password"); save3("abc", "abc"); wait(); local good = dat()
local bad = good:gsub("(locked %d+ %x+ %x+ )(%x)", function(a, c) return a .. (c == "0" and "1" or "0") end); ok(bad ~= good, "damaged")
f = io.open(DAT, "w"); f:write(bad); f:close()
run(); typeText("abc"); key(13); wait(); ok(shows("Wrong password"), "changed file refused"); key(27)
click("Unlock"); click("Forgot it"); ok(shows("Delete the locked list"), "asks before deleting"); click("BUTTONCANCEL"); eq(dat(), bad, "kept on cancel")
click("Unlock"); click("Forgot it"); click("BUTTONCONTINUE"); ok(shows("No accounts yet"), "new list"); ok(not dat():find("\nlocked "), "locked list gone"); eq(M().locked, nil, "not locked")
click("Add account"); typeText("Fresh"); key(13); typeText("f"); key(13); eq(#M().accounts, 1, "works again")

-- a graphics reload loads every icon again; killed ones are left out
LOADED = {}; call_hook("resolution_changed"); frame()
local again = 0 for _, l in ipairs(LOADED) do if l[2] then again = again + 1 end end
local live = 0 for e in pairs(IMAGES) do if not e.destroyed and IMAGES[e] and e.parent then live = live + 1 end end
eq(again, #LOADED, "reloaded without unloading"); eq(again, 3 * #M().accounts, "the rows' icons"); ok(again <= live, "only live icons")

-- the folder: found one level down when not under its own name, its icons from there
local exists, folders = Files.Exists, get_folders
get_folders = function(dir) if dir == "data/script" then return { ".git", "a", "zips" } elseif dir == "data/script/zips" then return { "x", "am" } end return {} end
Files.Exists = function(path) return path == "zips/am/account_manager.lua" end
run(); click("Add account"); typeText("Moved"); key(13); typeText("m"); key(13)
local fh = io.open("zips/am/accounts.dat", "rb"); ok(fh and fh:read("*a"):find("Moved "), "saved in the found folder"); if fh then fh:close() end
local e = findIcon("login.tga"); eq(e and IMAGES[e], "zips/am/textures/login.tga", "icon from the found folder")
Files.Exists, get_folders = exists, folders
run(); eq(#M().accounts, 1, "own folder first"); ok(not dat():find("Moved"), "own list untouched")

-- quit
click("Add account"); ACCOUNT_MANAGER.quit()
eq(ACCOUNT_MANAGER, nil, "global cleared"); eq(#UIElementManager, before, "no elements left"); eq(TB_MENU_INPUT_ISACTIVE, false, "keyboard free")
for e, t in pairs(HOOKS) do ok(not t.account_manager, "hook left: " .. e) end
return passed, failed
