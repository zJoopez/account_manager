-- Account Manager: a list of saved accounts, click one to log in. The game then keeps that account, also on
-- other servers and after a restart
-- /ls account_manager/account_manager.lua
--
-- The list is saved in accounts.dat beside this file. Never share that file: without a master password its
-- passwords are only scrambled and anyone who has it can read them, with one the whole list is encrypted.
-- The rest of the folder holds no accounts and is safe to share.
require("toriui.uielement")

local NAME = "account_manager" -- the script's file and folder, and its hook set

-- The game gives scripts no chunk names, so this file can't know its own path. Its folder is the one under
-- data/script (or one level down: a zip unzipped into its own folder) that has this file
---@return string
local function findFolder()
    local function has(dir) return Files.Exists(dir .. NAME .. ".lua") end
    if has(NAME .. "/") then return NAME .. "/" end
    for _, name in ipairs(get_folders("data/script") or {}) do
        if not name:match("^%.") then
            if has(name .. "/") then return name .. "/" end
            for _, sub in ipairs(get_folders("data/script/" .. name) or {}) do
                if has(name .. "/" .. sub .. "/") then return name .. "/" .. sub .. "/" end
            end
        end
    end
    return NAME .. "/"
end

local FOLDER = findFolder()
local DATA_FILE = FOLDER .. "accounts.dat"
local GAME_ICONS = "../textures/menu/general/buttons/"
local ICONS = {
    login = FOLDER .. "textures/login.tga",
    edit = GAME_ICONS .. "edit.tga",
    remove = GAME_ICONS .. "trash.tga",
}
local HEADER = "# Account Manager's saved logins. Do not share this file: the passwords in it can be read."
local LOCKED_HEADER = "# Account Manager's saved logins, encrypted with a master password."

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
-- Other scripts can read every global: nothing that leads to a password may be reachable from one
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

---@param state integer[] 8 words
---@param w integer[] the block's 16 words, gets filled up to 64
---@return integer[] state
local function compress(state, w)
    for i = 17, 64 do
        local x, y = w[i - 15], w[i - 2]
        w[i] = tobit(w[i - 16] + bxor(ror(x, 7), ror(x, 18), rshift(x, 3))
            + w[i - 7] + bxor(ror(y, 17), ror(y, 19), rshift(y, 10)))
    end
    local a, b, c, d, e, f, g, h = unpack(state)
    for i = 1, 64 do
        local t1 = h + bxor(ror(e, 6), ror(e, 11), ror(e, 25)) + bxor(g, band(e, bxor(f, g))) + K[i] + w[i]
        local t2 = bxor(ror(a, 2), ror(a, 13), ror(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))
        h, g, f, e, d, c, b, a = g, f, e, tobit(d + t1), c, b, a, tobit(t1 + t2)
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
local MIN_ROUNDS = 1000

---@param password string
---@return Vault
local function newVault(password)
    local salt, from = newSalt(), os.clock_real()
    stretch(password, salt, 100)
    local rounds = math.floor(100 * UNLOCK_TIME / math.max(os.clock_real() - from, 0.001))
    rounds = math.max(rounds, MIN_ROUNDS)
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
    elseif line ~= "" and line ~= HEADER and line ~= LOCKED_HEADER then
        table.insert(Manager.unread, line)
    end
end

local function loadAccounts()
    local file = Files.Open(DATA_FILE)
    if not file.data then return end -- none saved yet
    for _, line in ipairs(file:readAll()) do
        if not Manager.locked and line:find(LOCKED_LINE) then Manager.locked = line else readLine(line) end
    end
    file:close()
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
    if Manager.vault then
        lines = { LOCKED_HEADER, seal(Manager.vault, table.concat(lines, "\n")) }
    else
        table.insert(lines, 1, HEADER)
    end
    for _, line in ipairs(Manager.unread) do table.insert(lines, line) end

    local file = Files.Open(DATA_FILE, FILES_MODE_WRITE) -- empties it, so everything is ready before
    if not file.data then return false end
    for _, line in ipairs(lines) do file:writeLine(line) end
    file:close()
    return true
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
local WINDOW_W, WINDOW_H = 360, 479
local PAD, ROW_H, BUTTON_H = 10, 34, 36
local TOP, FOOT_GAP, FOOT_H, BOTTOM = 15, 10, 15, 6 -- title and footer as in Replay Focus
local SCROLLBAR_W = 18

