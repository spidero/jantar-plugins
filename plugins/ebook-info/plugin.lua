-- E-books in amber's sidebar: the title, author, publisher, language, date, subject
-- and ISBN of an EPUB (from its package document) or a Kindle book (MOBI, AZW, AZW3,
-- from its EXTH header). No program is run.

local M = {}

local LABELS = {
  title = { en = "Title", pl = "Tytuł", de = "Titel", es = "Título", lt = "Pavadinimas", lv = "Nosaukums", et = "Pealkiri", nb = "Tittel", fr = "Titre" },
  author = { en = "Author", pl = "Autor", de = "Autor", es = "Autor", lt = "Autorius", lv = "Autors", et = "Autor", nb = "Forfatter", fr = "Auteur" },
  publisher = { en = "Publisher", pl = "Wydawca", de = "Verlag", es = "Editorial", lt = "Leidėjas", lv = "Izdevējs", et = "Kirjastus", nb = "Forlag", fr = "Éditeur" },
  language = { en = "Language", pl = "Język", de = "Sprache", es = "Idioma", lt = "Kalba", lv = "Valoda", et = "Keel", nb = "Språk", fr = "Langue" },
  date = { en = "Published", pl = "Wydano", de = "Erschienen", es = "Publicado", lt = "Išleista", lv = "Izdots", et = "Avaldatud", nb = "Utgitt", fr = "Publié" },
  subject = { en = "Subject", pl = "Temat", de = "Thema", es = "Tema", lt = "Tema", lv = "Tēma", et = "Teema", nb = "Emne", fr = "Sujet" },
  isbn = { en = "ISBN", pl = "ISBN", de = "ISBN", es = "ISBN", lt = "ISBN", lv = "ISBN", et = "ISBN", nb = "ISBN", fr = "ISBN" },
  format = { en = "Format", pl = "Format", de = "Format", es = "Formato", lt = "Formatas", lv = "Formāts", et = "Vorming", nb = "Format", fr = "Format" },
  drm = { en = "DRM", pl = "DRM", de = "DRM", es = "DRM", lt = "DRM", lv = "DRM", et = "DRM", nb = "DRM", fr = "DRM" },
  yes = { en = "yes", pl = "tak", de = "ja", es = "sí", lt = "taip", lv = "jā", et = "jah", nb = "ja", fr = "oui" },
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

-- A ZIP's entries from its central directory: { name, method, csize, size, at (the local
-- header) }, at most `most`; nil when it is not a ZIP. `size` is the file's size.
local function zip_entries(path, size, most)
  local from = math.max(0, size - CHUNK)
  local tail = jantar.read_bytes(path, from, math.min(CHUNK, size))
  if not tail then return nil end
  local e
  local i = 1
  while true do
    local j = tail:find("PK\5\6", i, true)
    if not j then break end
    e, i = j, j + 1
  end
  if not e or #tail < e + 21 then return nil end
  local total, cd_size, cd_at = string.unpack("<I2I4I4", tail, e + 10)
  local get = reader(path)
  local list, pos = {}, cd_at
  local stop = cd_at + cd_size
  most = most or 100000
  while pos + 46 <= stop and #list < math.min(total, most) do
    local h = get(pos, 46)
    if not h or h:sub(1, 4) ~= "PK\1\2" then break end
    local flags, method, _, _, _, csize, usize, nlen, xlen, clen = string.unpack("<I2I2I2I2I4I4I4I2I2I2", h, 9)
    local at = string.unpack("<I4", h, 43)
    local name = get(pos + 46, math.max(nlen, 1)) or ""
    list[#list + 1] = {
      name = name:sub(1, nlen), method = method, csize = csize, size = usize, at = at,
      encrypted = (flags & 1) ~= 0,
    }
    pos = pos + 46 + nlen + xlen + clen
  end
  list.total = total
  return list
end

-- The bytes of entry `name` of a ZIP (stored or deflated, at most 64 KiB packed).
local function zip_read(path, list, name)
  for _, en in ipairs(list) do
    if en.name == name then
      local h = jantar.read_bytes(path, en.at, 30)
      if not h or h:sub(1, 4) ~= "PK\3\4" or en.csize > CHUNK then return nil end
      local nlen, xlen = string.unpack("<I2I2", h, 27)
      local data = en.csize > 0 and jantar.read_bytes(path, en.at + 30 + nlen + xlen, en.csize) or ""
      if not data then return nil end
      if en.method == 0 then return data end
      if en.method == 8 then return (inflate(data, 4 * 1048576)) end
      return nil
    end
  end
  return nil
end

local ENTITIES = { amp = "&", lt = "<", gt = ">", quot = '"', apos = "'" }

local function unescape(s)
  return (s:gsub("&(#?x?)(%w+);", function(kind, v)
    if kind == "#" then return utf8.char(tonumber(v) or 63) end
    if kind == "#x" then return utf8.char(tonumber(v, 16) or 63) end
    return ENTITIES[v] or ("&" .. v .. ";")
  end))
end

-- The text of the first element named `tag` (any namespace prefix; `tag` is a Lua
-- pattern), or nil.
local function xml_text(x, tag)
  if not x then return nil end
  local from = 1
  while true do
    local a, b, prefix, name, attrs = x:find("<([%w_%-]*:?)(" .. tag .. ")%f[%s>/]([^>]*)>", from)
    if not a then return nil end
    if attrs:sub(-1) ~= "/" then
      local close = x:find("</" .. prefix:gsub("%p", "%%%0") .. name:gsub("%p", "%%%0") .. "%s*>", b + 1)
      if not close then return nil end
      local body = x:sub(b + 1, close - 1)
      body = body:gsub("<!%[CDATA%[(.-)%]%]>", "%1"):gsub("<[^>]+>", "")
      return trim(unescape(body))
    end
    from = b + 1
  end
