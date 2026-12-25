-- Switching to an account: spectate in a room, log in, make the game remember it

---@type AccountManager
local Manager = ...
local Window = Manager.Window

local SPECTATE_WAIT = 3 -- seconds for the server to confirm, then the login is tried anyway

---@class Login
local Login = {}

---@return boolean
local function inRoom()
    return get_world_state().game_type == 1
end

---@return boolean in a room and not spectating: the server doesn't change a player's account
local function mustSpectate()
    if not inRoom() then return false end
    local me = QueueList:getCurrentPlayerInfo()
    return not (me and me.spectator)
end

---@param command string
local function runSilently(command)
    runCmd(command, false, CMD_ECHO_FORCE_DISABLED)
end

---The game takes /login only in a room and drops it elsewhere, without a message or the login hook. A /connect to
---port 0 on this PC fails at once, but leaves the game in room mode until a new free play game starts
---@param account SavedAccount
local function sendLogin(account)
    local solo = not inRoom()
    if solo then runSilently("connect 127.0.0.1 0") end
    Manager.loggedIn = nil -- set by the login hook during the command
    -- silent: the password would show in chat and chat logs
    runSilently("login " .. account.name .. " " .. account.pass)
    -- login alone lasts until the next server: joining one logs in with the remembered account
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
        -- not in the login hook: chat is silenced during the command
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
    -- already on it. The game's own name too: after a logout in its menu, Manager.current can be out of date
    if name == current:lower() and name == PlayerInfo.Get().username:lower() then return end
    if current == "" or Manager.Storage.find(current) then return switchTo(account) end
    Manager.Dialogs.ask(current .. " isn't in the list, and the game will forget its password. Switch to " ..
        account.name .. " anyway?", function() switchTo(account) end)
end

return Login
