-- The forms that change the list: add or edit an account, remove one, the master password

---@type AccountManager
local Manager = ...
local Storage, Dialogs = Manager.Storage, Manager.Dialogs

local GOOD_LENGTH = 12 -- characters, a shorter master password gets a tip

---@class Forms
local Forms = {}

---Saves the list and shows it again
---@return boolean
function Forms.applyChange()
    local saved = Storage.save()
    if not saved then Manager.say("Couldn't write accounts.dat, not saved", COLORS.RED) end
    Manager.List.refresh()
    return saved
end

---@param account SavedAccount? the one to edit, none: a new one
---@param typed string[]? name and password to go on with
function Forms.openAccount(account, typed)
    if Manager.locked then return end -- a save would replace the locked list
    -- editing shows the saved password without asking: the unlock was the check
    typed = typed or account and { account.name, account.pass } or {}
    Dialogs.openForm({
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
            local taken = Storage.find(name)
            local function save()
                Storage.remove(account)
                Storage.remove(taken)
                table.insert(Manager.accounts, { name = name, pass = pass })
                Forms.applyChange()
            end
            if not taken or taken == account then return save() end
            return nil, function()
                Dialogs.ask(taken.name .. " is already saved. Replace it?", save,
                    function() Forms.openAccount(account, values) end)
            end
        end,
    })
end

---@param account SavedAccount
function Forms.askRemove(account)
    Dialogs.ask("Remove " .. account.name .. " from the list?", function()
        Storage.remove(account)
        Forms.applyChange()
    end)
end

function Forms.openMaster()
    if Manager.locked then return end -- a save would replace the locked list
    local vault = Manager.vault
    Dialogs.openForm({
        title = vault and "Change the master password" or "Set a master password",
        fields = { { label = "New password", secret = true }, { label = "Repeat it", secret = true } },
        note = vault and "Leave the new one empty to turn it off" or "If you forget it, the saved list is lost",
        confirm = "Save",
        busy = "Saving...",
        onConfirm = function(values)
            local new, repeated = values[1], values[2]
            if new ~= repeated then return "The new passwords aren't the same" end
            if not vault and new == "" then return "Fill in both fields" end
            Manager.vault = new ~= "" and Manager.Crypto.newVault(new) or nil
            if Forms.applyChange() then
                local tip = utf8.safe_len(new) < GOOD_LENGTH and ", a longer one is safer" or ""
                Manager.say(new ~= "" and "Master password set" .. tip or "Master password turned off", COLORS.VIOLET)
            else
                Manager.vault = vault
                Manager.List.refresh()
            end
        end,
    })
end

return Forms
