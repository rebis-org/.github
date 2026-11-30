local M = {}

local K = {
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
}

local function rrot(x, n)
  return ((x >> n) | (x << (32 - n))) & 0xFFFFFFFF
end

local function words(msg)
  local H = {
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  }
  local bits = #msg * 8
  msg = msg .. "\x80"
  while (#msg % 64) ~= 56 do
    msg = msg .. "\x00"
  end
  msg = msg .. string.pack(">I4>I4", bits >> 32, bits & 0xFFFFFFFF)
  local W = {}
  for b = 1, #msg, 64 do
    for i = 1, 16 do
      W[i] = string.unpack(">I4", msg, b + (i - 1) * 4)
    end
    for i = 17, 64 do
      local x, y = W[i - 15], W[i - 2]
      local s0 = (rrot(x, 7) ~ rrot(x, 18) ~ (x >> 3)) & 0xFFFFFFFF
      local s1 = (rrot(y, 17) ~ rrot(y, 19) ~ (y >> 10)) & 0xFFFFFFFF
      W[i] = (W[i - 16] + s0 + W[i - 7] + s1) & 0xFFFFFFFF
    end
    local a, c, d, e, f, g, h
    local bb
    a, bb, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
    for i = 1, 64 do
      local S1 = (rrot(e, 6) ~ rrot(e, 11) ~ rrot(e, 25)) & 0xFFFFFFFF
      local ch = ((e & f) ~ (~e & g)) & 0xFFFFFFFF
      local t1 = (h + S1 + ch + K[i] + W[i]) & 0xFFFFFFFF
      local S0 = (rrot(a, 2) ~ rrot(a, 13) ~ rrot(a, 22)) & 0xFFFFFFFF
      local mj = ((a & bb) ~ (a & c) ~ (bb & c)) & 0xFFFFFFFF
      local t2 = (S0 + mj) & 0xFFFFFFFF
      h, g, f, e, d, c, bb, a = g, f, e, (d + t1) & 0xFFFFFFFF, c, bb, a, (t1 + t2) & 0xFFFFFFFF
    end
    H[1] = (H[1] + a) & 0xFFFFFFFF
    H[2] = (H[2] + bb) & 0xFFFFFFFF
    H[3] = (H[3] + c) & 0xFFFFFFFF
    H[4] = (H[4] + d) & 0xFFFFFFFF
    H[5] = (H[5] + e) & 0xFFFFFFFF
    H[6] = (H[6] + f) & 0xFFFFFFFF
    H[7] = (H[7] + g) & 0xFFFFFFFF
    H[8] = (H[8] + h) & 0xFFFFFFFF
  end
  return H
end

local function hex(H)
  return string.format("%08x%08x%08x%08x%08x%08x%08x%08x", table.unpack(H))
end

local PACK8 = string.rep(">I4", 8)

local function bytes(H)
  return string.pack(PACK8, table.unpack(H))
end

function M.sha256(msg)
  return hex(words(msg))
end

function M.sha256_bytes(msg)
  return bytes(words(msg))
end

local function pad(key, byte)
  key = key .. string.rep("\0", 64 - #key)
  local out = {}
  for i = 1, 64 do
    out[i] = string.char(key:byte(i) ~ byte)
  end
  return table.concat(out)
end

local function hmac_words(key, msg)
  if #key > 64 then
    key = M.sha256_bytes(key)
  end
  return words(pad(key, 0x5C) .. bytes(words(pad(key, 0x36) .. msg)))
end

function M.hmac(key, msg)
  return hex(hmac_words(key, msg))
end

function M.hmac_bytes(key, msg)
  return bytes(hmac_words(key, msg))
end

local ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

function M.crockford(bytes8)
  assert(#bytes8 == 8, "crockford needs exactly 8 bytes")
  local hi, lo = string.unpack(">I4>I4", bytes8)
  local out = {}
  for g = 0, 12 do
    local v = 0
    for b = g * 5, g * 5 + 4 do
      local bit = 0
      if b < 32 then
        bit = (hi >> (31 - b)) & 1
      elseif b < 64 then
        bit = (lo >> (63 - b)) & 1
      end
      v = v * 2 + bit
    end
    out[g + 1] = ALPHABET:sub(v + 1, v + 1)
  end
  return table.concat(out)
end

function M.check_code(secret, digest_hex)
  local c = M.crockford(M.hmac_bytes(secret, digest_hex):sub(1, 8))
  return c:sub(1, 5) .. "-" .. c:sub(6, 10) .. "-" .. c:sub(11, 13)
end

function M.digest(parts)
  return M.sha256(table.concat(parts))
end

local CODE39 = {
  ["0"] = "nnnwwnwnn",
  ["1"] = "wnnwnnnnw",
  ["2"] = "nnwwnnnnw",
  ["3"] = "wnwwnnnnn",
  ["4"] = "nnnwwnnnw",
  ["5"] = "wnnwwnnnn",
  ["6"] = "nnwwwnnnn",
  ["7"] = "nnnwnnwnw",
  ["8"] = "wnnwnnwnn",
  ["9"] = "nnwwnnwnn",
  ["A"] = "wnnnnwnnw",
  ["B"] = "nnwnnwnnw",
  ["C"] = "wnwnnwnnn",
  ["D"] = "nnnnwwnnw",
  ["E"] = "wnnnwwnnn",
  ["F"] = "nnwnwwnnn",
  ["G"] = "nnnnnwwnw",
  ["H"] = "wnnnnwwnn",
  ["I"] = "nnwnnwwnn",
  ["J"] = "nnnnwwwnn",
  ["K"] = "wnnnnnnww",
  ["L"] = "nnwnnnnww",
  ["M"] = "wnwnnnnwn",
  ["N"] = "nnnnwnnww",
  ["O"] = "wnnnwnnwn",
  ["P"] = "nnwnwnnwn",
  ["Q"] = "nnnnnnwww",
  ["R"] = "wnnnnnwwn",
  ["S"] = "nnwnnnwwn",
  ["T"] = "nnnnwnwwn",
  ["U"] = "wwnnnnnnw",
  ["V"] = "nwwnnnnnw",
  ["W"] = "wwwnnnnnn",
  ["X"] = "nwnnwnnnw",
  ["Y"] = "wwnnwnnnn",
  ["Z"] = "nwwnwnnnn",
  ["-"] = "nwnnnnwnw",
  ["."] = "wwnnnnwnn",
  [" "] = "nwwnnnwnn",
  ["$"] = "nwnwnwnnn",
  ["/"] = "nwnwnnnwn",
  ["+"] = "wnnnnwnwn",
  ["%"] = "nnnwnwnwn",
  ["*"] = "wnnnwnwnn",
}

function M.barcode(payload, narrow, wide, height)
  local parts = {}
  local x = narrow * 10
  local msg = "*" .. payload .. "*"
  for i = 1, #msg do
    local pat = CODE39[msg:sub(i, i)]
    if pat then
      for j = 1, 9 do
        local w = (pat:sub(j, j) == "w") and wide or narrow
        if j % 2 == 1 then
          parts[#parts + 1] = string.format(
            "fill unitsquare xscaled %.3fmm yscaled %.3fmm shifted (%.3fmm,0);",
            w,
            height,
            x
          )
          x = x + w
        else
          x = x + w
        end
      end
      x = x + narrow
    end
  end
  return table.concat(parts)
end

function M.selftest()
  assert(
    M.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    "SHA-256 of abc"
  )
  assert(
    M.sha256("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    "SHA-256 of the empty string"
  )
  assert(
    M.hmac(string.rep("\11", 20), "Hi There")
      == "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
    "HMAC-SHA-256 RFC 4231 case 1"
  )
  assert(
    M.hmac("Jefe", "what do ya want for nothing?")
      == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
    "HMAC-SHA-256 RFC 4231 case 2"
  )
  assert(M.crockford(string.rep("\0", 8)) == "0000000000000", "Crockford encoding of zero bytes")
  assert(M.crockford(string.rep("\255", 8)) == "ZZZZZZZZZZZZY", "Crockford encoding of 0xFF bytes")
  local cc = M.check_code("test-secret", M.sha256("abc"))
  assert(#cc == 15 and cc:match("^%w%w%w%w%w%-%w%w%w%w%w%-%w%w%w$") ~= nil, "check code shape")
  assert(cc:find("[ILOU]") == nil, "check code contains ambiguous characters")
  return true
end

return M