end

-- The value of attribute `attr` of the first element `tag`.
local function xml_attr(x, tag, attr)
  if not x then return nil end
  local el = x:match("<[%w_%-]*:?" .. tag .. "%s[^>]*>")
  if not el then return nil end
  local v = el:match("[%s:]" .. attr .. '%s*=%s*"([^"]*)"') or el:match("[%s:]" .. attr .. "%s*=%s*'([^']*)'")
  return v and trim(unescape(v))
end

-- "2024-05-01T12:30:15Z" → "2024-05-01 12:30"
local function iso_date(s)
  if not s then return nil end
  local d, t = s:match("^(%d%d%d%d%-%d%d%-%d%d)T?(%d?%d?:?%d?%d?)")
  if not d then return trim(s) end
  if t and #t == 5 then return d .. " " .. t end
  return d
end

-- Every text of the elements named `tag`, joined.
local function all_texts(x, tag)
  local out = {}
  for attrs, body in x:gmatch("<[%w_]*:?" .. tag .. "%f[%s>]([^>]*)>(.-)</[%w_]*:?" .. tag .. ">") do
    local t = trim(unescape(body:gsub("<[^>]+>", "")))
    if t then out[#out + 1] = t end
  end
  return #out > 0 and table.concat(out, ", ") or nil
end

local function isbn_of(x)
  for body in x:gmatch("<[%w_]*:?identifier%f[%s>][^>]*>(.-)</[%w_]*:?identifier>") do
    local digits = body:gsub("[%-%s]", ""):match("(97[89]%d%d%d%d%d%d%d%d%d%d)") or body:gsub("[%-%s]", ""):match("^urn:isbn:(%d+X?)$")
    if digits then return digits end
  end
  return nil
end

local function epub(path, size)
  local list = zip_entries(path, size, 4000)
  if not list then return nil end
  local container = zip_read(path, list, "META-INF/container.xml")
  local opf_path = container and xml_attr(container, "rootfile", "full%-path")
  local opf = opf_path and zip_read(path, list, opf_path)
  if not opf then return nil end
  local version = opf:match("<package[^>]-version%s*=%s*[\"']([%d%.]+)")
  local f = {
    title = xml_text(opf, "title"), author = all_texts(opf, "creator"), publisher = xml_text(opf, "publisher"),
    language = xml_text(opf, "language"), date = xml_text(opf, "date"), subject = all_texts(opf, "subject"),
    isbn = isbn_of(opf), format = "EPUB" .. (version and (" " .. version) or ""),
  }
  if f.date then f.date = f.date:match("^(%d%d%d%d%-%d%d%-%d%d)") or f.date:match("^(%d%d%d%d)") or f.date end
  for _, en in ipairs(list) do
    if en.name == "META-INF/encryption.xml" or en.name == "META-INF/rights.xml" then f.drm = true end
  end
  return f
end

local EXTH = { [100] = "author", [101] = "publisher", [103] = "description", [104] = "isbn", [105] = "subject",
  [106] = "date", [503] = "title", [524] = "language" }

local function mobi(path)
  local head = jantar.read_bytes(path, 0, 86)
  if not head or #head < 86 then return nil end
  local kind = head:sub(61, 68)
  if kind ~= "BOOKMOBI" and kind ~= "TEXtREAd" then return nil end
  local first = string.unpack(">I4", head, 79)
  local r = jantar.read_bytes(path, first, CHUNK)
  if not r or #r < 132 then return { title = trim(head:sub(1, 32)), format = "PalmDOC" } end
  local f = { format = "MOBI" }
  local encryption = string.unpack(">I2", r, 13)
  if encryption ~= 0 then f.drm = true end
  if r:sub(17, 20) == "MOBI" then
    local hlen, _, encoding, _, version = string.unpack(">I4I4I4I4I4", r, 21)
    if version and version >= 8 then f.format = "KF8 (AZW3)" end
    local name_at, name_len = string.unpack(">I4I4", r, 85)
    if name_at + name_len <= #r then f.title = trim(r:sub(name_at + 1, name_at + name_len)) end
    local exth = string.unpack(">I4", r, 129)
    if (exth & 0x40) ~= 0 then
      local e = 16 + hlen + 1
      if r:sub(e, e + 3) == "EXTH" then
        local count = string.unpack(">I4", r, e + 8)
        local pos = e + 12
        for _ = 1, math.min(count, 500) do
          if pos + 8 > #r then break end
          local t, l = string.unpack(">I4I4", r, pos)
          if l < 8 then break end
          local key = EXTH[t]
          if key and not f[key] then
            local v = r:sub(pos + 8, pos + l - 1)
            if encoding ~= 65001 then v = latin1(v) end
            f[key] = trim(v)
          end
          pos = pos + l
        end
      end
    end
  end
  if f.date then f.date = f.date:match("^(%d%d%d%d%-%d%d%-%d%d)") or f.date end
  if f.isbn then f.isbn = f.isbn:gsub("[%-%s]", "") end
  return f
end

function M.details(path, info)
  local rows, add = rows_maker()
  local head = jantar.read_bytes(path, 0, 4)
  local f
  if head == "PK\3\4" then f = epub(path, info.size) else f = mobi(path) end
  if not f then return rows end
  add("title", f.title)
  add("author", f.author)
  add("publisher", f.publisher)
  add("date", f.date)
  add("language", f.language)
  add("subject", f.subject)
  add("isbn", f.isbn)
  add("format", f.format)
  if f.drm then add("drm", label("yes")) end
  return rows
end

return M
