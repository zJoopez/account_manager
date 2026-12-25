-- The window and its fixed parts: title, who's logged in, the places for the list and the buttons, footer

---@type AccountManager
local Manager = ...
local Widgets = Manager.Widgets
local PAD, ROW_H, BUTTON_H, ICON_BUTTON = Widgets.PAD, Widgets.ROW_H, Widgets.BUTTON_H, Widgets.ICON_BUTTON

local WINDOW_W, WINDOW_H = 360, 484 -- 8 rows
local TOP, TITLE_H, STATUS_H = 15, 30, 36
local FOOT_GAP, FOOT_H, BOTTOM = 10, 15, 6 -- title and footer as in Replay Focus

local window, area = TBMenu:spawnMoveableWindow({
    x = (WIN_W - WINDOW_W) / 2, y = (WIN_H - WINDOW_H) / 2, w = WINDOW_W, h = WINDOW_H
})
-- interactive: clicks between the buttons don't reach the fight behind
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
local statusX = bodyW - lockX + 6 -- as much room left of the text as the lock takes on the right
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

---After a rebuild or F1: new elements start shown even under a hidden window, and show() brings the buttons back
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

---Runs fn on the third frame, after new text has been drawn: the game stands still during fn
---@param fn function
---@param waitWhile (fun(): boolean?)? holds the count back while it returns true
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
