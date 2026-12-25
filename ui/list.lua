-- The accounts in rows, or the master password's field while the list is locked

---@type AccountManager
local Manager = ...
local Widgets, Window, Forms = Manager.Widgets, Manager.Window, Manager.Forms
local addIcon, addButton, setText = Widgets.addIcon, Widgets.addButton, Widgets.setText
local ROW_H, BUTTON_H, FIELD_H, ICON_BUTTON = Widgets.ROW_H, Widgets.BUTTON_H, Widgets.FIELD_H, Widgets.ICON_BUTTON
local ICONS = Widgets.ICONS
local listHolder, lockHolder, listH = Window.listHolder, Window.lockHolder, Window.listH

local SCROLLBAR_W = 18

---@class List
local List = {}

---The master password's button: bright while one is set, none while the list is locked
local function fillLock()
    lockHolder:kill(true)
    if Manager.locked then return end
    local button = addButton(lockHolder, 0, 0, ICON_BUTTON, ICON_BUTTON, {}, Forms.openMaster)
    -- no smaller than the button: wide margins in the image
    addIcon(button, 0, 0, ICON_BUTTON, ICON_BUTTON, ICONS.lock, Manager.vault and 1 or 0.4)
    local popup = TBMenu:displayPopup(button, Manager.vault and "Change the master password" or "Set a master password")
    if popup then popup:moveTo(-popup.size.w, ICON_BUTTON + 4) end -- negative x: from the right edge
end

---The master password's field in place of the locked list. It starts with the keyboard, a click elsewhere, Esc or
---F1 gives that back to the game
local function fillUnlock()
    local panelW, panelH = listHolder.size.w, listH + Widgets.PAD + BUTTON_H -- Add account's place too, hidden now
    local panel = listHolder:addChild({ size = { panelW, panelH }, bgColor = { 0, 0, 0, 0.15 } })
    local iconSize, lineH = 48, 30
    local x, w = 20, panelW - 40
    local y = (panelH - iconSize - lineH - FIELD_H - BUTTON_H - Widgets.LINK_H - 20) / 2
    addIcon(panel, (panelW - iconSize) / 2, y, iconSize, iconSize, ICONS.lock)
    y = y + iconSize
    local line = Widgets.addText(panel, x, y, w, lineH, "The list is locked")
    y = y + lineH + 6
    local field = Widgets.addField(panel, x, y, w, {
        hint = "Master password", secret = true, style = Widgets.PANEL_BUTTON
    })

    local busy = false
    local function confirm()
        if busy then return end
        Widgets.focusField(field)
        local password = Widgets.fieldValue(field)
        if password == "" then return end
        busy = true
        setText(line, "Unlocking...")
        Window.afterDraw(function()
            busy = false
            if not Manager.Storage.unlock(password) then return setText(line, "Wrong password") end
            List.reportUnread()
            List.refresh()
        end)
    end
    y = y + FIELD_H + 8
    addButton(panel, x, y, w, BUTTON_H, { label = "Unlock", style = Widgets.PANEL_BUTTON }, confirm)
    Widgets.addLink(panel, y + BUTTON_H + 6, "Forgot it?", function()
        if busy then return end
        Manager.Dialogs.ask("Delete the locked list and start a new one? The accounts in it can't be brought back.",
            function()
                Manager.locked = nil
                Forms.applyChange()
            end, function() Widgets.focusField(field) end)
    end)

    field:addEnterAction(confirm)
    -- F1 on the press: the release then reaches every script's own F1. Esc on the release: the game's menu opens on
    -- it, and only a focused field stops that
    field:addKeyboardHandlers(function(key)
        if key == Widgets.F1 then Widgets.dropFocus(field) end
    end, function(key)
        if key == Widgets.ESC then Widgets.dropFocus(field) end
    end)
    field.killAction = function() Widgets.dropFocus(field) end
    Widgets.focusField(field)
end

---@param holder UIElement
---@param i integer
---@param account SavedAccount
---@return UIElement
local function addRow(holder, i, account)
    local isCurrent = account.name:lower() == Manager.current:lower()
    local row = holder:addChild({
        pos = { 0, (i - 1) * ROW_H },
        size = { holder.size.w, ROW_H },
        interactive = true,
        bgColor = isCurrent and TB_MENU_DEFAULT_LIGHTER_COLOR or { 0, 0, 0, i % 2 == 0 and 0 or 0.1 },
        hoverColor = { 0, 0, 0, 0.3 },
        pressedColor = { 0, 0, 0, 0.4 },
    })
    row:addMouseUpHandler(function() Manager.Login.start(account) end)
    -- on the row, not a button: the whole row logs in
    if isCurrent then
        addIcon(row, 5, 4, ICON_BUTTON, ICON_BUTTON, ICONS.current)
    else
        addIcon(row, 9, 0, ROW_H / 2, ROW_H, ICONS.login) -- the image is half as wide as it's high
    end

    local nameX = 36
    local removeX = row.size.w - ICON_BUTTON - 4
    local editX = removeX - ICON_BUTTON - 4
    Widgets.addText(row, nameX, 0, editX - 4 - nameX, ROW_H, account.name, LEFTMID, Widgets.TEXT)
    addButton(row, editX, 4, ICON_BUTTON, ICON_BUTTON, { icon = ICONS.edit },
        function() Forms.openAccount(account) end)
    addButton(row, removeX, 4, ICON_BUTTON, ICON_BUTTON, { icon = ICONS.remove },
        function() Forms.askRemove(account) end)
    return row
end

local function fillList()
    if Manager.locked then return fillUnlock() end
    Window.buttonHolder:show()
    if #Manager.accounts == 0 then
        Widgets.addText(listHolder, 0, 0, listHolder.size.w, listH, "No accounts yet")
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
    for i, account in ipairs(Manager.accounts) do rows[i] = addRow(holder, i, account) end
    if not scrolls then return end
    local scrollBar = TBMenu:spawnScrollBar(holder, #rows, ROW_H)
    for _, row in ipairs(rows) do row:hide(true) end
    holder.scrollBar = scrollBar
    scrollBar:makeScrollBar(holder, rows, topLayer)
end

function List.reportUnread()
    if #Manager.unread == 0 then return end
    Manager.say("Couldn't read " .. #Manager.unread .. " saved line(s), kept in the file", COLORS.RED)
end

function List.refresh()
    Window.showLoggedIn()
    listHolder:kill(true)
    Widgets.releaseKeyboard()
    fillLock()
    fillList()
    Window.matchParts()
end

addButton(Window.buttonHolder, 0, 0, Window.buttonHolder.size.w, BUTTON_H, { label = "Add account" },
    function() Forms.openAccount() end)

return List