-- A graphics reload makes loaded textures' ids point at nothing, so icons load again then. Weak keys: killed
-- elements drop out
---@type table<UIElement, string>
local icons = setmetatable({}, { __mode = "k" })

---@param parent UIElement
---@param x number
---@param y number
---@param size number
---@param image string
local function addIcon(parent, x, y, size, image)
    local element = parent:addChild({ pos = { x, y }, size = { size, size } })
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
---@return UIElement
local function addButton(parent, x, y, w, h, label, onClick, icon)
    local button = parent:addChild({
        pos = { x, y },
        size = { w, h },
        interactive = true,
        bgColor = TB_MENU_DEFAULT_DARKER_COLOR,
        hoverColor = TB_MENU_DEFAULT_LIGHTER_COLOR,
        pressedColor = TB_MENU_DEFAULT_DARKEST_COLOR,
        shapeType = ROUNDED,
        rounded = 4,
    })
    if label then
        button:addAdaptedText(false, label, nil, nil, FONT, CENTERMID, SMALL_TEXT)
    elseif icon then
        local size = math.min(w, h) - 8
        addIcon(button, (w - size) / 2, (h - size) / 2, size, icon)
    end
    button:addMouseUpHandler(onClick)
    return button
end

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param h number
---@param text string
---@param align UIElementTextAlign
---@param scale number
local function addText(parent, x, y, w, h, text, align, scale)
    local element = parent:addChild({ pos = { x, y }, size = { w, h } })
    element:addAdaptedText(true, text, nil, nil, FONT, align, scale)
end

local window, area = TBMenu:spawnMoveableWindow({
    x = (WIN_W - WINDOW_W) / 2, y = (WIN_H - WINDOW_H) / 2, w = WINDOW_W, h = WINDOW_H
})
-- interactive: clicks between the buttons don't reach the fight behind
local body = area:addChild({ interactive = true })
local bodyW, bodyH = body.size.w, body.size.h
local title = body:addChild({ pos = { PAD, TOP }, size = { bodyW - PAD * 2, 30 } })
title:addAdaptedText(true, "Account Manager", nil, nil, FONTS.MEDIUM, CENTER, 0.9)
addText(body, PAD, TOP + 30, bodyW - PAD * 2, 36, "Click an account to log in", CENTERMID, TEXT)
for i, text in ipairs({ "F1 shows/hides window", "script by joopez" }) do
    local line = body:addChild({ pos = { PAD, bodyH - BOTTOM - FOOT_H * (3 - i) }, size = { bodyW - PAD * 2, FOOT_H } })
    line:addAdaptedText(true, text, nil, nil, FONTS.SMALL, CENTER, 0.8)
end

local listY = TOP + 30 + 36
local buttonsY = bodyH - BOTTOM - FOOT_H * 2 - FOOT_GAP - BUTTON_H
local listH = math.floor((buttonsY - PAD - 28 - listY) / ROW_H) * ROW_H
local listHolder = body:addChild({ pos = { PAD, listY }, size = { bodyW - PAD * 2, listH } })
local statusLine = body:addChild({ pos = { PAD, listY + listH + 4 }, size = { bodyW - PAD * 2, 24 } })
local footer = body:addChild({ pos = { 0, buttonsY }, size = { bodyW, BUTTON_H } }) -- hidden while locked

---@param text string
local function setStatus(text)
    statusLine:addAdaptedText(true, text, nil, nil, FONT, CENTERMID, SMALL_TEXT)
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

