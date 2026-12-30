-- Switching accounts: spectate if in a room, log in, make the game remember it

---@type AccountManager
local Manager = ...
local Window = Manager.Window

local SPECTATE_WAIT = 3 -- seconds, then the login is tried anyway
-- The game cuts a command at > and writes a file named after the rest. It finds none in these three characters (swap the
-- byte order, > swapped, swap back), and makes them > again before it logs in
local HIDDEN_GREATER = "\239\191\190\227\184\128\239\187\191"

---@class Login
local Login = {}

---@return boolean
local function inRoom()
    return get_world_state().game_type == 1
end

---At a room's password prompt nobody is listed yet. Not the HUD's own list: a hidden HUD empties it
---@return boolean in a room's queue: the server doesn't change a player's account
local function mustSpectate()
    if not inRoom() then return false end
    local me = get_current_netid()
    for i = 1, #get_bouts() do
        local player = get_bout_info(i - 1)
        if player and player.netid == me then return true end
    end
    return false
end

---@param command string
local function runSilently(command)
    runCmd(command, false, CMD_ECHO_FORCE_DISABLED)
end

---The game only takes /login in a room. A /connect to port 0 fails at once, but leaves the game in room mode until a
---new free play game starts
---@param account SavedAccount
local function sendLogin(account)
    local solo = not inRoom()
    if solo then runSilently("connect 127.0.0.1 0") end
    Manager.loggedIn = nil -- set by the login hook during the command
    -- silent: the password would show in chat
    runSilently("login " .. account.name .. " " .. account.pass:gsub(">", HIDDEN_GREATER))
    -- without this the login only lasts until the next server
    if Manager.loggedIn then runSilently("rememberme") end
    if solo then start_new_game() end
end

---@param account SavedAccount
local function switchTo(account)
    Manager.asked = account
    Window.setStatus("Logging in as " .. account.name .. "...")
    local waitEnd
    if mustSpectate() then
        runCmd("spec", true)
        waitEnd = os.clock_real() + SPECTATE_WAIT
    end
    -- the game stands still until the server answers
    Window.afterDraw(function()
        sendLogin(account)
        Manager.asked = nil
        if Manager.loggedIn then return end
        Window.showLoggedIn()
        -- not in the login hook: chat is silenced then
        Manager.say(Manager.loggedIn == false and "Couldn't log in: wrong password or no connection"
            or "The game didn't take the login, try again", COLORS.RED)
    end, function()
        return waitEnd and os.clock_real() < waitEnd and mustSpectate()
    end)
end

---@param account SavedAccount
function Login.start(account)
    if Manager.asked or Manager.overlay then return end
    local name, current = account.name:lower(), Manager.current
    -- already on it. The game's name too: after a logout in its menu, Manager.current is out of date
    if name == current:lower() and name == PlayerInfo.Get().username:lower() then return end
    if current == "" or Manager.Storage.find(current) then return switchTo(account) end
    Manager.Dialogs.ask(current .. " isn't in the list, and the game will forget its password. Switch to " ..
        account.name .. " anyway?", function() switchTo(account) end)
end

return Login
