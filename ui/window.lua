-- The window and its fixed parts, with places for the list and the buttons

---@type AccountManager
local Manager = ...
local Widgets = Manager.Widgets
local PAD, ROW_H, BUTTON_H, ICON_BUTTON = Widgets.PAD, Widgets.ROW_H, Widgets.BUTTON_H, Widgets.ICON_BUTTON

local WINDOW_W, WINDOW_H = 360, 484 -- 8 rows
local TOP, TITLE_H, STATUS_H = 15, 30, 36
local FOOT_GAP, FOOT_H, BOTTOM = 10, 15, 6

local window, area = TBMenu:spawnMoveableWindow({
    x = (WIN_W - WINDOW_W) / 2, y = (WIN_H - WINDOW_H) / 2, w = WINDOW_W, h = WINDOW_H
})
-- interactive: clicks don't reach the fight behind
local body = area:addChild({ interactive = true })
local bodyW, bodyH = body.size.w, body.size.h
local innerW = bodyW - PAD * 2

Widgets.addText(body, PAD, TOP, innerW, TITLE_H, "Account Manager", CENTER, 0.9, FONTS.MEDIUM)
for i, text in ipairs({ "F1 shows/hides window", "script by joopez" }) do
    Widgets.addText(body, PAD, bodyH - BOTTOM - FOOT_H * (3 - i), innerW, FOOT_H, text, CENTER, 0.8, FONTS.SMALL)
end

local statusY = TOP + TITLE_H
local listY = statusY + STATUS_H
local buttonsY = bodyH - BOTTOM - FOOT_H * 2 - FOOT_GAP - BUTTON_H
local lockX = bodyW - PAD - 4 - ICON_BUTTON -- above the rows' last button
local statusX = bodyW - lockX + 6 -- keeps the text centered beside the lock
local statusLine = body:addChild({ pos = { statusX, statusY }, size = { bodyW - statusX * 2, STATUS_H } })

---@class Window
local Window = { element = window }
Window.listH = math.floor((buttonsY - PAD - listY) / ROW_H) * ROW_H
Window.listHolder = body:addChild({ pos = { PAD, listY }, size = { innerW, Window.listH } })
Window.lockHolder = body:addChild({
    pos = { lockX, statusY + (STATUS_H - ICON_BUTTON) / 2 }, size = { ICON_BUTTON, ICON_BUTTON }
})
Window.buttonHolder = body:addChild({ pos = { PAD, buttonsY }, size = { innerW, BUTTON_H } }) -- hidden while locked

---@param text string
function Window.setStatus(text)
    Widgets.setText(statusLine, text, CENTERMID, Widgets.TEXT)
end

function Window.showLoggedIn()
    if Manager.current ~= "" then return Window.setStatus("Logged in as " .. Manager.current) end
    Window.setStatus(#Manager.accounts > 0 and "Click an account to log in" or "Not logged in")
end

---New elements and show() bring back parts that should stay hidden
function Window.matchParts()
    if not window.displayed then
        Window.listHolder:hide()
        Window.lockHolder:hide()
        Window.buttonHolder:hide()
    elseif Manager.locked then
        Window.buttonHolder:hide()
    end
end

function Window.toggle()
    if window.displayed then window:hide(true) else window:show(true) end
    Window.matchParts()
end

---Runs fn on the third frame, so new text is drawn before the game stands still
---@param fn function
---@param waitWhile (fun(): boolean?)? holds fn back while true
function Window.afterDraw(fn, waitWhile)
    local frames = 0
    add_hook("draw2d", Manager.HOOKS, function()
        if frames == 0 and waitWhile and waitWhile() then return end
        frames = frames + 1
        if frames < 3 then return end
        remove_hook("draw2d", Manager.HOOKS)
        fn()
    end)
end

return Window
