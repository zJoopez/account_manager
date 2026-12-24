-- Account Manager: a list of saved accounts, click one to log in. The game then keeps that account, also on
-- other servers and after a restart
-- /ls am/am.lua
--
-- The list is saved in accounts.dat beside this file, with a copy in accounts_backup.dat. Never share those: without
-- a master password the passwords are only scrambled and anyone can read them, with one the whole list is encrypted.
-- The rest of the folder holds no accounts and is safe to share.
require("toriui.uielement")

local NAME = "account_manager" -- its hook set
local FILE = "am" -- the script's file and folder: short, as it's typed in chat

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

local FOLDER = findFolder()
local DATA_FILE = FOLDER .. "accounts.dat"
local BACKUP_FILE = FOLDER .. "accounts_backup.dat"
local GAME_ICONS = "../textures/menu/general/buttons/"
local ICONS = {
    login = GAME_ICONS .. "arrowright.tga",
    edit = GAME_ICONS .. "edit.tga",
    remove = GAME_ICONS .. "trash.tga",
    current = GAME_ICONS .. "checkmark.tga",
    lock = GAME_ICONS .. "locked.tga",
}
local HEADER = "# Account Manager's saved logins. Do not share this file: the passwords in it can be read."
local LOCKED_HEADER = "# Account Manager's saved logins, encrypted with a master password."
local BACKUP_END = "# complete" -- the backup's last line

if ACCOUNT_MANAGER then pcall(ACCOUNT_MANAGER.quit) end

---@class SavedAccount
---@field name string
---@field pass string

---@class AccountManager
---@field accounts SavedAccount[]
---@field unread string[] lines of the file that couldn't be read, written back as they are
---@field current string the account logged in
---@field asked SavedAccount? the account being switched to
---@field loggedIn boolean? the last login worked, nil while the game hasn't answered
---@field overlay UIElement? the open form or question
---@field vault Vault? the master password's key, none: the list isn't encrypted
---@field locked string? the encrypted list from the file, until the master password opens it
-- Other scripts can read every global: nothing that leads to a password may be reachable from one. Text fields are,
-- while they're open
local Manager = { accounts = {}, unread = {}, current = "" }
local handle = {}
ACCOUNT_MANAGER = handle

-- Encryption: SHA-256, its HMAC as cipher and check, PBKDF2 for the key. Plain Lua, the game has none of its own

local band, bxor, ror, rshift, tobit = bit.band, bit.bxor, bit.ror, bit.rshift, bit.tobit

local INITIAL = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
local K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

---Bit calls are the slow part, so sums stand in for some of SHA-256's. They stay far under 2^51, the most bit takes
---@param state integer[] 8 words
---@param w integer[] the block's 16 words, gets filled up to 64
---@return integer[] state
local function compress(state, w)
    for i = 17, 64 do
        local x, y = w[i - 15], w[i - 2]
        w[i] = w[i - 16] + bxor(ror(x, 7), ror(x, 18), rshift(x, 3))
            + w[i - 7] + bxor(ror(y, 17), ror(y, 19), rshift(y, 10))
    end
    local a, b, c, d, e, f, g, h = unpack(state)
    for i = 1, 64 do
        local t1 = h + bxor(ror(e, 6), ror(e, 11), ror(e, 25)) + band(e, f) + g - band(e, g) + K[i] + w[i]
        local both = band(a, b)
        local t2 = bxor(ror(a, 2), ror(a, 13), ror(a, 22)) + both + band(c, a + b - 2 * both)
        h, g, f, e, d, c, b, a = g, f, e, tobit(d + t1), c, b, a, t1 + t2
    end
    return {
        tobit(state[1] + a), tobit(state[2] + b), tobit(state[3] + c), tobit(state[4] + d),
        tobit(state[5] + e), tobit(state[6] + f), tobit(state[7] + g), tobit(state[8] + h),
    }
end

---@param words integer[]
---@return string
local function toBytes(words)
    local out = {}
    for i, n in ipairs(words) do
        n = n % 2 ^ 32
        out[i] = string.char(math.floor(n / 2 ^ 24), math.floor(n / 2 ^ 16) % 256, math.floor(n / 2 ^ 8) % 256, n % 256)
    end
    return table.concat(out)
end

---@param text string
---@param at integer the block's first byte
---@param mask integer? xored into every word
---@return integer[] the block's 16 words
local function toWords(text, at, mask)
    local w = {}
    for i = 1, 16 do
        local a, b, c, d = text:byte(at + i * 4 - 4, at + i * 4 - 1)
        local n = a * 2 ^ 24 + b * 2 ^ 16 + c * 2 ^ 8 + d
        w[i] = mask and bxor(n, mask) or n
    end
    return w
end

