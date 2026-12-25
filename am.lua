-- Account Manager: a list of saved accounts, click one to log in. The game then keeps that account, also on
-- other servers and after a restart
-- /ls am/am.lua
--
-- The list is saved in accounts.dat beside this file, with a copy in accounts_backup.dat. Never share those: without
-- a master password the passwords are only scrambled and anyone can read them, with one the whole list is encrypted.
-- The rest of the folder holds no accounts and is safe to share.
--
-- This file starts the others: utils/ encrypts, saves and logs in, ui/ is what's on screen
require("toriui.uielement")

local FILE = "am" -- the script's file and folder: short, as it's typed in chat

---@param text string
---@param color integer
local function say(text, color)
    echo(("^%02d[AccountManager] ^%02d%s"):format(COLORS.BLOSSOM, color, text))
end

-- The game gives scripts no chunk names, so this file can't know its own path. Its folder is the one under
-- data/script (or one level down: a zip unzipped into its own folder) that has this file
---@return string
local function findFolder()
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

---What the files share. Other scripts can read every global, so nothing that leads to a password may be reachable
---from one: each file gets this handed over instead. Text fields are reachable, while they're open
---@class AccountManager
---@field accounts SavedAccount[]
---@field unread string[] lines of the file that couldn't be read, written back as they are
---@field current string the account logged in
---@field asked SavedAccount? the account being switched to
---@field loggedIn boolean? the last login worked, nil while the game hasn't answered
---@field overlay UIElement? the open form or question
---@field vault Vault? the master password's key, none: the list isn't encrypted
---@field locked string? the encrypted list from the file, until the master password opens it
---@field folder string
---@field HOOKS string the hook set
---@field say fun(text: string, color: integer) results go to chat, without account names: chat can be logged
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

-- In this order: a file can use the ones before it right away, the later ones only once all are loaded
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
-- not require: every script can reach what that loads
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

-- Runs on every login, also the game's own login screen's. The game stays on the old account when it fails
add_hook("login", Manager.HOOKS, function(success)
    Manager.loggedIn = success ~= false
    if not Manager.loggedIn then return end
    Manager.current = Manager.asked and Manager.asked.name or PlayerInfo.Get().username
    if Manager.locked then return Window.showLoggedIn() end -- a half typed master password stays
    List.refresh()
end)

add_hook("resolution_changed", Manager.HOOKS, Widgets.reloadIcons)

-- F1 shows / hides, not swallowed: the other scripts' windows toggle too. Not while a form or question is open
add_hook("key_up", Manager.HOOKS, function(key)
    if key == Widgets.F1 and not Manager.overlay then Window.toggle() end
end)

Manager.Storage.load()
Manager.current = PlayerInfo.Get().username
if not Manager.locked then List.reportUnread() end -- else after the unlock
List.refresh()