---@param question string
---@param onYes function
local function askFirst(question, onYes)
    openOverlay(function()
        return TBMenu:showConfirmationWindow(question, onYes, nil, nil, nil, TB_MENU_HUB_GLOBALID)
    end)
end

---@param field UIElement
local function focusField(field)
    for _, element in ipairs(UIKeyboardHandler) do element.keyboard = element.permanentListener end
    field.btnDown()
    field.keyboard = true
    disable_camera_movement()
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

local refreshList

---Saves the list and shows it again
---@param message string shown when that worked
---@return boolean
local function applyChange(message)
    sortAccounts()
    local saved = saveAccounts()
    setStatus(saved and message or "Couldn't write accounts.dat, not saved")
    refreshList()
    return saved
end

---Runs fn on the third frame, after what show puts on screen has been drawn: the game stands still during fn
---@param fn function
---@param show function?
---@param waitWhile (fun(): boolean?)? holds the count back while it returns true
local function afterDraw(fn, show, waitWhile)
    local frames = 0
    add_hook("draw2d", NAME, function()
        if frames == 0 then
            if waitWhile and waitWhile() then return end
            if show then show() end
        end
        frames = frames + 1
        if frames < 3 then return end
        remove_hook("draw2d", NAME)
        fn()
    end)
end

---@class FormField
---@field label string
---@field text string?
---@field hint string? shown while it's empty, else the label
---@field secret boolean? drawn as stars

---@class FormOptions
---@field title string
---@field fields FormField[]
---@field note string? shown until there's a problem
---@field confirm string the main button
---@field busy string? shown while onConfirm makes the game stand still
---@field onConfirm fun(values: string[]): string? returns the problem, nil: done, the form closes
---@field other string? a third button, closes the form
---@field onOther function?

