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

---@class Crypto
return {
    LOCKED_LINE = LOCKED_LINE,
    newVault = newVault,
    seal = seal,
    unseal = unseal,
    toHex = toHex,
    fromHex = fromHex,
}
