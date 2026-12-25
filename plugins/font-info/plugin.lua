-- Fonts in amber's sidebar: a TrueType or OpenType font's family, style, version,
-- designer, glyphs and weight (TTF, OTF, TTC, WOFF; WOFF2 unpacked by amber, Jantar
-- 0.15), read from its name, maxp and OS/2 tables. No program is run.

local M = {}

local LABELS = {
  family = { en = "Family", pl = "Rodzina", de = "Familie", es = "Familia", lt = "Šeima", lv = "Saime", et = "Perekond", nb = "Familie", fr = "Famille" },
  style = { en = "Style", pl = "Styl", de = "Stil", es = "Estilo", lt = "Stilius", lv = "Stils", et = "Stiil", nb = "Stil", fr = "Style" },
  weight = { en = "Weight", pl = "Grubość", de = "Strichstärke", es = "Grosor", lt = "Storis", lv = "Biezums", et = "Paksus", nb = "Vekt", fr = "Graisse" },
  version = { en = "Version", pl = "Wersja", de = "Version", es = "Versión", lt = "Versija", lv = "Versija", et = "Versioon", nb = "Versjon", fr = "Version" },
  designer = { en = "Designer", pl = "Projektant", de = "Gestalter", es = "Diseñador", lt = "Dizaineris", lv = "Dizainers", et = "Kujundaja", nb = "Designer", fr = "Créateur" },
  glyphs = { en = "Glyphs", pl = "Glify", de = "Glyphen", es = "Glifos", lt = "Glifai", lv = "Glifi", et = "Glüüfe", nb = "Glyfer", fr = "Glyphes" },
  format = { en = "Format", pl = "Format", de = "Format", es = "Formato", lt = "Formatas", lv = "Formāts", et = "Vorming", nb = "Format", fr = "Format" },
  fonts = { en = "Fonts", pl = "Czcionki", de = "Schriften", es = "Fuentes", lt = "Šriftai", lv = "Fonti", et = "Fonte", nb = "Skrifter", fr = "Polices" },
  license = { en = "License", pl = "Licencja", de = "Lizenz", es = "Licencia", lt = "Licencija", lv = "Licence", et = "Litsents", nb = "Lisens", fr = "Licence" },
}

local CHUNK = 65536

local function label(key)
  local l = LABELS[key]
  return l[jantar.lang()] or l.en
end

-- A decimal number in the interface language's way (a comma but in English).
local function decimal(x, places)
  local s = string.format("%." .. places .. "f", x)
  if places > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  if jantar.lang() ~= "en" then s = s:gsub("%.", ",") end
  return s
end

-- 1234567 → "1,2 MB"
local function bytes_text(n)
  local units = { "B", "KB", "MB", "GB", "TB" }
  local i = 1
  while n >= 1024 and i < #units do n, i = n / 1024, i + 1 end
  if i == 1 then return string.format("%d B", n) end
  return decimal(n, n < 10 and 1 or 0) .. " " .. units[i]
end

