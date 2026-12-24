-- The script's encryption code: known answers from Python's hashlib and hmac, then seal / unseal
---n bytes, byte i = (i * 7 + n) % 256
local function text(n)
    local out = {}
    for i = 0, n - 1 do out[i + 1] = string.char((i * 7 + n) % 256) end
    return table.concat(out)
end

local DIGEST = {
    [0] = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    [1] = "4bf5122f344554c53bde2ebb8cd2b7e3d1600ad631c385a5d7cce23c7785459a",
    [3] = "6ab0dba1f4f1dfbb37b4f9eeb092c09fca4900ad32bdcd147d8dde35d6c87c35",
    [55] = "81afe5b788dc2ce138ff83d9b20164db75a94d75d2b2432eea4a0ef605088c72",
    [56] = "2aba54f0ac632420a2b502431408866e40e1d5e430df4cd822642c78ab2eb9c1",
    [57] = "903284efbf9100e8ba1614ec65eacacad125e03f857cae7acbf8b73b23e0fdfe",
    [63] = "733d3d4ee79ee67145bf73da13588f6f235d37414fc64b14a2f00f1762792f5e",
    [64] = "79322907b3e9d013d7dc2c2f256674dbf733045cde01df3539271c6f5605feb8",
    [65] = "d85c007c6eb440f085afa2b84f6f2bce4658b240e9f62cb1364bf0485a57e720",
    [119] = "6c87eedf096b345de205b702e5223b73b447a3207791ded3ea007ba15ed6736e",
    [120] = "42500cf6a1e3936d6b9e0bcfe296d654b63255e525487d3634d0b15fde591c4d",
    [127] = "68f6ff710276900c0ffbbc57426f67e00c2e01f0750c7edc25ac06b8ce7a8095",
    [128] = "489d55fea9a73af36b6dd0be7b4117d8e5683386d39544e8a44c99a87f368707",
    [130] = "bfeaa0cf3d24ce3cdc6efadd5d4df78c4619e9e65ac66b1c185a3435d05a19d3",
    [1000] = "6b0df76627243d095b0c4400cb658b7e804dd03461cc03aee8fc8fe0bcada168",
}
local MAC = { -- key, text, HMAC-SHA256
    { text(0), text(0), "b613679a0814d9ec772f95d778c35fc5ff1697c493715653c6c712144292c5ad" },
    { "\001\002\003\004\005", "hi", "4fe60a625bb714f1f3540979eb6142e4d93fd7880780e6eac5f077dec9abbc3a" },
    { "\000\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015\016\017\018\019\020\021\022\023\024\025\026\027\028\029\030\031", text(32), "bdee146d13518b6820433f5d551affa9084a24e349971fe4b15caedba377620e" },
    { "\000\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015\016\017\018\019\020\021\022\023\024\025\026\027\028\029\030\031 \033\034\035\036\037\038\039\040\041\042\043\044\045\046\0470123456789\058\059\060\061\062\063", text(64), "2400ad2cd72b7eba98af1309db3cef6bf716df29a8512ce7a41249e1efcc3366" },
    { "\000\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015\016\017\018\019\020\021\022\023\024\025\026\027\028\029\030\031 \033\034\035\036\037\038\039\040\041\042\043\044\045\046\0470123456789\058\059\060\061\062\063\064", text(9), "574d1ab5f066288bf2fb67c84f21426adebe8142ab50929df79caf62367b18fe" },
    { "\000\003\006\009\012\015\018\021\024\027\030\033\036\039\042\0450369\060\063BEHKNQTWZ\093\096cfilorux\123\126\129\132\135\138\141\144\147\150\153\156\159\162\165\168\171\174\177\180\183\186\189\192\195\198\201\204\207\210\213\216\219\222\225\228\231\234\237\240\243\246\249\252\255\002\005\008\011\014\017\020\023\026\029 \035\038\041\044\047258\059\062ADGJMPSVY\092\095behknqtwz\125\128\131\134\137\140\143\146\149\152\155\158\161\164\167\170\173\176\179\182\185\188\191\194\197\200\203\206\209\212\215\218\221\224\227\230\233\236\239\242\245\248\251\254\001\004\007\010\013\016\019\022\025\028\031\034\037\040\043\046147\058\061\064CFILORU", text(300), "451c2582ed07216d82297520f462cbd206ae0a56b9c95755bd723fe8e6c51136" },
}
local STRETCH = { -- password, salt, rounds, PBKDF2-HMAC-SHA256
    { "password", "salt", 1, "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b" },
    { "password", "salt", 2, "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43" },
    { "password", "salt", 100, "07e6997180cf7f12904f04100d405d34888fdf62af6d506a0ecc23b196fe99d8" },
    { "a b \195\164", "\000\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015", 37, "b2916d5bc27e3e1fe6bef0d6490e8d361f8f0b7a0ee909f1761c3b91bf262a35" },
    { "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx", "\016\017\018\019\020\021\022\023\024\025\026\027\028\029\030\031", 9, "1a212e9cf0d48a9c794ab0d0050282c6cda30573f49eaeb70625f04965861598" },
}
local CIPHER = {
    key = "defghijklmnopqrstuvwxyz\123\124\125\126\127\128\129\130\131",
    nonce = "\000\001\002\003\004\005\006\007\008\009\010\011\012\013\014\015",
    text = "Zed 00ff\010Amy 1234\010Zed 00ff\010Amy 1234\010Zed 00ff\010Amy 1234\010",
    hidden = "fab622db52ea4910c3ac3ced2ec7bf5b6a5e79ea8099510cd38447296c275882110cca24b893fbec1cbd0fa85a283dbece3635661b2f",
}

