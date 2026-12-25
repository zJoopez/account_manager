-- The saved list: accounts.dat, its backup, and the master password's lock on both

---@type AccountManager
local Manager = ...
local Crypto = Manager.Crypto

local DATA_FILE = Manager.folder .. "accounts.dat"
local BACKUP_FILE = Manager.folder .. "accounts_backup.dat"
local HEADER = "# Account Manager's saved logins. Do not share this file: the passwords in it can be read."
local LOCKED_HEADER = "# Account Manager's saved logins, encrypted with a master password."
local BACKUP_END = "# complete" -- the backup's last line

-- Passwords in an unlocked list

local KEY = "toribash account manager"

---Adds the key's bytes to the text's, or takes them away
---@param text string
---@param way 1|-1
---@return string
local function shiftByKey(text, way)
    return (text:gsub("()(.)", function(i, char)
        return string.char((char:byte() + way * KEY:byte((i - 1) % #KEY + 1)) % 256)
    end))
end

---The password as hex, so it can't be read at a glance. Not encryption: the game's login command needs the
---real password, so it has to be readable back
---@param text string
---@return string
local function scramble(text)
    return Crypto.toHex(shiftByKey(text, 1))
end

---@param hex string
---@return string? nil when it isn't scramble's
local function unscramble(hex)
    if #hex % 2 == 1 or not hex:find("^%x+$") then return nil end
    return shiftByKey(Crypto.fromHex(hex), -1)
end

-- Files

---@param path string
---@return string? nil when there's no such file
local function readFile(path)
    local file = Files.Open(path)
    if not file.data then return nil end
    local text = file:readAll(true):gsub("\r", "")
    file:close()
    return text
end

---@param path string
---@param text string
---@return boolean
local function writeFile(path, text)
    local file = Files.Open(path, FILES_MODE_WRITE)
    if not file.data then return false end
    file:writeLine(text)
    file:close()
    return true
end

---A save that was cut off left only the start of what the backup has
---@param text string
---@return string
local function repair(text)
    local whole = (readFile(BACKUP_FILE) or ""):match("^(.*\n)" .. BACKUP_END .. "\n$")
    if not whole or #text >= #whole or whole:sub(1, #text) ~= text then return text end
    writeFile(DATA_FILE, whole)
    return whole
end

-- The list

---@class Storage
local Storage = {}

local function sortAccounts()
    table.sort(Manager.accounts, function(a, b) return a.name:lower() < b.name:lower() end)
end

---@param line string
local function readLine(line)
    local name, hex = line:match("^(%S+) (%S+)$")
    local pass = hex and unscramble(hex)
    if pass then
        table.insert(Manager.accounts, { name = name, pass = pass })
    elseif line ~= "" and line ~= HEADER and line ~= LOCKED_HEADER and line ~= BACKUP_END then
        table.insert(Manager.unread, line)
    end
end

function Storage.load()
    local text = readFile(DATA_FILE)
    if not text then return end -- none saved yet
    for line in repair(text):gmatch("[^\n]+") do
        if not Manager.locked and line:find(Crypto.LOCKED_LINE) then Manager.locked = line else readLine(line) end
    end
    sortAccounts()
end

---@param password string
---@return boolean
function Storage.unlock(password)
    local vault, text = Crypto.unseal(Manager.locked, password)
    if not vault then return false end
    Manager.vault, Manager.locked = vault, nil
    for line in text:gmatch("[^\n]+") do readLine(line) end
    sortAccounts()
    return true
end

---@return boolean
function Storage.save()
    sortAccounts()
    local lines = {}
    for _, account in ipairs(Manager.accounts) do
        table.insert(lines, account.name .. " " .. scramble(account.pass))
    end
    for _, line in ipairs(Manager.unread) do table.insert(lines, line) end -- can hold a password too
    if Manager.vault then
        lines = { LOCKED_HEADER, Crypto.seal(Manager.vault, table.concat(lines, "\n")) }
    else
        table.insert(lines, 1, HEADER)
    end

    -- writing empties a file first: accounts.dat comes after the checked backup, so one of them is always whole
    local text = table.concat(lines, "\n") .. "\n"
    local backup = text .. BACKUP_END .. "\n"
    return writeFile(BACKUP_FILE, backup) and readFile(BACKUP_FILE) == backup and writeFile(DATA_FILE, text)
end

---@param account SavedAccount?
function Storage.remove(account)
    for i = #Manager.accounts, 1, -1 do
        if Manager.accounts[i] == account then table.remove(Manager.accounts, i) end
    end
end

---@param name string
---@return SavedAccount?
function Storage.find(name)
    for _, account in ipairs(Manager.accounts) do
        if account.name:lower() == name:lower() then return account end
    end
end

return Storage
