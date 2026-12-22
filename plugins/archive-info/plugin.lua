-- Archives in amber's sidebar: how many files and folders a ZIP (also JAR, APK, CBZ) or
-- a tar holds, how big they are unpacked and how well they are packed; the size inside
-- a gzip file; the format of 7z, RAR, xz, bzip2 and zstd. Read from the archive's
-- directory and headers. No program is run.

local M = {}

local LABELS = {
  format = { en = "Format", pl = "Format", de = "Format", es = "Formato", lt = "Formatas", lv = "Formāts", et = "Vorming", nb = "Format", fr = "Format" },
  files = { en = "Files", pl = "Pliki", de = "Dateien", es = "Archivos", lt = "Failai", lv = "Faili", et = "Faile", nb = "Filer", fr = "Fichiers" },
  folders = { en = "Folders", pl = "Katalogi", de = "Ordner", es = "Carpetas", lt = "Aplankai", lv = "Mapes", et = "Kaustu", nb = "Mapper", fr = "Dossiers" },
  unpacked = { en = "Unpacked", pl = "Po rozpakowaniu", de = "Entpackt", es = "Descomprimido", lt = "Išpakavus", lv = "Atpakotā veidā", et = "Lahtipakituna", nb = "Utpakket", fr = "Décompressé" },
  ratio = { en = "Packed to", pl = "Spakowane do", de = "Gepackt auf", es = "Comprimido al", lt = "Suspausta iki", lv = "Saspiests līdz", et = "Pakitud", nb = "Pakket til", fr = "Compressé à" },
  inside = { en = "Inside", pl = "W środku", de = "Darin", es = "Dentro", lt = "Viduje", lv = "Iekšā", et = "Sees", nb = "Inni", fr = "Contenu" },
  encrypted = { en = "Encrypted", pl = "Zaszyfrowane", de = "Verschlüsselt", es = "Cifrado", lt = "Užšifruota", lv = "Šifrēts", et = "Krüpteeritud", nb = "Kryptert", fr = "Chiffré" },
  yes = { en = "yes", pl = "tak", de = "ja", es = "sí", lt = "taip", lv = "jā", et = "jah", nb = "ja", fr = "oui" },
  some = { en = "%d files", pl = "%d plików", de = "%d Dateien", es = "%d archivos", lt = "%d failų", lv = "%d faili", et = "%d faili", nb = "%d filer", fr = "%d fichiers" },
  more = { en = "%d or more", pl = "%d lub więcej", de = "%d oder mehr", es = "%d o más", lt = "%d ar daugiau", lv = "%d vai vairāk", et = "%d või rohkem", nb = "%d eller flere", fr = "%d ou plus" },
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

-- Entries of a tar read at most (each is a read of its header).
local MAX_TAR = 20000

local function zip_info(path, size, name)
  local list = zip_entries(path, size)
  if not list then return nil end
  local f = { format = "ZIP", files = 0, folders = 0, unpacked = 0, packed = 0 }
  local lower = name:lower()
  if lower:match("%.jar$") then f.format = "Java (JAR)"
  elseif lower:match("%.apk$") then f.format = "Android (APK)"
  elseif lower:match("%.cbz$") then f.format = "Comic (CBZ)" end
  for _, en in ipairs(list) do
    if en.name:sub(-1) == "/" then f.folders = f.folders + 1
    else
      f.files = f.files + 1
      f.unpacked, f.packed = f.unpacked + en.size, f.packed + en.csize
      if en.encrypted then f.encrypted = true end
    end
  end
  f.more = #list < (list.total or 0)
  return f
end

local function octal(s)
  s = s:gsub("[%z%s]", "")
  return tonumber(s, 8) or 0
end

local function tar_info(path, size, format)
  local get = reader(path)
  local f = { format = format or "tar", files = 0, folders = 0, unpacked = 0, plain = true }
  local pos, n = 0, 0
  while pos + 512 <= size and n < MAX_TAR do
    local h = get(pos, 512)
    if not h or h:byte(1) == 0 then break end
    if h:sub(258, 262) ~= "ustar" and not h:sub(149, 156):match("^[%d ]+%z? ?$") then return nil end
    local len, kind = octal(h:sub(125, 136)), h:sub(157, 157)
    if kind == "5" then f.folders = f.folders + 1
    elseif kind == "0" or kind == "\0" or kind == "7" then
      f.files, f.unpacked = f.files + 1, f.unpacked + len
    end
    pos = pos + 512 + ((len + 511) // 512) * 512
    n = n + 1
  end
  f.more = n >= MAX_TAR
  return f
end

local function gzip_info(path, size, name)
  local h = jantar.read_bytes(path, 0, 512)
  if not h or #h < 10 then return nil end
  local f = { format = "gzip" }
  local flags = h:byte(4)
  if (flags & 8) ~= 0 then
    local at = 11
    if (flags & 4) ~= 0 then at = at + 2 + string.unpack("<I2", h, 11) end
    f.inside = h:match("^([^%z]+)", at)
  end
  if size < 4294967296 then
    local t = jantar.read_bytes(path, size - 4, 4)
    if t and #t == 4 then f.unpacked = string.unpack("<I4", t) end
  end
  if name:lower():match("%.tgz$") or name:lower():match("%.tar%.gz$") then f.format = "tar + gzip" end
  return f
end

function M.details(path, info)
  local rows, add = rows_maker()
  local name = info.name or ""
  local head = jantar.read_bytes(path, 0, 512) or ""
  local f
  if head:sub(1, 4) == "PK\3\4" or head:sub(1, 4) == "PK\5\6" then f = zip_info(path, info.size, name)
  elseif head:sub(1, 2) == "\31\139" then f = gzip_info(path, info.size, name)
  elseif #head >= 512 and head:sub(258, 262) == "ustar" then f = tar_info(path, info.size)
  elseif head:sub(1, 6) == "7z\188\175\39\28" then f = { format = "7z " .. head:byte(7) .. "." .. head:byte(8) }
  elseif head:sub(1, 7) == "Rar!\26\7\0" then f = { format = "RAR 4" }
  elseif head:sub(1, 8) == "Rar!\26\7\1\0" then f = { format = "RAR 5" }
  elseif head:sub(1, 6) == "\253" .. "7zXZ\0" then f = { format = "xz" }
  elseif head:sub(1, 3) == "BZh" then f = { format = "bzip2" }
  elseif head:sub(1, 4) == "\40\181\47\253" then f = { format = "zstd" }
  end
  if not f then return rows end
  add("format", f.format)
  add("inside", f.inside)
  if f.files then
    local files = tostring(f.files)
    if f.more then files = string.format(label("more"), f.files) end
    add("files", files)
    if f.folders > 0 then add("folders", tostring(f.folders)) end
  end
  if f.unpacked then add("unpacked", bytes_text(f.unpacked)) end
  if f.unpacked and f.unpacked > 0 and not f.more and not f.plain then
    local packed = f.packed or info.size
    add("ratio", decimal(packed * 100 / f.unpacked, 0) .. " %")
  end
  if f.encrypted then add("encrypted", label("yes")) end
  return rows
end

return M
