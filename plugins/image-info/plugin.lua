-- Image information for amber's columns: a picture's dimensions and the date a photo
-- was taken (EXIF), read from the start of the file (PNG, JPEG, GIF, WebP, BMP). In the
-- sidebar's details also the camera, lens, exposure and where it was taken (GPS). No
-- program is run and the picture is not decoded: a few bytes are enough.

local M = {}

-- JPEG segments are followed this far into the file at most.
local MAX_SCAN = 512 * 1024
local CHUNK = 65536

-- What was read last, by path, size and change time: both columns ask for the same file.
local memo, memo_count = {}, 0

local function u16(s, i, little)
  if #s < i + 1 then return nil end
  return string.unpack(little and "<I2" or ">I2", s, i)
end

local function u32(s, i, little)
  if #s < i + 3 then return nil end
  return string.unpack(little and "<I4" or ">I4", s, i)
end

local LABELS = {
  dimensions = { en = "Dimensions", pl = "Wymiary", de = "Abmessungen", es = "Dimensiones", lt = "Matmenys", lv = "Izmēri", et = "Mõõtmed", nb = "Dimensjoner", fr = "Dimensions" },
  taken = { en = "Taken", pl = "Zrobione", de = "Aufgenommen", es = "Tomada", lt = "Padaryta", lv = "Uzņemts", et = "Pildistatud", nb = "Tatt", fr = "Prise le" },
  camera = { en = "Camera", pl = "Aparat", de = "Kamera", es = "Cámara", lt = "Fotoaparatas", lv = "Kamera", et = "Kaamera", nb = "Kamera", fr = "Appareil" },
  lens = { en = "Lens", pl = "Obiektyw", de = "Objektiv", es = "Objetivo", lt = "Objektyvas", lv = "Objektīvs", et = "Objektiiv", nb = "Objektiv", fr = "Objectif" },
  exposure = { en = "Exposure", pl = "Ekspozycja", de = "Belichtung", es = "Exposición", lt = "Ekspozicija", lv = "Ekspozīcija", et = "Säritus", nb = "Eksponering", fr = "Exposition" },
  place = { en = "Place", pl = "Miejsce", de = "Ort", es = "Lugar", lt = "Vieta", lv = "Vieta", et = "Koht", nb = "Sted", fr = "Lieu" },
  altitude = { en = "Altitude", pl = "Wysokość", de = "Höhe", es = "Altitud", lt = "Aukštis", lv = "Augstums", et = "Kõrgus", nb = "Høyde", fr = "Altitude" },
}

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

