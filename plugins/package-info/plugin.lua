-- Packages in amber's sidebar: the name, version, architecture, summary, size and
-- dependencies of a Debian package (DEB: its control file when it is plain or gzip,
-- else its name; the installed version from dpkg's status), an RPM (its header) or an
-- AppImage (its type and architecture). No program is run.

local M = {}

local LABELS = {
  package = { en = "Package", pl = "Paczka", de = "Paket", es = "Paquete", lt = "Paketas", lv = "Pakotne", et = "Pakett", nb = "Pakke", fr = "Paquet" },
  version = { en = "Version", pl = "Wersja", de = "Version", es = "Versión", lt = "Versija", lv = "Versija", et = "Versioon", nb = "Versjon", fr = "Version" },
  arch = { en = "Architecture", pl = "Architektura", de = "Architektur", es = "Arquitectura", lt = "Architektūra", lv = "Arhitektūra", et = "Arhitektuur", nb = "Arkitektur", fr = "Architecture" },
  summary = { en = "Summary", pl = "Opis", de = "Beschreibung", es = "Descripción", lt = "Aprašas", lv = "Apraksts", et = "Kirjeldus", nb = "Beskrivelse", fr = "Description" },
  section = { en = "Section", pl = "Sekcja", de = "Bereich", es = "Sección", lt = "Skyrius", lv = "Sadaļa", et = "Jaotis", nb = "Seksjon", fr = "Section" },
  installed_size = { en = "Installed size", pl = "Po instalacji", de = "Installiert", es = "Instalado", lt = "Įdiegus", lv = "Pēc instalēšanas", et = "Paigaldatuna", nb = "Installert", fr = "Une fois installé" },
  depends = { en = "Depends on", pl = "Zależności", de = "Hängt ab von", es = "Depende de", lt = "Priklauso nuo", lv = "Atkarības", et = "Sõltub", nb = "Avhenger av", fr = "Dépend de" },
  maintainer = { en = "Maintainer", pl = "Opiekun", de = "Betreuer", es = "Responsable", lt = "Prižiūrėtojas", lv = "Uzturētājs", et = "Hooldaja", nb = "Vedlikeholder", fr = "Responsable" },
  license = { en = "License", pl = "Licencja", de = "Lizenz", es = "Licencia", lt = "Licencija", lv = "Licence", et = "Litsents", nb = "Lisens", fr = "Licence" },
  homepage = { en = "Home page", pl = "Strona", de = "Webseite", es = "Página web", lt = "Svetainė", lv = "Mājaslapa", et = "Koduleht", nb = "Nettside", fr = "Site web" },
  installed = { en = "Installed", pl = "Zainstalowana", de = "Installiert", es = "Instalado", lt = "Įdiegta", lv = "Instalēta", et = "Paigaldatud", nb = "Installert", fr = "Installé" },
  same = { en = "this version", pl = "ta wersja", de = "diese Version", es = "esta versión", lt = "ši versija", lv = "šī versija", et = "see versioon", nb = "denne versjonen", fr = "cette version" },
  no = { en = "no", pl = "nie", de = "nein", es = "no", lt = "ne", lv = "nē", et = "ei", nb = "nei", fr = "non" },
  format = { en = "Format", pl = "Format", de = "Format", es = "Formato", lt = "Formatas", lv = "Formāts", et = "Vorming", nb = "Format", fr = "Format" },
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

-- dpkg's status read at most (bytes).
local MAX_STATUS = 16 * 1048576

local function control_fields(text)
  local f = {}
  for key, value in text:gmatch("\n?([%w%-]+):[ \t]*([^\n]*)") do
    if not f[key] then f[key] = value end
  end
  return f
end

-- The members of an ar archive: name → { at, size }.
local function ar_members(path)
  local get = reader(path)
  local list, pos = {}, 8
  for _ = 1, 16 do
    local h = get(pos, 60)
    if not h or #h < 60 then break end
    local name = h:sub(1, 16):gsub("%s+$", ""):gsub("/$", "")
    local size = tonumber((h:sub(49, 58):gsub("%s", ""))) or 0
    list[name] = { at = pos + 60, size = size }
    pos = pos + 60 + size + (size % 2)
  end
  return list
end

-- The file `want` (as "./control" or "control") in a tar held in `t`.
local function tar_file(t, want)
  local pos = 1
  while pos + 511 <= #t do
    local name = t:sub(pos, pos + 99):gsub("%z.*$", "")
    if name == "" then break end
    local len = tonumber((t:sub(pos + 124, pos + 135):gsub("[%z%s]", "")), 8) or 0
    if name:gsub("^%./", "") == want then return t:sub(pos + 512, pos + 511 + len) end
    pos = pos + 512 + ((len + 511) // 512) * 512
  end
  return nil
end

-- gzip's body: the bytes after its header, inflated.
local function gunzip(g)
  if g:sub(1, 2) ~= "\31\139" then return nil end
  local flags, at = g:byte(4), 11
  if (flags & 4) ~= 0 then at = at + 2 + string.unpack("<I2", g, at) end
  if (flags & 8) ~= 0 then at = (g:find("\0", at, true) or #g) + 1 end
  if (flags & 16) ~= 0 then at = (g:find("\0", at, true) or #g) + 1 end
  if (flags & 2) ~= 0 then at = at + 2 end
  return (inflate(g:sub(at), 4 * 1048576))
end

-- What dpkg's status says of package `name`: its fields, or nil.
local function dpkg_status(name)
  local path = "/var/lib/dpkg/status"
  local needle = "\nPackage: " .. name .. "\n"
  local pos, carry = 0, "\n"
  while pos < MAX_STATUS do
    local part = jantar.read_bytes(path, pos, CHUNK)
    if not part or #part == 0 then return nil end
    local text = carry .. part
    local at = text:find(needle, 1, true)
    if at then
      local rest = text:sub(at + 1)
      if #rest < 4096 then rest = rest .. (jantar.read_bytes(path, pos + #part, 8192) or "") end
      local stanza = rest:match("^(.-)\n\n") or rest
      return control_fields(stanza)
    end
    carry = text:sub(-#needle)
    pos = pos + #part
  end
  return nil
end

local function deb(path, name)
  local f = { format = "Debian (DEB)" }
  local members = ar_members(path)
  local control
  for member, m in pairs(members) do
    if member:match("^control%.tar") and m.size <= CHUNK then
      local data = jantar.read_bytes(path, m.at, m.size)
      if data and member == "control.tar" then control = tar_file(data, "control")
      elseif data and member == "control.tar.gz" then
        local t = gunzip(data)
        control = t and tar_file(t, "control")
      elseif data and jantar.unpack and (member == "control.tar.xz" or member == "control.tar.zst") then
        -- Unpacked by amber (Jantar 0.15); older ones leave it to the file's name.
        local t = jantar.unpack(data, member:sub(-2) == "xz" and "xz" or "zstd")
        control = t and tar_file(t, "control")
      end
    end
  end
  local c = control and control_fields("\n" .. control) or {}
  f.package, f.version, f.arch = c.Package, c.Version, c.Architecture
  if not f.package then
    -- name_version_arch.deb (a version's ':' is written as "%3a")
    local p, v, a = name:match("^([^_]+)_([^_]+)_([^_]+)%.deb$")
    f.package, f.version, f.arch = p, v and v:gsub("%%3a", ":"), a
  end
  if not f.package then return f end
  local s = dpkg_status(f.package)
  if s and (s.Status or ""):find("installed", 1, true) and not (s.Status or ""):find("not%-installed") then
    f.installed = s.Version == f.version and label("same") or s.Version
  else
    f.installed = label("no")
  end
  local d = next(c) and c or (s or {})
  f.summary = d.Description
  f.section = d.Section
  f.maintainer = d.Maintainer and d.Maintainer:gsub("%s*<.*$", "")
  f.homepage = d.Homepage
  f.installed_size = tonumber(d["Installed-Size"] or "") and bytes_text(tonumber(d["Installed-Size"]) * 1024)
  f.depends = d.Depends
  return f
end

local RPM_TAGS = { [1000] = "package", [1001] = "version", [1002] = "release", [1004] = "summary",
  [1009] = "size", [1014] = "license", [1020] = "homepage", [1022] = "arch", [1049] = "requires" }

local function rpm(path)
  local get = reader(path)
  local function header(at)
    local h = get(at, 16)
    if not h or h:sub(1, 3) ~= "\142\173\232" then return nil end
    local count, size = string.unpack(">I4I4", h, 9)
    return count, size
  end
  local count, size = header(96)
  if not count then return nil end
  local main = 96 + 16 + count * 16 + size
  main = main + (8 - main % 8) % 8
  count, size = header(main)
  if not count or count > 4000 then return nil end
  local index_at, store_at = main + 16, main + 16 + count * 16
  local f = { format = "RPM" }
  for k = 0, count - 1 do
    local e = get(index_at + k * 16, 16)
    if not e then break end
    local tag, kind, off, n = string.unpack(">I4I4I4I4", e)
    local key = RPM_TAGS[tag]
    if key and off < size then
      if kind == 4 then
        local v = get(store_at + off, 4)
        if v then f[key] = string.unpack(">I4", v) end
      elseif kind == 6 or kind == 9 or kind == 8 then
        local v = get(store_at + off, math.min(4096, size - off)) or ""
        if kind == 8 then
          local names, i = {}, 1
          for _ = 1, math.min(n, 200) do
            local z = v:find("\0", i, true)
            if not z then break end
            local s = v:sub(i, z - 1)
            if not s:match("^rpmlib%(") and not s:match("^/") then names[#names + 1] = s end
            i = z + 1
          end
          f[key] = table.concat(names, ", ")
        else
          f[key] = v:match("^[^%z]*")
        end
      end
    end
  end
  if f.release then f.version = (f.version or "?") .. "-" .. f.release end
  if f.size then f.installed_size = bytes_text(f.size) end
  f.depends = f.requires
  return f
end

local MACHINES = { [3] = "i386", [62] = "x86_64", [40] = "arm", [183] = "aarch64", [243] = "riscv64" }

local function appimage(path, name)
  local h = jantar.read_bytes(path, 0, 20)
  if not h or #h < 20 or h:sub(1, 4) ~= "\127ELF" or h:sub(9, 10) ~= "AI" then return nil end
  local f = { format = "AppImage " .. h:byte(11) }
  f.arch = MACHINES[string.unpack("<I2", h, 19)]
  f.package, f.version = name:match("^(.-)[%-_]v?(%d[%w%.]*)[%-_]")
  if not f.package then f.package = name:gsub("%.[Aa]pp[Ii]mage$", "") end
  return f
end

function M.details(path, info)
  local rows, add = rows_maker()
  local head = jantar.read_bytes(path, 0, 8) or ""
  local name = info.name or ""
  local f
  if head == "!<arch>\n" then f = deb(path, name)
  elseif head:sub(1, 4) == "\237\171\238\219" then f = rpm(path)
  elseif head:sub(1, 4) == "\127ELF" then f = appimage(path, name) end
  if not f then return rows end
  add("package", f.package)
  add("version", f.version)
  add("arch", f.arch)
  add("summary", f.summary)
  add("section", f.section)
  add("installed_size", f.installed_size)
  if f.depends then
    local list = {}
    for dep in (f.depends .. ","):gmatch("%s*([^,]-)%s*,") do
      local short = dep:gsub("%s*%(.-%)", ""):gsub("%s*|.*$", "")
      if short ~= "" then list[#list + 1] = short end
    end
    if #list > 0 then
      local text = table.concat(list, ", ", 1, math.min(#list, 6))
      if #list > 6 then text = text .. " … (" .. #list .. ")" end
      add("depends", text)
    end
  end
  add("license", f.license)
  add("maintainer", f.maintainer)
  add("homepage", f.homepage)
  add("installed", f.installed)
  add("format", f.format)
  return rows
end

return M