---@param options FormOptions
local function openForm(options)
    local overlay = openOverlay(function() return TBMenu:spawnWindowOverlay(TB_MENU_HUB_GLOBALID) end)
    if not overlay then return end
    local w, h, labelW, showW = 420, 126 + #options.fields * 40, 110, 60
    local box = overlay:addChild({
        pos = { (WIN_W - w) / 2, (WIN_H - h) / 2 },
        size = { w, h },
        bgColor = TB_MENU_DEFAULT_BG_COLOR,
        shapeType = ROUNDED,
        rounded = 5,
        interactive = true,
    })
    addText(box, PAD, 0, w - PAD * 2, 40, options.title, CENTERMID, TEXT)

    local fields, shown, hasShow = {}, false, false
    for i, spec in ipairs(options.fields) do
        local y, fieldW = 4 + i * 40, w - PAD * 2 - labelW
        addText(box, PAD, y, labelW, 32, spec.label, LEFTMID, SMALL_TEXT)
        if spec.secret then fieldW = fieldW - showW - 6 end
        local field = TBMenu:spawnTextField2(box, { x = PAD + labelW, y = y, w = fieldW, h = 32 }, spec.text or "",
            spec.hint or spec.label, {
                fontId = FONT, textScale = SMALL_TEXT, textAlign = LEFTMID, darkerMode = true, autoCompletion = false,
            })
        fields[i] = field
        if spec.secret then
            maskField(field, function() return not shown end)
            if not hasShow then
                hasShow = true
                local toggle
                toggle = addButton(box, w - PAD - showW, y, showW, 32, "Show", function()
                    shown = not shown
                    toggle:addAdaptedText(false, shown and "Hide" or "Show", nil, nil, FONT, CENTERMID, SMALL_TEXT)
                    focusField(field)
                end)
            end
        end
    end
    local noteLine = box:addChild({ pos = { PAD, 42 + #fields * 40 }, size = { w - PAD * 2, 26 } })
    local function setNote(text) noteLine:addAdaptedText(true, text, nil, nil, FONT, CENTERMID, SMALL_TEXT) end
    if options.note then setNote(options.note) end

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
        for i, field in ipairs(fields) do
            -- pasted text often brings a space or a line end along
            values[i] = field.textfieldstr[1]:match("^%s*(.-)%s*$")
        end
        local function finish()
            busy = false
            local problem = options.onConfirm(values)
            if not problem then return close() end
            setNote(problem)
            refocus()
        end
        if not options.busy then return finish() end
        busy = true
        setNote(options.busy)
        refocus()
        afterDraw(function()
            if not overlay.destroyed then finish() end
        end)
    end

    local buttons = { { "Cancel", close }, { options.confirm, confirm } }
    if options.other then
        table.insert(buttons, 2, { options.other, function()
            close()
            options.onOther()
        end })
    end
    local buttonW = (w - PAD * (#buttons + 1)) / #buttons
    for i, button in ipairs(buttons) do
        addButton(box, PAD * i + buttonW * (i - 1), h - PAD - BUTTON_H, buttonW, BUTTON_H, button[1], button[2])
    end

    for i, field in ipairs(fields) do
        local following = fields[i + 1]
        if #fields > 1 then field:addTabSwitch(following or fields[1]) end
        field:addEnterAction(following and function() focusField(following) end or confirm)
        -- on the release: the game's menu opens on it too, and only a focused field stops that
        field:addKeyboardHandlers(nil, function(key)
            if key == 27 then close() end
        end)
    end
    focusField(fields[1])
end

local function showLoggedIn()
    setStatus(Manager.current == "" and "Not logged in" or "Logged in as " .. Manager.current)
end

local function openUnlock()
    openForm({
        title = "Unlock the list",
        fields = { { label = "Password", hint = "Master password", secret = true } },
        confirm = "Unlock",
        busy = "Unlocking...",
        onConfirm = function(values)
            if values[1] == "" then return "Type your master password" end
            if not unlock(values[1]) then return "Wrong password" end
            showLoggedIn()
            refreshList()
        end,
        other = "Forgot it",
        onOther = function()
            askFirst("Delete the locked list and start a new one? The accounts in it can't be brought back.", function()
                Manager.locked = nil
                applyChange("Started a new list")
            end)
        end,
    })
end

---@param account SavedAccount? the one to edit, none: a new one
local function openAccountForm(account)
    if Manager.locked then return openUnlock() end
    -- the unlock is the one check, as in browsers
    openForm({
        title = account and "Edit account" or "Add account",
        fields = {
            { label = "Username", text = account and account.name },
            { label = "Password", text = account and account.pass, secret = true },
        },
        confirm = "Save",
        onConfirm = function(values)
            local name, pass = values[1], values[2]
            if name == "" or pass == "" then return "Fill in both fields" end
            if (name .. pass):find("%s") then return "The game's login command can't take spaces" end
            removeAccount(account)
            removeAccount(findAccount(name))
            table.insert(Manager.accounts, { name = name, pass = pass })
            applyChange("Saved " .. name)
        end,
    })
end

local function openMasterForm()
    if Manager.locked then return openUnlock() end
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
            if not applyChange(new ~= "" and "Master password set" or "Master password turned off") then
                Manager.vault = vault
            end
        end,
    })
end

---@param account SavedAccount
local function askRemove(account)
    askFirst("Remove " .. account.name .. " from the list?", function()
        removeAccount(account)
        applyChange("Removed " .. account.name)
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
    local waitEnd
    if mustSpectate() then
        setStatus("Spectating first...")
        runCmd("spec", true)
        waitEnd = os.clock_real() + SPECTATE_WAIT
    end
    -- the game stands still until the server answers
    afterDraw(function()
        sendLogin(account)
        Manager.asked = nil
        if Manager.loggedIn == nil then setStatus("The game didn't take the login, try again") end
    end, function()
        setStatus("Logging in as " .. account.name .. "...")
    end, function()
        return waitEnd and os.clock_real() < waitEnd and mustSpectate()
    end)
end

---@param account SavedAccount
local function login(account)
    if Manager.asked or Manager.overlay then return end
    if Manager.current == "" or findAccount(Manager.current) then return switchTo(account) end
    askFirst(Manager.current .. " isn't in the list, and the game will forget its password. Switch to " ..
        account.name .. " anyway?", function() switchTo(account) end)
end

---After a rebuild or F1: new elements start shown even under a hidden window, and show() brings the buttons back
local function matchWindow()
    if not window.displayed then
        listHolder:hide()
        footer:hide()
    elseif Manager.locked then
        footer:hide()
    end
end

local function fillList()
    if Manager.locked then footer:hide() else footer:show() end
    if Manager.locked then
        addText(listHolder, 0, listH / 2 - 50, listHolder.size.w, 30, "The list is locked", CENTERMID, SMALL_TEXT)
        addButton(listHolder, (listHolder.size.w - 140) / 2, listH / 2 - 10, 140, BUTTON_H, "Unlock", openUnlock)
        return
    end
    if #Manager.accounts == 0 then
        addText(listHolder, 0, 0, listHolder.size.w, listH, "No accounts yet", CENTERMID, SMALL_TEXT)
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
    local holder = view:addChild({ size = { view.size.w - SCROLLBAR_W, view.size.h } })
    local topLayer = view:addChild({ size = { 1, 1 } }) -- what makeScrollBar redraws, nothing here

    local buttonW = ROW_H - 8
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
        local iconSize = ROW_H - 14
        addIcon(row, 8, (ROW_H - iconSize) / 2, iconSize, ICONS.login)
        local nameX = 16 + iconSize
        addText(row, nameX, 0, row.size.w - nameX - buttonW * 2 - 12, ROW_H, account.name, LEFTMID, TEXT)
        addButton(row, row.size.w - buttonW * 2 - 8, 4, buttonW, ROW_H - 8, nil,
            function() openAccountForm(account) end, ICONS.edit)
        addButton(row, row.size.w - buttonW - 4, 4, buttonW, ROW_H - 8, nil, function() askRemove(account) end,
            ICONS.remove)
        table.insert(rows, row)
    end

    local scrollBar = TBMenu:spawnScrollBar(holder, #rows, ROW_H)
    if #rows * ROW_H > listH then
        for _, row in ipairs(rows) do row:hide(true) end
        holder.scrollBar = scrollBar
        scrollBar:makeScrollBar(holder, rows, topLayer)
    end
end

refreshList = function()
    listHolder:kill(true)
    fillList()
    matchWindow()
end

local half = (bodyW - PAD * 3) / 2
addButton(footer, PAD, 0, half, BUTTON_H, "Add account", function() openAccountForm() end)
addButton(footer, PAD * 2 + half, 0, half, BUTTON_H, "Master password", openMasterForm)

-- Runs on every login, also the game's own login screen's. The game stays on the old account when it fails
add_hook("login", NAME, function(success)
    local asked = Manager.asked
    if success == false then
        Manager.loggedIn = false
        if asked then setStatus("Couldn't log in as " .. asked.name .. ": wrong password or no connection") end
        return
    end
    Manager.loggedIn = true
    Manager.current = asked and asked.name or PlayerInfo.Get().username
    showLoggedIn()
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
    if key ~= 282 or Manager.overlay then return end
    if window.displayed then window:hide(true) else window:show(true) end
    matchWindow()
end)

window.killAction = function()
    remove_hooks(NAME)
    if Manager.overlay then Manager.overlay:kill() end
    if ACCOUNT_MANAGER == handle then ACCOUNT_MANAGER = nil end
end
function handle.quit() window:kill() end

loadAccounts()
Manager.current = PlayerInfo.Get().username
if Manager.locked then
    setStatus("Locked with your master password")
elseif #Manager.unread > 0 then
    setStatus("Couldn't read " .. #Manager.unread .. " saved line(s), kept in the file")
else
    showLoggedIn()
end
refreshList()
if Manager.locked then openUnlock() end