---@param text string
---@param state integer[]? goes on from this state
---@param done integer? bytes that state has already taken
---@return integer[] words
local function digest(text, state, done)
    local size = #text + (done or 0)
    text = text .. "\128" .. ("\0"):rep((55 - size) % 64) .. toBytes({ 0, size * 8 })
    state = state or INITIAL
    for at = 1, #text, 64 do state = compress(state, toWords(text, at)) end
    return state
end

---@class Mac
---@field inner integer[]
---@field outer integer[]

---@param key string
---@return Mac
local function newMac(key)
    if #key > 64 then key = toBytes(digest(key)) end
    key = key .. ("\0"):rep(64 - #key)
    return {
        inner = compress(INITIAL, toWords(key, 1, 0x36363636)),
        outer = compress(INITIAL, toWords(key, 1, 0x5c5c5c5c)),
    }
end

---@param mac Mac
---@param text string
---@return integer[] words
local function signWords(mac, text)
    return digest(toBytes(digest(text, mac.inner, 64)), mac.outer, 64)
end

---@param mac Mac
---@param text string
---@return string
local function sign(mac, text)
    return toBytes(signWords(mac, text))
end

---A key from a password. The rounds only make it slow, for someone trying out passwords on a copied file
---@param password string
---@param salt string
---@param rounds integer
---@return string
local function stretch(password, salt, rounds)
    local mac = newMac(password)
    local u = signWords(mac, salt .. "\0\0\0\1")
    local key = { unpack(u) }
    ---the block of an 8 word message after the mac's own block
    local function block(m)
        return { m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], 0x80000000, 0, 0, 0, 0, 0, 0, 768 }
    end
    for _ = 2, rounds do
        u = compress(mac.outer, block(compress(mac.inner, block(u))))
        for i = 1, 8 do key[i] = bxor(key[i], u[i]) end
    end
    return toBytes(key)
end