-- The TIFF structure inside an EXIF segment: the orientation and the date taken.
local function exif(t)
  local order = t:sub(1, 2)
  local little = order == "II"
  if not little and order ~= "MM" then return {} end
  local found = {}
  -- The entries of the directory at `at` (0-based in `t`): tag → (type, count, value's place).
  local function entries(at)
    local list = {}
    local n = u16(t, at + 1, little)
    if not n or n > 512 then return list end
    for k = 0, n - 1 do
      local e = at + 2 + k * 12 + 1
      local tag = u16(t, e, little)
      if not tag then break end
      list[tag] = { kind = u16(t, e + 2, little), count = u32(t, e + 4, little), at = e + 8 }
    end
    return list
  end
  local function short(entry)
    return entry and entry.kind == 3 and u16(t, entry.at, little)
  end
  -- The `k`-th (1-based) rational of an entry, as a number.
  local function rational(entry, k)
    if not entry or (entry.kind ~= 5 and entry.kind ~= 10) then return nil end
    local off = u32(t, entry.at, little)
    if not off then return nil end
    local at = off + 1 + ((k or 1) - 1) * 8
    local num, den = u32(t, at, little), u32(t, at + 4, little)
    if not num or not den or den == 0 then return nil end
    if entry.kind == 10 then
      if num >= 0x80000000 then num = num - 0x100000000 end
      if den >= 0x80000000 then den = den - 0x100000000 end
    end
    return num / den
  end
  local function number(entry)
    if not entry then return nil end
    if entry.kind == 3 then return u16(t, entry.at, little) end
    if entry.kind == 4 then return u32(t, entry.at, little) end
    return rational(entry)
  end
  local function ascii(entry)
    if not entry or entry.kind ~= 2 or not entry.count then return nil end
    local place = entry.at
    if entry.count > 4 then
      local off = u32(t, entry.at, little)
      if not off then return nil end
      place = off + 1
    end
    local s = t:sub(place, place + entry.count - 1)
    return (s:gsub("%z.*$", ""))
  end
  local ifd0 = u32(t, 5, little)
  if not ifd0 then return found end
  local first = entries(ifd0)
  found.orientation = short(first[0x0112])
  found.make = ascii(first[0x010F])
  found.model = ascii(first[0x0110])
  local date = ascii(first[0x0132])
  if first[0x8769] then
    local sub = u32(t, first[0x8769].at, little)
    if sub then
      local e = entries(sub)
      date = ascii(e[0x9003]) or ascii(e[0x9004]) or date
      found.exposure = rational(e[0x829A])
      found.fnumber = rational(e[0x829D])
      found.iso = number(e[0x8827])
      found.focal = rational(e[0x920A])
      found.focal35 = number(e[0xA405])
      found.lens = ascii(e[0xA434])
    end
  end
  if first[0x8825] then
    local sub = u32(t, first[0x8825].at, little)
    if sub then
      local g = entries(sub)
      local function degrees(entry)
        local d, m, s = rational(entry, 1), rational(entry, 2), rational(entry, 3)
        if not d then return nil end
        return d + (m or 0) / 60 + (s or 0) / 3600
      end
      local lat, lon = degrees(g[2]), degrees(g[4])
      if lat and lon and not (lat == 0 and lon == 0) then
        found.lat, found.lat_ref = lat, ascii(g[1]) or "N"
        found.lon, found.lon_ref = lon, ascii(g[3]) or "E"
      end
      local alt = rational(g[6])
      if alt then
        local below = g[5] and g[5].kind == 1 and t:byte(g[5].at) == 1
        found.altitude = below and -alt or alt
      end
    end
  end
  -- "2024:05:01 12:30:15" → "2024-05-01 12:30"
  local y, mo, d, h, mi = (date or ""):match("^(%d%d%d%d):(%d%d):(%d%d) (%d%d):(%d%d)")
  if y and y ~= "0000" then found.taken = y .. "-" .. mo .. "-" .. d .. " " .. h .. ":" .. mi end
  return found
end

-- A JPEG: its segments up to the frame's header (SOF), EXIF on the way.
local function jpeg(path, head)
  local found = {}
  local buf, base = head, 0 -- buf holds the file from byte `base` (0-based)
  local pos = 2 -- 0-based offset of the next segment
  local function bytes(at, len)
    if at < base or at + len > base + #buf then
      if at + len > MAX_SCAN then return nil end
      local part = jantar.read_bytes(path, at, math.max(len, CHUNK))
      if not part or #part < len then return nil end
      buf, base = part, at
    end
    return buf:sub(at - base + 1, at - base + len)
  end
  while true do
    local m = bytes(pos, 4)
    if not m or m:byte(1) ~= 0xFF then return found end
    local marker = m:byte(2)
    if marker == 0xFF then
      pos = pos + 1 -- fill byte
    elseif marker == 0xD8 or (marker >= 0xD0 and marker <= 0xD7) or marker == 0x01 then
      pos = pos + 2
    else
      local len = string.unpack(">I2", m, 3)
      if marker >= 0xC0 and marker <= 0xCF and marker ~= 0xC4 and marker ~= 0xC8 and marker ~= 0xCC then
        local sof = bytes(pos + 4, 5)
        if not sof then return found end
        found.h, found.w = string.unpack(">I2", sof, 2), string.unpack(">I2", sof, 4)
        return found
      end
      if marker == 0xE1 and not found.exif and len > 8 then
        local seg = bytes(pos + 4, math.min(len - 2, CHUNK))
        if seg and seg:sub(1, 6) == "Exif\0\0" then
          local e = exif(seg:sub(7))
          for k, v in pairs(e) do found[k] = v end
          found.exif = true
        end
      end
      if marker == 0xD9 or marker == 0xDA then return found end
      pos = pos + 2 + len
    end
  end
end

-- {w, h, taken} of the picture at `path`, or an empty table.
local function inspect(path)
  local head = jantar.read_bytes(path, 0, CHUNK)
  if not head or #head < 12 then return {} end
  if head:sub(1, 8) == "\137PNG\r\n\26\n" then
    return { w = u32(head, 17), h = u32(head, 21) }
  elseif head:sub(1, 3) == "\255\216\255" then
    local j = jpeg(path, head)
    if j.w and j.orientation and j.orientation >= 5 then j.w, j.h = j.h, j.w end
    return j
  elseif head:sub(1, 4) == "GIF8" then
    return { w = u16(head, 7, true), h = u16(head, 9, true) }
  elseif head:sub(1, 2) == "BM" and #head >= 26 then
    local w, h = string.unpack("<i4<i4", head, 19)
    return { w = w, h = math.abs(h) }
  elseif head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "WEBP" and #head >= 30 then
    local kind = head:sub(13, 16)
    if kind == "VP8 " then
      return { w = u16(head, 27, true) & 0x3FFF, h = u16(head, 29, true) & 0x3FFF }
    elseif kind == "VP8L" then
      local b0, b1, b2, b3 = head:byte(22, 25)
      return {
        w = 1 + (((b1 & 0x3F) << 8) | b0),
        h = 1 + (((b3 & 0x0F) << 10) | (b2 << 2) | ((b1 & 0xC0) >> 6)),
      }
    elseif kind == "VP8X" then
      local a1, a2, a3, b1, b2, b3 = head:byte(25, 30)
      return { w = 1 + (a1 | (a2 << 8) | (a3 << 16)), h = 1 + (b1 | (b2 << 8) | (b3 << 16)) }
    end
  end
  return {}
end

local function remembered(path, info)
  local key = path .. "\0" .. info.size .. "\0" .. info.mtime
  local found = memo[key]
  if not found then
    found = inspect(path)
    if memo_count >= 64 then memo, memo_count = {}, 0 end
    memo[key], memo_count = found, memo_count + 1
  end
  return found
end

function M.column(id, path, info)
  local found = remembered(path, info)
  if id == "size" then
    if found.w and found.h and found.w > 0 and found.h > 0 then
      return found.w .. "×" .. found.h
    end
  elseif id == "taken" then
    return found.taken
  end
  return nil
end

-- 0.004 → "1/250 s", 2.5 → "2,5 s"
local function exposure_text(x)
  if x >= 0.3 then return decimal(x, 1) .. " s" end
  return "1/" .. math.floor(1 / x + 0.5) .. " s"
end

function M.details(path, info)
  local f = remembered(path, info)
  local rows = {}
  local function add(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
  if f.w and f.h and f.w > 0 and f.h > 0 then
    local mpx = f.w * f.h / 1e6
    local text = f.w .. " × " .. f.h
    if mpx >= 0.95 then text = text .. " (" .. decimal(mpx, mpx < 10 and 1 or 0) .. " Mpx)" end
    add("dimensions", text)
  end
  add("taken", f.taken)
  local make, model = f.make and f.make:gsub("%s+$", ""), f.model and f.model:gsub("%s+$", "")
  if model and make and model:lower():find(make:lower():match("^%S+") or "", 1, true) == 1 then make = nil end
  local camera = table.concat({ make or "", model or "" }, " "):gsub("^%s+", ""):gsub("%s+$", "")
  add("camera", camera)
  add("lens", f.lens)
  local parts = {}
  if f.fnumber and f.fnumber > 0 then parts[#parts + 1] = "f/" .. decimal(f.fnumber, 1) end
  if f.exposure and f.exposure > 0 then parts[#parts + 1] = exposure_text(f.exposure) end
  if f.iso and f.iso > 0 then parts[#parts + 1] = "ISO " .. math.floor(f.iso) end
  if f.focal and f.focal > 0 then
    local mm = decimal(f.focal, 1) .. " mm"
    if f.focal35 and f.focal35 > 0 and math.abs(f.focal35 - f.focal) >= 1 then
      mm = mm .. " (" .. math.floor(f.focal35) .. " mm FF)"
    end
    parts[#parts + 1] = mm
  end
  add("exposure", table.concat(parts, " · "))
  if f.lat then
    -- Coordinates keep their five places (about a metre).
    local function coord(x)
      local t = string.format("%.5f", x)
      if jantar.lang() ~= "en" then t = t:gsub("%.", ",") end
      return t
    end
    add("place", coord(f.lat) .. "° " .. f.lat_ref .. ", " .. coord(f.lon) .. "° " .. f.lon_ref)
  end
  if f.altitude then add("altitude", math.floor(f.altitude + 0.5) .. " m") end
  return rows
end

return M