local function trim(s)
  if not s then return nil end
  s = s:gsub("%z.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

local function latin1(s)
  return (s:gsub("[\128-\255]", function(c) return utf8.char(c:byte()) end))
end

local function utf8_or_latin1(s)
  if utf8.len(s) then return s end
  return latin1(s)
end

-- Bytes of the file at `path` from `at` (0-based), `len` of them (at most CHUNK), read a
-- window at a time.
local function reader(path)
  local buf, base = "", 0
  return function(at, len)
    if at < 0 or len < 1 or len > CHUNK then return nil end
    if at < base or at + len > base + #buf then
      local part = jantar.read_bytes(path, at, CHUNK)
      if not part or #part < len then return nil end
      buf, base = part, at
    end
    return buf:sub(at - base + 1, at - base + len)
  end
end

local function rows_maker()
  local rows = {}
  return rows, function(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
end

-- Raw DEFLATE (RFC 1951), enough for the small files inside documents and packages: the
-- bytes, or nil and why. At most `limit` bytes come out.
local LEN_BASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEN_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
  4097, 6145, 8193, 12289, 16385, 24577 }
local DIST_EXTRA = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

local function inflate(data, limit)
  limit = limit or 1048576
  local pos, buf, nbits = 1, 0, 0
  local out, n = {}, 0
  local function bits(k)
    while nbits < k do
      local b = data:byte(pos)
      if not b then error("cut") end
      pos, buf, nbits = pos + 1, buf | (b << nbits), nbits + 8
    end
    local v = buf & ((1 << k) - 1)
    buf, nbits = buf >> k, nbits - k
    return v
  end
  -- A Huffman code from code lengths: counts per length and symbols in code order.
  local function huffman(lengths, count)
    local counts, offs, syms = {}, {}, {}
    for i = 0, 15 do counts[i] = 0 end
    for s = 0, count - 1 do counts[lengths[s] or 0] = counts[lengths[s] or 0] + 1 end
    counts[0] = 0
    offs[1] = 0
    for i = 1, 14 do offs[i + 1] = offs[i] + counts[i] end
    for s = 0, count - 1 do
      local l = lengths[s] or 0
      if l > 0 then syms[offs[l]] = s offs[l] = offs[l] + 1 end
    end
    return { counts = counts, syms = syms }
  end
  local function decode(h)
    local code, first, index = 0, 0, 0
    for len = 1, 15 do
      code = code | bits(1)
      local c = h.counts[len]
      if code - c < first then return h.syms[index + code - first] end
      index, first = index + c, (first + c) << 1
      code = code << 1
    end
    error("bad code")
  end
  local fixed_lit, fixed_dist
  local ok, err = pcall(function()
    repeat
      local last, kind = bits(1), bits(2)
      if kind == 0 then
        buf, nbits = 0, 0
        local len = data:byte(pos) | (data:byte(pos + 1) << 8)
        pos = pos + 4
        for i = 0, len - 1 do n = n + 1 out[n] = data:byte(pos + i) end
        pos = pos + len
      else
        local lit, dist
        if kind == 1 then
          if not fixed_lit then
            local l = {}
            for s = 0, 143 do l[s] = 8 end
            for s = 144, 255 do l[s] = 9 end
            for s = 256, 279 do l[s] = 7 end
            for s = 280, 287 do l[s] = 8 end
            fixed_lit = huffman(l, 288)
            local d = {}
            for s = 0, 29 do d[s] = 5 end
            fixed_dist = huffman(d, 30)
          end
          lit, dist = fixed_lit, fixed_dist
        elseif kind == 2 then
          local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
          local cl = {}
          for i = 1, ncode do cl[ORDER[i]] = bits(3) end
          local ch = huffman(cl, 19)
          local lengths, i = {}, 0
          while i < nlen + ndist do
            local s = decode(ch)
            if s < 16 then lengths[i] = s i = i + 1
            else
              local rep, v = 0, 0
              if s == 16 then rep, v = 3 + bits(2), lengths[i - 1]
              elseif s == 17 then rep = 3 + bits(3)
              else rep = 11 + bits(7) end
              for _ = 1, rep do lengths[i] = v i = i + 1 end
            end
          end
          local ll, dl = {}, {}
          for s = 0, nlen - 1 do ll[s] = lengths[s] end
          for s = 0, ndist - 1 do dl[s] = lengths[nlen + s] end
          lit, dist = huffman(ll, nlen), huffman(dl, ndist)
        else
          error("bad block")
        end
        while true do
          local s = decode(lit)
          if s < 256 then
            n = n + 1 out[n] = s
          elseif s == 256 then
            break
          else
            local len = LEN_BASE[s - 256] + bits(LEN_EXTRA[s - 256])
            local ds = decode(dist)
            local d = DIST_BASE[ds + 1] + bits(DIST_EXTRA[ds + 1])
            for _ = 1, len do n = n + 1 out[n] = out[n - d] end
          end
          if n > limit then error("too long") end
        end
      end
    until last == 1 or n > limit
  end)
  if not ok and n == 0 then return nil, err end
  local parts = {}
  for i = 1, n, 4096 do parts[#parts + 1] = string.char(table.unpack(out, i, math.min(i + 4095, n))) end
  return table.concat(parts)
end

local WEIGHTS = { [100] = "Thin", [200] = "ExtraLight", [300] = "Light", [400] = "Regular", [500] = "Medium",
  [600] = "SemiBold", [700] = "Bold", [800] = "ExtraBold", [900] = "Black" }

local function utf16be(s)
  local out = {}
  for i = 1, #s - 1, 2 do
    local u = (s:byte(i) << 8) | s:byte(i + 1)
    if u ~= 0 and (u < 0xD800 or u > 0xDFFF) then out[#out + 1] = utf8.char(u) end
  end
  return table.concat(out)
end

-- The tables of the font at `at`: tag → bytes, read through `table_bytes`.
local function sfnt_dir(get, at)
  local h = get(at, 12)
  if not h then return nil end
  local n = string.unpack(">I2", h, 5)
  local dir = {}
  for k = 0, math.min(n, 64) - 1 do
    local e = get(at + 12 + k * 16, 16)
    if not e then break end
    local tag, _, off, len = string.unpack(">c4I4I4I4", e)
    dir[tag] = { off = off, len = len }
  end
  return dir, h:sub(1, 4)
end

local function woff_dir(get)
  local h = get(0, 44)
  if not h then return nil end
  local n = string.unpack(">I2", h, 13)
  local dir = {}
  for k = 0, math.min(n, 64) - 1 do
    local e = get(44 + k * 20, 20)
    if not e then break end
    local tag, off, clen, len = string.unpack(">c4I4I4I4", e)
    dir[tag] = { off = off, len = len, clen = clen }
  end
  return dir, h:sub(5, 8)
end

-- WOFF2's known tables, by the index its directory gives instead of a tag.
local WOFF2_TAGS = { "cmap", "head", "hhea", "hmtx", "maxp", "name", "OS/2", "post", "cvt ", "fpgm",
  "glyf", "loca", "prep", "CFF ", "VORG", "EBDT", "EBLC", "gasp", "hdmx", "kern", "LTSH", "PCLT", "VDMX",
  "vhea", "vmtx", "BASE", "GDEF", "GPOS", "GSUB", "EBSC", "JSTF", "MATH", "CBDT", "CBLC", "COLR", "CPAL",
  "SVG ", "sbix", "acnt", "avar", "bdat", "bloc", "bsln", "cvar", "fdsc", "feat", "fmtx", "fvar", "gvar",
  "hsty", "just", "lcar", "mort", "morx", "opbd", "prop", "trak", "Zapf", "Silf", "Glat", "Gloc", "Feat",
  "Sill" }
-- Of a WOFF2 font only so much is read and unpacked (the tables wanted come early).
local WOFF2_PACKED, WOFF2_PLAIN = 1048576, 2097152
local WANTED = { name = true, ["OS/2"] = true, maxp = true }

-- A UIntBase128 of WOFF2 at `at` of `s`: the number and where the next field starts.
local function base128(s, at)
  local n = 0
  for i = 0, 4 do
    local b = s:byte(at + i)
    if not b or (i == 0 and b == 0x80) then return nil end
    n = (n << 7) | (b & 0x7f)
    if b & 0x80 == 0 then return n, at + i + 1 end
  end
  return nil
end

-- A WOFF2 font's tables, read from its brotli stream unpacked: (tag → place in it, a
-- reader of it, flavor), or nil (a collection, an amber without jantar.unpack).
local function woff2_dir(path, get)
  local h = get(0, 48)
  if not h or not jantar.unpack then return nil end
  local flavor, _, n, _, _, packed = string.unpack(">c4I4I2I2I4I4", h, 5)
  if flavor == "ttcf" then return nil end
  local d = jantar.read_bytes(path, 48, CHUNK)
  if not d then return nil end
  local dir, at, stream, need = {}, 1, 0, 0
  for _ = 1, n do
    local flags = d:byte(at)
    if not flags then return nil end
    at = at + 1
    local tag = WOFF2_TAGS[(flags & 0x3f) + 1]
    if flags & 0x3f == 0x3f then
      tag, at = d:sub(at, at + 3), at + 4
    end
    local orig, len
    orig, at = base128(d, at)
    if not orig or not tag then return nil end
    len = orig
    local transform = flags >> 6
    local transformed = (tag == "glyf" or tag == "loca") and transform == 0 or (tag ~= "glyf" and tag ~= "loca" and transform ~= 0)
    if transformed then
      len, at = base128(d, at)
      if not len then return nil end
    end
    dir[tag] = { off = stream, len = len }
    if WANTED[tag] then need = math.max(need, stream + len) end
    stream = stream + len
  end
  if need == 0 or need > WOFF2_PLAIN then return nil end
  local parts, start = {}, 48 + at - 1
  for pos = 0, math.min(packed, WOFF2_PACKED) - 1, CHUNK do
    local part = jantar.read_bytes(path, start + pos, math.min(CHUNK, packed - pos))
    if not part or #part == 0 then break end
    parts[#parts + 1] = part
  end
  local plain = jantar.unpack(table.concat(parts), "brotli", need)
  if not plain then return nil end
  local function from_plain(off, len)
    if off < 0 or off + len > #plain then return nil end
    return plain:sub(off + 1, off + len)
  end
  return dir, flavor, from_plain
end

local function table_of(get, dir, tag)
  local t = dir[tag]
  if not t or t.len > CHUNK then return nil end
  if t.clen and t.clen < t.len then
    if t.clen > CHUNK then return nil end
    local z = get(t.off, t.clen)
    return z and inflate(z:sub(3), t.len)
  end
  return get(t.off, t.len)
end

-- Name `id` of a name table: Windows English, else any Windows, else Mac Roman.
local function name_of(nt, id)
  if not nt or #nt < 6 then return nil end
  local count, base = string.unpack(">I2I2", nt, 3)
  local best, rank = nil, 0
  for k = 0, count - 1 do
    local at = 7 + k * 12
    if at + 11 > #nt then break end
    local pid, eid, lid, nid, len, off = string.unpack(">I2I2I2I2I2I2", nt, at)
    if nid == id then
      local s = nt:sub(base + off + 1, base + off + len)
      local r, text = 0, nil
      if pid == 3 and (eid == 1 or eid == 10) then
        text, r = utf16be(s), lid == 0x0409 and 3 or 2
      elseif pid == 0 then
        text, r = utf16be(s), 2
      elseif pid == 1 and eid == 0 then
        text, r = latin1(s), 1
      end
      if text and r > rank then best, rank = text, r end
    end
  end
  return trim(best)
end

function M.details(path, info)
  local rows, add = rows_maker()
  local get = reader(path)
  local h = get(0, 12)
  if not h then return rows end
  local magic = h:sub(1, 4)
  local dir, flavor, count
  if magic == "wOFF" then
    dir, flavor = woff_dir(get)
  elseif magic == "ttcf" then
    count = string.unpack(">I4", h, 9)
    local first = get(12, 4)
    if first then dir, flavor = sfnt_dir(get, string.unpack(">I4", first)) end
  elseif magic == "\0\1\0\0" or magic == "OTTO" or magic == "true" then
    dir, flavor = sfnt_dir(get, 0)
  elseif magic == "wOF2" then
    dir, flavor, get = woff2_dir(path, get)
    if not dir then
      add("format", "WOFF2")
      return rows
    end
  else
    return rows
  end
  if not dir then return rows end
  local nt = table_of(get, dir, "name")
  add("family", name_of(nt, 16) or name_of(nt, 1))
  add("style", name_of(nt, 17) or name_of(nt, 2))
  local os2 = table_of(get, dir, "OS/2")
  if os2 and #os2 >= 6 then
    local w = string.unpack(">I2", os2, 5)
    add("weight", w .. (WEIGHTS[w] and (" (" .. WEIGHTS[w] .. ")") or ""))
  end
  local version = name_of(nt, 5)
  if version then version = version:gsub("^[Vv]ersion%s*", ""):gsub(";.*$", "") end
  add("version", version)
  add("designer", name_of(nt, 9) or name_of(nt, 8))
  local maxp = table_of(get, dir, "maxp")
  if maxp and #maxp >= 6 then add("glyphs", tostring(string.unpack(">I2", maxp, 5))) end
  local license = name_of(nt, 13)
  if license then
    local short = license:match("SIL Open Font License[^%.,;]*") or license:match("Apache License[^%.,;]*")
      or license:match("GNU [^%.,;]+") or (#license <= 60 and license)
    add("license", short)
  end
  local fmt = flavor == "OTTO" and "OpenType (CFF)" or "TrueType"
  if magic == "wOFF" then fmt = "WOFF, " .. fmt end
  if magic == "wOF2" then fmt = "WOFF2, " .. fmt end
  if magic == "ttcf" then fmt = fmt .. " (TTC)" end
  add("format", fmt)
  if count and count > 1 then add("fonts", tostring(count)) end
  return rows
end

return M