local passed, failed = 0, 0
local function eq(a, b, what)
    if a == b then passed = passed + 1 else
        failed = failed + 1
        io.write("  FAIL " .. what .. ": expected " .. tostring(b) .. ", got " .. tostring(a) .. "\n")
    end
end

-- the section between these comments, with a fast key: how many rounds is checked on its own
local file = assert(REAL_OPEN(REPO .. "am.lua", "r"))
local source = file:read("*a")
file:close()
local code = source:sub(source:find("-- Encryption:", 1, true), source:find("-- Saved list", 1, true) - 1)
code = (code:gsub("MIN_ROUNDS = 5000", "MIN_ROUNDS = 50"):gsub("UNLOCK_TIME = 1 ", "UNLOCK_TIME = 0 "):gsub("SAMPLE = 500 ", "SAMPLE = 5 "))
local C = assert(loadstring(code .. "\nreturn { digest = digest, toBytes = toBytes, toHex = toHex, fromHex = fromHex,"
    .. " newMac = newMac, sign = sign, stretch = stretch, cipher = cipher, newSalt = newSalt, newVault = newVault,"
    .. " seal = seal, unseal = unseal, LOCKED_LINE = LOCKED_LINE }", "=encryption"))()

for n, hex in pairs(DIGEST) do eq(C.toHex(C.toBytes(C.digest(text(n)))), hex, "SHA-256 of " .. n .. " bytes") end
for i, t in ipairs(MAC) do eq(C.toHex(C.sign(C.newMac(t[1]), t[2])), t[3], "HMAC " .. i) end
for i, t in ipairs(STRETCH) do eq(C.toHex(C.stretch(t[1], t[2], t[3])), t[4], "PBKDF2 " .. i) end
eq(C.toHex(C.cipher(CIPHER.key, CIPHER.nonce, CIPHER.text)), CIPHER.hidden, "cipher")
eq(C.cipher(CIPHER.key, CIPHER.nonce, C.fromHex(CIPHER.hidden)), CIPHER.text, "cipher decrypts")

local vault = C.newVault("master one")
eq(vault.rounds, 50, "the minimum rounds")
do -- how many rounds: the fastest try counts, a slow one doesn't lower it
    local real, times, at = os.clock_real, { 0, 0.9, 1, 1.1, 2, 2.5 }, 0
    local timed = assert(loadstring((code:gsub("UNLOCK_TIME = 0 ", "UNLOCK_TIME = 1 ")) .. "\nreturn newVault"))()
    -- newSalt reads the clock first
    os.clock_real = function() at = at + 1; return times[at - 1] or 0 end
    eq(timed("master one").rounds, 50, "5 rounds in 0.1 s: 50 in a second")
    times, at = { 0, 0.9, 1, 1.05, 2, 2.5 }, 0
    eq(timed("master one").rounds, 99, "twice as fast: twice the rounds")
    os.clock_real = real
end
local line = C.seal(vault, CIPHER.text)
eq(line:find(C.LOCKED_LINE) ~= nil, true, "sealed line format")
local opened, text2 = C.unseal(line, "master one")
eq(text2, CIPHER.text, "unsealed")
eq(opened and opened.key, vault.key, "same key from the password")
eq(C.unseal(line, "master two"), nil, "wrong password refused")
local changed = line:gsub("(locked %d+ %x+ %x+ )(%x)", function(a, c) return a .. (c == "0" and "1" or "0") end)
eq(C.unseal(changed, "master one"), nil, "changed line refused")
eq(select(2, C.unseal(C.seal(vault, ""), "master one")), "", "empty list")
eq(C.seal(vault, "x") ~= C.seal(vault, "x"), true, "new nonce on every seal")
local salts, twice = {}, false
for _ = 1, 500 do
    local salt = C.newSalt()
    twice = twice or salts[salt] ~= nil
    salts[salt] = true
end
eq(twice, false, "salts never repeat")

return passed, failed
