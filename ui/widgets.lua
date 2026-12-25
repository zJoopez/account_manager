-- Building blocks: icons, buttons, texts, text fields, and who has the keyboard

local GAME_ICONS = "../textures/menu/general/buttons/"

---@class Widgets
local Widgets = {
    FONT = FONTS.LMEDIUM,
    TEXT = 0.7, -- text scales
    SMALL_TEXT = 0.6,
    PAD = 10,
    ROW_H = 34,
    BUTTON_H = 36,
    FIELD_H = 32,
    ICON_BUTTON = 26, -- fits a row
    LINK_H = 26,
    ESC = 27, -- key codes
    F1 = 282,
    ICONS = {
        login = GAME_ICONS .. "arrowright.tga",
        edit = GAME_ICONS .. "edit.tga",
        remove = GAME_ICONS .. "trash.tga",
        current = GAME_ICONS .. "checkmark.tga",
        lock = GAME_ICONS .. "locked.tga",
    },
}
local FONT, SMALL_TEXT, FIELD_H = Widgets.FONT, Widgets.SMALL_TEXT, Widgets.FIELD_H
local SHOW_W = 60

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
Widgets.PANEL_BUTTON = PANEL_BUTTON

-- Icons and texts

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
function Widgets.addIcon(parent, x, y, w, h, image, alpha)
    local element = parent:addChild({ pos = { x, y }, size = { w, h } })
    element.imageColor = { 1, 1, 1, alpha or 1 }
    element:updateImage(image)
    icons[element] = image
end

function Widgets.reloadIcons()
    for element, image in pairs(icons) do
        if element.destroyed then
            icons[element] = nil
        else
            element.bgImage = nil -- the old id is no longer this image: not unloaded
            element:updateImage(image, nil, true)
        end
    end
end

---@param element UIElement
---@param text string
---@param align UIElementTextAlign? default CENTERMID
---@param scale number? default SMALL_TEXT
---@param font FontId? default FONT
function Widgets.setText(element, text, align, scale, font)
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
---@return UIElement
function Widgets.addText(parent, x, y, w, h, text, align, scale, font)
    local element = parent:addChild({ pos = { x, y }, size = { w, h } })
    Widgets.setText(element, text, align, scale, font)
    return element
end

-- Buttons

---@param button UIElement
---@param label string
local function setLabel(button, label)
    button:addAdaptedText(false, label, nil, nil, FONT, CENTERMID, SMALL_TEXT)
end

---@class ButtonLook
---@field label string?
---@field icon string?
---@field style ButtonStyle? default BUTTON

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param h number
---@param look ButtonLook
---@param onClick function
---@return UIElement
function Widgets.addButton(parent, x, y, w, h, look, onClick)
    local style = look.style or BUTTON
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
    if look.label then setLabel(button, look.label) end
    if look.icon then
        local size = math.min(w, h) - 8
        Widgets.addIcon(button, (w - size) / 2, (h - size) / 2, size, size, look.icon)
    end
    button:addMouseUpHandler(onClick)
    return button
end

---A text to click, centered in its parent. No background: it brightens under the mouse
---@param parent UIElement
---@param y number
---@param text string
---@param onClick function
function Widgets.addLink(parent, y, text, onClick)
    local w = get_string_length(text, FONT) * SMALL_TEXT + 16
    local link = parent:addChild({
        pos = { (parent.size.w - w) / 2, y },
        size = { w, Widgets.LINK_H },
        interactive = true,
        uiColor = { 1, 1, 1, 0.75 },
    })
    Widgets.setText(link, text)
    link:addCustomDisplay(true, function() link.uiColor[4] = link.hoverState == BTN_NONE and 0.75 or 1 end, true)
    link:addMouseUpHandler(onClick)
end

-- The keyboard

---toriui keeps killed text fields that had lost focus in its keyboard list, and the game's keys stay blocked
function Widgets.releaseKeyboard()
    local dead
    for i = #UIKeyboardHandler, 1, -1 do
        if UIKeyboardHandler[i].destroyed then dead = table.remove(UIKeyboardHandler, i) end
    end
    if dead then dead:disableMenuKeyboard() end
end

---@param field UIElement
function Widgets.focusField(field)
    for _, element in ipairs(UIKeyboardHandler) do element.keyboard = element.permanentListener end
    field.btnDown()
    field.keyboard = true
    disable_camera_movement()
end

---Gives the keys back to the game
---@param field UIElement
function Widgets.dropFocus(field)
    if not field.keyboard and not field.menuKeyboardId then return end
    field.keyboard = false
    field:disableMenuKeyboard()
    enable_camera_movement()
end

-- Text fields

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

---@class FieldOptions
---@field text string?
---@field hint string shown while it's empty
---@field secret boolean? drawn as stars, with a Show button in the width
---@field style ButtonStyle? the Show button's

---@param parent UIElement
---@param x number
---@param y number
---@param w number
---@param options FieldOptions
---@return UIElement
function Widgets.addField(parent, x, y, w, options)
    local rect = { x = x, y = y, w = options.secret and w - SHOW_W - 6 or w, h = FIELD_H }
    local field = TBMenu:spawnTextField2(parent, rect, options.text or "", options.hint, {
        fontId = FONT, textScale = SMALL_TEXT, textAlign = LEFTMID, darkerMode = true, autoCompletion = false,
    })
    if not options.secret then return field end
    local shown, toggle = false, nil
    maskField(field, function() return not shown end)
    toggle = Widgets.addButton(parent, x + w - SHOW_W, y, SHOW_W, FIELD_H, { label = "Show", style = options.style },
        function()
            shown = not shown
            setLabel(toggle, shown and "Hide" or "Show")
            Widgets.focusField(field)
        end)
    return field
end

---@param field UIElement
---@return string text pasted text often brings a space or a line end along
function Widgets.fieldValue(field)
    return field.textfieldstr[1]:match("^%s*(.-)%s*$")
end

return Widgets
