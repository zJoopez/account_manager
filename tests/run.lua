-- Offline tests: the script's encryption, then a click-through on the game's own UI code.
-- From the am folder: lua5.1 tests/run.lua [a game's data/script folder]
-- The default folder is the one this repo sits in; give another install's to test its UI code (5.76 and up).
-- Writes only TEMP/account_manager_test_* files; never reads the real accounts.dat
ROOT = arg[1] or ".."
REPO = "./"
BOX = (os.getenv("TEMP") or ".") .. "/account_manager_test_"
LONG = ("f"):rep(29) -- zips/<LONG>/am.lua: 41 characters, one too many for the script to know its path

local function clean()
    for _, folder in ipairs({ "am", "renamed", "zips_" .. LONG }) do
        for _, name in ipairs({ "_accounts.dat", "_accounts_backup.dat" }) do os.remove(BOX .. folder .. name) end
    end
end

clean()
dofile("tests/env.lua")
local write = io.write -- the game's UI code replaces print
local cryptoPassed, cryptoFailed = dofile("tests/crypto.lua")
write("encryption: " .. cryptoPassed .. " passed, " .. cryptoFailed .. " failed\n")
local passed, failed = dofile("tests/walkthrough.lua")
write("click-through on " .. ROOT .. ": " .. passed .. " passed, " .. failed .. " failed\n")
clean()
os.exit(cryptoFailed + failed == 0 and 0 or 1)