---Encrypts and decrypts
---@param key string
---@param nonce string never the same twice with one key
---@param text string
---@return string
local function cipher(key, nonce, text)
    local mac, out = newMac(sign(newMac(key), "cipher")), {}
    for at = 1, #text, 32 do
        local pad = sign(mac, nonce .. toBytes({ at }))
        for i = at, math.min(at + 31, #text) do
            out[i] = string.char(bxor(text:byte(i), pad:byte(i - at + 1)))
        end
    end
    return table.concat(out)
end

local function toHex(text)
    return (text:gsub(".", function(char) return string.format("%02x", char:byte()) end))
end

local function fromHex(hex)
    return (hex:gsub("%x%x", function(pair) return string.char(tonumber(pair, 16)) end))
end

local seed = ""
---Different every time, not secret
---@return string 16 bytes
local function newSalt()
    seed = toBytes(digest(table.concat({ seed, os.time(), os.clock(), os.clock_real(), math.random(), MOUSE_X or 0,
        MOUSE_Y or 0, tostring({}) }, " ")))
    return seed:sub(1, 16)
end

---@class Vault
---@field rounds integer
---@field salt string
---@field key string

local UNLOCK_TIME = 1 -- seconds an unlock may take on the PC that sets the password
local MIN_ROUNDS = 5000
local SAMPLE = 500 -- rounds timed to find out how many fit in it

---@param password string
---@return Vault
local function newVault(password)
    local salt, fastest = newSalt(), math.huge
    -- the fastest of three: whatever else the PC does only slows a try down
    for _ = 1, 3 do
        local from = os.clock_real()
        stretch(password, salt, SAMPLE)
        fastest = math.min(fastest, os.clock_real() - from)
    end
    local rounds = math.max(math.floor(SAMPLE * UNLOCK_TIME / math.max(fastest, 0.001)), MIN_ROUNDS)
    return { rounds = rounds, salt = salt, key = stretch(password, salt, rounds) }
end

local LOCKED_LINE = "^(locked (%d+) (%x+) (%x+) (%x*)) (%x+)$"

---@param vault Vault
---@param text string
---@return string line
local function seal(vault, text)
    local nonce = newSalt()
    local line = table.concat({ "locked", vault.rounds, toHex(vault.salt), toHex(nonce),
        toHex(cipher(vault.key, nonce, text)) }, " ")
    return line .. " " .. toHex(sign(newMac(vault.key), line))
end

---@param line string
---@param password string
---@return Vault? vault nil when the password is wrong or the line damaged
---@return string? text
local function unseal(line, password)
    local signed, rounds, salt, nonce, hidden, check = line:match(LOCKED_LINE)
    local vault = { rounds = tonumber(rounds), salt = fromHex(salt) }
    vault.key = stretch(password, vault.salt, vault.rounds)
    if toHex(sign(newMac(vault.key), signed)) ~= check then return nil end
    return vault, cipher(vault.key, fromHex(nonce), fromHex(hidden))
end

-- Saved list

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
    return toHex(shiftByKey(text, 1))
end

---@param hex string
---@return string? nil when it isn't scramble's
local function unscramble(hex)
    if #hex % 2 == 1 or not hex:find("^%x+$") then return nil end
    return shiftByKey(fromHex(hex), -1)
end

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

local function loadAccounts()
    local text = readFile(DATA_FILE)
    if not text then return end -- none saved yet
    for line in repair(text):gmatch("[^\n]+") do
        if not Manager.locked and line:find(LOCKED_LINE) then Manager.locked = line else readLine(line) end
    end
    sortAccounts()
end

---@param password string
---@return boolean
local function unlock(password)
    local vault, text = unseal(Manager.locked, password)
    if not vault then return false end
    Manager.vault, Manager.locked = vault, nil
    for line in text:gmatch("[^\n]+") do readLine(line) end
    sortAccounts()
    return true
end

---@return boolean
local function saveAccounts()
    local lines = {}
    for _, account in ipairs(Manager.accounts) do
        table.insert(lines, account.name .. " " .. scramble(account.pass))
    end
    for _, line in ipairs(Manager.unread) do table.insert(lines, line) end -- can hold a password too
    if Manager.vault then
        lines = { LOCKED_HEADER, seal(Manager.vault, table.concat(lines, "\n")) }
    else
        table.insert(lines, 1, HEADER)
    end

    -- writing empties a file first: accounts.dat comes after the checked backup, so one of them is always whole
    local text = table.concat(lines, "\n") .. "\n"
    local backup = text .. BACKUP_END .. "\n"
    return writeFile(BACKUP_FILE, backup) and readFile(BACKUP_FILE) == backup and writeFile(DATA_FILE, text)
end

---@param account SavedAccount?
local function removeAccount(account)
    for i = #Manager.accounts, 1, -1 do
        if Manager.accounts[i] == account then table.remove(Manager.accounts, i) end
    end
end

---@param name string
---@return SavedAccount?
local function findAccount(name)
    for _, account in ipairs(Manager.accounts) do
        if account.name:lower() == name:lower() then return account end
    end
end

-- UI

local FONT = FONTS.LMEDIUM
local TEXT, SMALL_TEXT = 0.7, 0.6
local WINDOW_W, WINDOW_H = 360, 484 -- 8 rows
local PAD, ROW_H, BUTTON_H, STATUS_H = 10, 34, 36, 36
local ICON_BUTTON = ROW_H - 8
local TOP, FOOT_GAP, FOOT_H, BOTTOM = 15, 10, 15, 6 -- title and footer as in Replay Focus
local SCROLLBAR_W = 18
local ESC, F1 = 27, 282 -- key codes

---@class ButtonStyle
---@field bg number[]
---@field hover number[]
---@field pressed number[]
local BUTTON = {
    bg = TB_MENU_DEFAULT_DARKER_COLOR, hover = TB_MENU_DEFAULT_LIGHTER_COLOR, pressed = TB_MENU_DEFAULT_DARKEST_COLOR
}
-- on the darkened panel, where BUTTON's red is lost: MGE's button colors
local PANEL_BUTTON = { bg = TB_MENU_DEFAULT_BG_COLOR, hover = {}, pressed = TB_MENU_DEFAULT_DARKEST_COLOR }
for i, value in ipairs(TB_MENU_DEFAULT_BG_COLOR) do
    PANEL_BUTTON.hover[i] = value + (TB_MENU_DEFAULT_LIGHTER_COLOR[i] - value) * 0.4
end

-- A graphics reload makes loaded textures' ids point at nothing, so icons load again then. Weak keys: killed
-- elements drop out
---@type table<UIElement, string>
local icons = setmetatable({}, { __mode = "k" })

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param h number
---@param image string
---@param alpha number?
local function addIcon(parent, x, y, w, h, image, alpha)
    local element = parent:addChild({ pos = { x, y }, size = { w, h } })
    element.imageColor = { 1, 1, 1, alpha or 1 }
    element:updateImage(image)
    icons[element] = image
end

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param h number
---@param label string? none: the icon
---@param onClick function
---@param icon string?
---@param style ButtonStyle? default BUTTON
---@return UIElement
local function addButton(parent, x, y, w, h, label, onClick, icon, style)
    style = style or BUTTON
    local button = parent:addChild({
        pos = { x, y },
        size = { w, h },
        interactive = true,
        bgColor = style.bg,
        hoverColor = style.hover,
        pressedColor = style.pressed,
        shapeType = ROUNDED,
        rounded = 4,
    })
    if label then
        button:addAdaptedText(false, label, nil, nil, FONT, CENTERMID, SMALL_TEXT)
    elseif icon then
        local size = math.min(w, h) - 8
        addIcon(button, (w - size) / 2, (h - size) / 2, size, size, icon)
    end
    button:addMouseUpHandler(onClick)
    return button
end

---@param element UIElement
---@param text string
---@param align UIElementTextAlign? default CENTERMID
---@param scale number? default SMALL_TEXT
---@param font FontId? default FONT
local function setText(element, text, align, scale, font)
    element:addAdaptedText(true, text, nil, nil, font or FONT, align or CENTERMID, scale or SMALL_TEXT)
end

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param h number
---@param text string
---@param align UIElementTextAlign?
---@param scale number?
---@param font FontId?
local function addText(parent, x, y, w, h, text, align, scale, font)
    setText(parent:addChild({ pos = { x, y }, size = { w, h } }), text, align, scale, font)
end

local window, area = TBMenu:spawnMoveableWindow({
    x = (WIN_W - WINDOW_W) / 2, y = (WIN_H - WINDOW_H) / 2, w = WINDOW_W, h = WINDOW_H
})
-- interactive: clicks between the buttons don't reach the fight behind
local body = area:addChild({ interactive = true })
local bodyW, bodyH = body.size.w, body.size.h
addText(body, PAD, TOP, bodyW - PAD * 2, 30, "Account Manager", CENTER, 0.9, FONTS.MEDIUM)
for i, text in ipairs({ "F1 shows/hides window", "script by joopez" }) do
    addText(body, PAD, bodyH - BOTTOM - FOOT_H * (3 - i), bodyW - PAD * 2, FOOT_H, text, CENTER, 0.8, FONTS.SMALL)
end

local statusY = TOP + 30
local listY = statusY + STATUS_H
local buttonsY = bodyH - BOTTOM - FOOT_H * 2 - FOOT_GAP - BUTTON_H
local listH = math.floor((buttonsY - PAD - listY) / ROW_H) * ROW_H
local listHolder = body:addChild({ pos = { PAD, listY }, size = { bodyW - PAD * 2, listH } })
local lockX = bodyW - PAD - 4 - ICON_BUTTON -- above the rows' last button
local lockHolder = body:addChild({
    pos = { lockX, statusY + (STATUS_H - ICON_BUTTON) / 2 }, size = { ICON_BUTTON, ICON_BUTTON }
})
local statusX = bodyW - lockX + 6 -- as much room left of the text as the lock takes on the right
local statusLine = body:addChild({ pos = { statusX, statusY }, size = { bodyW - statusX * 2, STATUS_H } })
local footer = body:addChild({ pos = { 0, buttonsY }, size = { bodyW, BUTTON_H } }) -- hidden while locked

---Results go to chat, the window's top line only shows who's logged in. No account names: chat can be logged
---@param text string
---@param color integer
local function say(text, color)
    echo(("^%02d[AccountManager] ^%02d%s"):format(COLORS.BLOSSOM, color, text))
end

---@param text string
local function setStatus(text)
    setText(statusLine, text, CENTERMID, TEXT)
end

local function showLoggedIn()
    if Manager.current ~= "" then return setStatus("Logged in as " .. Manager.current) end
    setStatus(#Manager.accounts > 0 and "Click an account to log in" or "Not logged in")
end

---toriui keeps killed text fields that had lost focus in its keyboard list, and the game's keys stay blocked
local function releaseKeyboard()
    local dead
    for i = #UIKeyboardHandler, 1, -1 do
        if UIKeyboardHandler[i].destroyed then dead = table.remove(UIKeyboardHandler, i) end
    end
    if dead then dead:disableMenuKeyboard() end
end

---Opens the one overlay, none while another is open or a switch is on its way. It closes with the window
---@param spawn fun(): UIElement
---@return UIElement? overlay
local function openOverlay(spawn)
    if Manager.overlay or Manager.asked then return end
    local overlay = spawn()
    Manager.overlay = overlay
    local gameKillAction = overlay.killAction
    overlay.killAction = function()
        if gameKillAction then gameKillAction() end
        Manager.overlay = nil
        releaseKeyboard()
        enable_camera_movement()
    end
    return overlay
end

---@param field UIElement
local function focusField(field)
    for _, element in ipairs(UIKeyboardHandler) do element.keyboard = element.permanentListener end
    field.btnDown()
    field.keyboard = true
    disable_camera_movement()
end

---The game's confirm popup. Enter and Esc answer it too
---@param question string
---@param onYes function
---@param onNo function?
local function askFirst(question, onYes, onNo)
    local overlay = openOverlay(function()
        return TBMenu:showConfirmationWindow(question, onYes, onNo, nil, nil, TB_MENU_HUB_GLOBALID)
    end)
    if not overlay then return end
    local function answer(action)
        overlay:kill()
        if action then action() end
    end
    -- the game opens chat on any Enter a focused text field doesn't take, so a hidden one takes it
    local field = overlay:addChild({ size = { 1, 1 }, textfield = true, textfieldsingleline = true })
    field:addCustomDisplay(function() field.keyboard = true end) -- any click takes the focus off it
    field:addEnterAction(function() answer(onYes) end)
    field:addKeyboardHandlers(nil, function(key)
        if key == ESC then answer(onNo) end
    end)
    focusField(field)
    field:enableMenuKeyboard()
end

---Gives the keys back to the game
---@param field UIElement
local function dropFocus(field)
    if not field.keyboard and not field.menuKeyboardId then return end
    field.keyboard = false
    field:disableMenuKeyboard()
    enable_camera_movement()
end

---Draws a text field's text as stars while isHidden() holds
---@param field UIElement
---@param isHidden fun(): boolean
local function maskField(field, isHidden)
    local draw = field.customDisplay
    field:addCustomDisplay(true, function()
        if not isHidden() then return draw() end
        local text = field.textfieldstr[1]
        field.textfieldstr[1] = ("*"):rep(utf8.safe_len(text))
        local ok, err = pcall(draw)
        field.textfieldstr[1] = text
        if not ok then error(err) end
    end)
end

local FIELD_H, SHOW_W = 32, 60

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param text string?
---@param hint string shown while it's empty
---@param isSecret boolean? drawn as stars, with a Show button in the width
---@param style ButtonStyle? the Show button's
---@return UIElement
local function addField(parent, x, y, w, text, hint, isSecret, style)
    local rect = { x = x, y = y, w = isSecret and w - SHOW_W - 6 or w, h = FIELD_H }
    local field = TBMenu:spawnTextField2(parent, rect, text or "", hint, {
        fontId = FONT, textScale = SMALL_TEXT, textAlign = LEFTMID, darkerMode = true, autoCompletion = false,
    })
    if not isSecret then return field end
    local shown, toggle = false, nil
    maskField(field, function() return not shown end)
    toggle = addButton(parent, x + w - SHOW_W, y, SHOW_W, FIELD_H, "Show", function()
        shown = not shown
        toggle:addAdaptedText(false, shown and "Hide" or "Show", nil, nil, FONT, CENTERMID, SMALL_TEXT)
        focusField(field)
    end, nil, style)
    return field
end

---@param field UIElement
---@return string text pasted text often brings a space or a line end along
local function fieldValue(field)
    return field.textfieldstr[1]:match("^%s*(.-)%s*$")
end

local refreshList

---Saves the list and shows it again
---@return boolean
local function applyChange()
    sortAccounts()
    local saved = saveAccounts()
    if not saved then say("Couldn't write accounts.dat, not saved", COLORS.RED) end
    refreshList()
    return saved
end

---Runs fn on the third frame, after new text has been drawn: the game stands still during fn
---@param fn function
---@param waitWhile (fun(): boolean?)? holds the count back while it returns true
local function afterDraw(fn, waitWhile)
    local frames = 0
    add_hook("draw2d", NAME, function()
        if frames == 0 and waitWhile and waitWhile() then return end
        frames = frames + 1
        if frames < 3 then return end
        remove_hook("draw2d", NAME)
        fn()
    end)
end

---@class FormField
---@field label string
---@field text string?
---@field secret boolean? drawn as stars

---@class FormOptions
---@field title string
---@field fields FormField[]
---@field note string? shown until there's a problem
---@field confirm string the main button
---@field busy string? shown while onConfirm makes the game stand still
---@field onConfirm fun(values: string[]): string?, function? the problem, nil: the form closes, then the function runs

---@param options FormOptions
local function openForm(options)
    local overlay = openOverlay(function() return TBMenu:spawnWindowOverlay(TB_MENU_HUB_GLOBALID) end)
    if not overlay then return end
    local w, h, labelW = 420, 126 + #options.fields * 40, 110
    local box = overlay:addChild({
        pos = { (WIN_W - w) / 2, (WIN_H - h) / 2 },
        size = { w, h },
        bgColor = TB_MENU_DEFAULT_BG_COLOR,
        shapeType = ROUNDED,
        rounded = 5,
        interactive = true,
    })
    addText(box, PAD, 0, w - PAD * 2, 40, options.title, CENTERMID, TEXT)

    local fields = {}
    for i, spec in ipairs(options.fields) do
        local y = 4 + i * 40
        addText(box, PAD, y, labelW, FIELD_H, spec.label, LEFTMID)
        fields[i] = addField(box, PAD + labelW, y, w - PAD * 2 - labelW, spec.text, spec.label, spec.secret)
    end
    local noteLine = box:addChild({ pos = { PAD, 42 + #fields * 40 }, size = { w - PAD * 2, 26 } })
    if options.note then setText(noteLine, options.note) end

    -- any click takes the focus off the fields, and typing would then play the game behind the form
    local function refocus()
        for i, field in ipairs(fields) do
            if field.textfieldstr[1] == "" or i == #fields then return focusField(field) end
        end
    end
    overlay:addMouseUpHandler(refocus)
    box:addMouseUpHandler(refocus)

    local function close() overlay:kill() end
    local busy = false
    local function confirm()
        if busy then return end
        local values = {}
        for i, field in ipairs(fields) do values[i] = fieldValue(field) end
        local function finish()
            busy = false
            local problem, onClosed = options.onConfirm(values)
            if not problem then
                close()
                if onClosed then onClosed() end
                return
            end
            setText(noteLine, problem)
            refocus()
        end
        if not options.busy then return finish() end
        busy = true
        setText(noteLine, options.busy)
        refocus()
        afterDraw(function()
            if not overlay.destroyed then finish() end
        end)
    end

    local buttonY, buttonW = h - PAD - BUTTON_H, (w - PAD * 3) / 2
    addButton(box, PAD, buttonY, buttonW, BUTTON_H, "Cancel", close)
    addButton(box, PAD * 2 + buttonW, buttonY, buttonW, BUTTON_H, options.confirm, confirm)

    for i, field in ipairs(fields) do
        local following = fields[i + 1]
        if #fields > 1 then field:addTabSwitch(following or fields[1]) end
        field:addEnterAction(following and function() focusField(following) end or confirm)
        -- on the release: the game's menu opens on it too, and only a focused field stops that
        field:addKeyboardHandlers(nil, function(key)
            if key == ESC then close() end
        end)
    end
    focusField(fields[1])
end

---@param account SavedAccount? the one to edit, none: a new one
---@param typed string[]? name and password to go on with
local function openAccountForm(account, typed)
    if Manager.locked then return end -- a save would replace the locked list
    -- the unlock is the one check, as in browsers
    typed = typed or account and { account.name, account.pass } or {}
    openForm({
        title = account and "Edit account" or "Add account",
        fields = {
            { label = "Username", text = typed[1] },
            { label = "Password", text = typed[2], secret = true },
        },
        confirm = "Save",
        onConfirm = function(values)
            local name, pass = values[1], values[2]
            if name == "" or pass == "" then return "Fill in both fields" end
            if (name .. pass):find("%s") then return "The game's login command can't take spaces" end
            local taken = findAccount(name)
            local function save()
                removeAccount(account)
                removeAccount(taken)
                table.insert(Manager.accounts, { name = name, pass = pass })
                applyChange()
            end
            if not taken or taken == account then return save() end
            return nil, function()
                askFirst(taken.name .. " is already saved. Replace it?", save,
                    function() openAccountForm(account, values) end)
            end
        end,
    })
end

local GOOD_LENGTH = 12 -- characters: a shorter master password works, with a tip

local function openMasterForm()
    if Manager.locked then return end -- a save would replace the locked list
    local vault = Manager.vault
    openForm({
        title = vault and "Change the master password" or "Set a master password",
        fields = { { label = "New password", secret = true }, { label = "Repeat it", secret = true } },
        note = vault and "Leave the new one empty to turn it off" or "If you forget it, the saved list is lost",
        confirm = "Save",
        busy = "Saving...",
        onConfirm = function(values)
            local new, repeated = values[1], values[2]
            if new ~= repeated then return "The new passwords aren't the same" end
            if not vault and new == "" then return "Fill in both fields" end
            Manager.vault = new ~= "" and newVault(new) or nil
            if applyChange() then
                local tip = utf8.safe_len(new) < GOOD_LENGTH and ", a longer one is safer" or ""
                say(new ~= "" and "Master password set" .. tip or "Master password turned off", COLORS.VIOLET)
            else
                Manager.vault = vault
                refreshList()
            end
        end,
    })
end

---@param account SavedAccount
local function askRemove(account)
    askFirst("Remove " .. account.name .. " from the list?", function()
        removeAccount(account)
        applyChange()
    end)
end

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

---The game takes /login only in a room and drops it elsewhere, without a message or the login hook. A /connect to
---port 0 on this PC fails at once, but leaves the game in room mode until a new free play game starts
---@param account SavedAccount
local function sendLogin(account)
    local solo = not inRoom()
    if solo then runCmd("connect 127.0.0.1 0", false, CMD_ECHO_FORCE_DISABLED) end
    Manager.loggedIn = nil -- set by the login hook during the command
    -- no echo: the password would show in chat and chat logs
    runCmd("login " .. account.name .. " " .. account.pass, false, CMD_ECHO_FORCE_DISABLED)
    -- login alone lasts until the next server: joining one logs in with the remembered account
    if Manager.loggedIn then runCmd("rememberme", false, CMD_ECHO_FORCE_DISABLED) end
    if solo then start_new_game() end
end

local SPECTATE_WAIT = 3 -- seconds for the server to confirm, then the login is tried anyway

---@param account SavedAccount
local function switchTo(account)
    Manager.asked = account
    setStatus("Logging in as " .. account.name .. "...")
    local waitEnd
    if mustSpectate() then
        runCmd("spec", true)
        waitEnd = os.clock_real() + SPECTATE_WAIT
    end
    -- the game stands still until the server answers
    afterDraw(function()
        sendLogin(account)
        Manager.asked = nil
        if Manager.loggedIn then return end
        showLoggedIn()
        -- not in the login hook: chat is silenced during the command
        say(Manager.loggedIn == false and "Couldn't log in: wrong password or no connection"
            or "The game didn't take the login, try again", COLORS.RED)
    end, function()
        return waitEnd and os.clock_real() < waitEnd and mustSpectate()
    end)
end

---@param account SavedAccount
local function login(account)
    if Manager.asked or Manager.overlay then return end
    local name = account.name:lower()
    -- already on it. The game's own name too: after a logout in its menu, Manager.current can be out of date
    if name == Manager.current:lower() and name == PlayerInfo.Get().username:lower() then return end
    if Manager.current == "" or findAccount(Manager.current) then return switchTo(account) end
    askFirst(Manager.current .. " isn't in the list, and the game will forget its password. Switch to " ..
        account.name .. " anyway?", function() switchTo(account) end)
end

---After a rebuild or F1: new elements start shown even under a hidden window, and show() brings the buttons back
local function matchWindow()
    if not window.displayed then
        listHolder:hide()
        lockHolder:hide()
        footer:hide()
    elseif Manager.locked then
        footer:hide()
    end
end

---The master password's button: bright while one is set, none while the list is locked
local function fillLock()
    lockHolder:kill(true)
    if Manager.locked then return end
    local button = addButton(lockHolder, 0, 0, ICON_BUTTON, ICON_BUTTON, nil, openMasterForm)
    -- no smaller than the button: wide margins in the image
    addIcon(button, 0, 0, ICON_BUTTON, ICON_BUTTON, ICONS.lock, Manager.vault and 1 or 0.4)
    local popup = TBMenu:displayPopup(button, Manager.vault and "Change the master password" or "Set a master password")
    if popup then popup:moveTo(-popup.size.w, ICON_BUTTON + 4) end -- negative x: from the right edge
end

local function reportUnread()
    if #Manager.unread == 0 then return end
    say("Couldn't read " .. #Manager.unread .. " saved line(s), kept in the file", COLORS.RED)
end

---The master password's field in place of the locked list. It starts with the keyboard, a click elsewhere, Esc or
---F1 gives that back to the game
local function fillUnlock()
    local panelW, panelH = listHolder.size.w, listH + PAD + BUTTON_H -- Add account's place too, hidden while locked
    local panel = listHolder:addChild({ size = { panelW, panelH }, bgColor = { 0, 0, 0, 0.15 } })
    local iconSize, lineH, linkH = 48, 30, 26
    local x, w = 20, panelW - 40
    local y = (panelH - iconSize - lineH - FIELD_H - BUTTON_H - linkH - 20) / 2
    addIcon(panel, (panelW - iconSize) / 2, y, iconSize, iconSize, ICONS.lock)
    y = y + iconSize
    local line = panel:addChild({ pos = { x, y }, size = { w, lineH } })
    setText(line, "The list is locked")
    y = y + lineH + 6
    local field = addField(panel, x, y, w, nil, "Master password", true, PANEL_BUTTON)

    local busy = false
    local function confirm()
        if busy then return end
        focusField(field)
        local password = fieldValue(field)
        if password == "" then return end
        busy = true
        setText(line, "Unlocking...")
        afterDraw(function()
            busy = false
            if not unlock(password) then return setText(line, "Wrong password") end
            reportUnread()
            refreshList()
        end)
    end
    y = y + FIELD_H + 8
    addButton(panel, x, y, w, BUTTON_H, "Unlock", confirm, nil, PANEL_BUTTON)

    local linkW = get_string_length("Forgot it?", FONT) * SMALL_TEXT + 16
    local link = panel:addChild({
        pos = { (panelW - linkW) / 2, y + BUTTON_H + 6 },
        size = { linkW, linkH },
        interactive = true,
        uiColor = { 1, 1, 1, 0.75 },
    })
    setText(link, "Forgot it?")
    -- no background: the text brightens under the mouse
    link:addCustomDisplay(true, function() link.uiColor[4] = link.hoverState == BTN_NONE and 0.75 or 1 end, true)
    link:addMouseUpHandler(function()
        if busy then return end
        askFirst("Delete the locked list and start a new one? The accounts in it can't be brought back.", function()
            Manager.locked = nil
            applyChange()
        end, function() focusField(field) end)
    end)

    field:addEnterAction(confirm)
    -- F1 on the press: the release then reaches every script's own F1. Esc on the release: the game's menu opens on
    -- it, and only a focused field stops that
    field:addKeyboardHandlers(function(key)
        if key == F1 then dropFocus(field) end
    end, function(key)
        if key == ESC then dropFocus(field) end
    end)
    field.killAction = function() dropFocus(field) end
    focusField(field)
end

local function fillList()
    if Manager.locked then return fillUnlock() end
    footer:show()
    if #Manager.accounts == 0 then
        addText(listHolder, 0, 0, listHolder.size.w, listH, "No accounts yet")
        return
    end

    local view = listHolder:addChild({ bgColor = { 0, 0, 0, 0.15 } })
    -- toriui doesn't clip: rows partly outside the list are hidden
    view.reloadListElements = function(self, holder, elements, toReload, enabled, orientation)
        UIElement.reloadListElements(self, holder, elements, toReload, enabled, orientation)
        local top = holder.shift.y + holder.size.h
        for _, row in ipairs(enabled) do
            local y = top + row.shift.y
            if y < -0.5 or y + ROW_H > self.size.h + 0.5 then row:hide(true) end
        end
    end
    local scrolls = #Manager.accounts * ROW_H > listH
    local holder = view:addChild({ size = { view.size.w - (scrolls and SCROLLBAR_W or 0), view.size.h } })
    local topLayer = view:addChild({ size = { 1, 1 } }) -- what makeScrollBar redraws, nothing here

    local rows = {}
    for i, account in ipairs(Manager.accounts) do
        local isCurrent = account.name:lower() == Manager.current:lower()
        local row = holder:addChild({
            pos = { 0, (i - 1) * ROW_H },
            size = { holder.size.w, ROW_H },
            interactive = true,
            bgColor = isCurrent and TB_MENU_DEFAULT_LIGHTER_COLOR or { 0, 0, 0, i % 2 == 0 and 0 or 0.1 },
            hoverColor = { 0, 0, 0, 0.3 },
            pressedColor = { 0, 0, 0, 0.4 },
        })
        row:addMouseUpHandler(function() login(account) end)
        -- on the row, not a button: the whole row logs in
        if isCurrent then
            addIcon(row, 5, 4, ICON_BUTTON, ICON_BUTTON, ICONS.current)
        else
            addIcon(row, 9, 0, ROW_H / 2, ROW_H, ICONS.login) -- the image is half as wide as it's high
        end
        local nameX = 36
        addText(row, nameX, 0, row.size.w - nameX - ICON_BUTTON * 2 - 12, ROW_H, account.name, LEFTMID, TEXT)
        addButton(row, row.size.w - ICON_BUTTON * 2 - 8, 4, ICON_BUTTON, ICON_BUTTON, nil,
            function() openAccountForm(account) end, ICONS.edit)
        addButton(row, row.size.w - ICON_BUTTON - 4, 4, ICON_BUTTON, ICON_BUTTON, nil,
            function() askRemove(account) end, ICONS.remove)
        table.insert(rows, row)
    end

    if scrolls then
        local scrollBar = TBMenu:spawnScrollBar(holder, #rows, ROW_H)
        for _, row in ipairs(rows) do row:hide(true) end
        holder.scrollBar = scrollBar
        scrollBar:makeScrollBar(holder, rows, topLayer)
    end
end

refreshList = function()
    showLoggedIn()
    listHolder:kill(true)
    releaseKeyboard()
    fillLock()
    fillList()
    matchWindow()
end

addButton(footer, PAD, 0, bodyW - PAD * 2, BUTTON_H, "Add account", function() openAccountForm() end)

-- Runs on every login, also the game's own login screen's. The game stays on the old account when it fails
add_hook("login", NAME, function(success)
    Manager.loggedIn = success ~= false
    if not Manager.loggedIn then return end
    Manager.current = Manager.asked and Manager.asked.name or PlayerInfo.Get().username
    if Manager.locked then return showLoggedIn() end -- a half typed master password stays
    refreshList()
end)

add_hook("resolution_changed", NAME, function()
    for element, image in pairs(icons) do
        if element.destroyed then
            icons[element] = nil
        else
            element.bgImage = nil -- the old id is no longer this image: not unloaded
            element:updateImage(image, nil, true)
        end
    end
end)

-- F1 shows / hides, not swallowed: the other scripts' windows toggle too. Not while a form or question is open
add_hook("key_up", NAME, function(key)
    if key ~= F1 or Manager.overlay then return end
    if window.displayed then window:hide(true) else window:show(true) end
    matchWindow()
end)

window.killAction = function()
    remove_hooks(NAME)
    if Manager.overlay then Manager.overlay:kill() end
    releaseKeyboard()
    if ACCOUNT_MANAGER == handle then ACCOUNT_MANAGER = nil end
end
function handle.quit() window:kill() end

loadAccounts()
Manager.current = PlayerInfo.Get().username
if not Manager.locked then reportUnread() end -- else after the unlock
refreshList()
