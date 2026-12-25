-- What opens over the game, one at a time: a question, or a form with text fields

---@type AccountManager
local Manager = ...
local Widgets = Manager.Widgets
local setText, focusField = Widgets.setText, Widgets.focusField
local PAD, BUTTON_H, FIELD_H, ESC = Widgets.PAD, Widgets.BUTTON_H, Widgets.FIELD_H, Widgets.ESC

local FORM_W, LABEL_W, FIELD_STEP = 420, 110, 40

---@class Dialogs
local Dialogs = {}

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
        Widgets.releaseKeyboard()
        enable_camera_movement()
    end
    return overlay
end

---The game's confirm popup. Enter and Esc answer it too
---@param question string
---@param onYes function
---@param onNo function?
function Dialogs.ask(question, onYes, onNo)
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
function Dialogs.openForm(options)
    local overlay = openOverlay(function() return TBMenu:spawnWindowOverlay(TB_MENU_HUB_GLOBALID) end)
    if not overlay then return end
    local w, h = FORM_W, 126 + #options.fields * FIELD_STEP
    local box = overlay:addChild({
        pos = { (WIN_W - w) / 2, (WIN_H - h) / 2 },
        size = { w, h },
        bgColor = TB_MENU_DEFAULT_BG_COLOR,
        shapeType = ROUNDED,
        rounded = 5,
        interactive = true,
    })
    Widgets.addText(box, PAD, 0, w - PAD * 2, 40, options.title, CENTERMID, Widgets.TEXT)

    local fields = {}
    for i, spec in ipairs(options.fields) do
        local y = 4 + i * FIELD_STEP
        Widgets.addText(box, PAD, y, LABEL_W, FIELD_H, spec.label, LEFTMID)
        fields[i] = Widgets.addField(box, PAD + LABEL_W, y, w - PAD * 2 - LABEL_W, {
            text = spec.text, hint = spec.label, secret = spec.secret
        })
    end
    local noteLine = Widgets.addText(box, PAD, 42 + #fields * FIELD_STEP, w - PAD * 2, 26, options.note or "")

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
        for i, field in ipairs(fields) do values[i] = Widgets.fieldValue(field) end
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
        Manager.Window.afterDraw(function()
            if not overlay.destroyed then finish() end
        end)
    end

    local buttonY, buttonW = h - PAD - BUTTON_H, (w - PAD * 3) / 2
    Widgets.addButton(box, PAD, buttonY, buttonW, BUTTON_H, { label = "Cancel" }, close)
    Widgets.addButton(box, PAD * 2 + buttonW, buttonY, buttonW, BUTTON_H, { label = options.confirm }, confirm)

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

return Dialogs
