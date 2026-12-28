-- Account Manager: a list of saved accounts, click one to log in. /ls am/am.lua
-- utils/ encrypts, saves and logs in, ui/ is what's on screen
--
-- accounts.dat and accounts_backup.dat hold the saved logins: never share them. The rest of the folder is safe to share
require("toriui.uielement")

local FILE = "am" -- the script's file and folder

---@param text string
---@param color integer
local function say(text, color)
    echo(("^%02d[AccountManager] ^%02d%s"):format(COLORS.BLOSSOM, color, text))
end

---This file's path from data/script: an error's text starts with the file its function is written in, so this stays
---in the entry file. nil for a path over 40 characters: Lua cuts its start
---@return string?
local function ownPath()
    return (tostring(select(2, pcall(function() error("") end))):match("data/script/(.*):%d+:"))
end

-- This file's own folder. Path too long: look for it in data/script's folders, also one level deeper
---@return string
local function findFolder()
    local path = ownPath()
    if path and Files.Exists(path) then return path:gsub("\\", "/"):match("^.*/") or "" end
    local function has(dir) return Files.Exists(dir .. FILE .. ".lua") end
    if has(FILE .. "/") then return FILE .. "/" end
    for _, name in ipairs(get_folders("data/script") or {}) do
        if not name:match("^%.") then
            if has(name .. "/") then return name .. "/" end
            for _, sub in ipairs(get_folders("data/script/" .. name) or {}) do
                if has(name .. "/" .. sub .. "/") then return name .. "/" .. sub .. "/" end
            end
        end
    end
    return FILE .. "/"
end

---@class SavedAccount
---@field name string
---@field pass string

---What the files share. It's handed to each one and never global: other scripts can read every global
---@class AccountManager
---@field accounts SavedAccount[]
---@field unread string[] lines that couldn't be read, kept as they are
---@field current string the account logged in
---@field asked SavedAccount? the account being switched to
---@field loggedIn boolean? the last login worked, nil: no answer yet
---@field overlay UIElement? the open form or question
---@field vault Vault? the master password's key, nil: not encrypted
---@field locked string? the encrypted list, until it's unlocked
---@field folder string
---@field HOOKS string the hook set
---@field say fun(text: string, color: integer) to chat, never account names: chat can be logged
---@field Crypto Crypto
---@field Storage Storage
---@field Widgets Widgets
---@field Window Window
---@field Dialogs Dialogs
---@field Forms Forms
---@field Login Login
---@field List List
local Manager = {
    accounts = {}, unread = {}, current = "", folder = findFolder(), HOOKS = "account_manager", say = say
}

-- The order matters: files use the earlier ones while they load
local MODULES = {
    { "Crypto", "utils/crypto.lua" },
    { "Storage", "utils/storage.lua" },
    { "Widgets", "ui/widgets.lua" },
    { "Window", "ui/window.lua" },
    { "Dialogs", "ui/dialogs.lua" },
    { "Forms", "ui/forms.lua" },
    { "Login", "utils/login.lua" },
    { "List", "ui/list.lua" },
}
for _, module in ipairs(MODULES) do
    if not Files.Exists(Manager.folder .. module[2]) then
        return say("Some files are missing, extract the whole am folder again", COLORS.RED)
    end
end

if ACCOUNT_MANAGER then pcall(ACCOUNT_MANAGER.quit) end
-- not require: other scripts can reach what that loads
for _, module in ipairs(MODULES) do
    Manager[module[1]] = assert(loadfile(Manager.folder .. module[2]))(Manager)
end
local Widgets, Window, List = Manager.Widgets, Manager.Window, Manager.List
local window = Window.element

local handle = { quit = function() window:kill() end }
ACCOUNT_MANAGER = handle
window.killAction = function()
    remove_hooks(Manager.HOOKS)
    if Manager.overlay then Manager.overlay:kill() end
    Widgets.releaseKeyboard()
    if ACCOUNT_MANAGER == handle then ACCOUNT_MANAGER = nil end
end

-- Also runs for the game's own login screen
add_hook("login", Manager.HOOKS, function(success)
    Manager.loggedIn = success ~= false
    if not Manager.loggedIn then return end
    Manager.current = Manager.asked and Manager.asked.name or PlayerInfo.Get().username
    if Manager.locked then return Window.showLoggedIn() end -- a half typed master password stays
    List.refresh()
end)

add_hook("resolution_changed", Manager.HOOKS, Widgets.reloadIcons)

-- F1 isn't swallowed: other scripts' windows toggle too
add_hook("key_up", Manager.HOOKS, function(key)
    if key == Widgets.F1 and not Manager.overlay then Window.toggle() end
end)

Manager.Storage.load()
Manager.current = PlayerInfo.Get().username
if not Manager.locked then List.reportUnread() end -- else after the unlock
List.refresh()
