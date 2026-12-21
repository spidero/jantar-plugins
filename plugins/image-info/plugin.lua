-- Image information for amber's columns: a picture's dimensions and the date a photo
-- was taken (EXIF), read from the start of the file (PNG, JPEG, GIF, WebP, BMP). No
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
  local date = ascii(first[0x0132])
  if first[0x8769] then
    local sub = u32(t, first[0x8769].at, little)
    if sub then
      local e = entries(sub)
      date = ascii(e[0x9003]) or ascii(e[0x9004]) or date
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
          found.exif, found.orientation, found.taken = true, e.orientation, e.taken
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

function M.column(id, path, info)
  local key = path .. "\0" .. info.size .. "\0" .. info.mtime
  local found = memo[key]
  if not found then
    found = inspect(path)
    if memo_count >= 64 then memo, memo_count = {}, 0 end
    memo[key], memo_count = found, memo_count + 1
  end
  if id == "size" then
    if found.w and found.h and found.w > 0 and found.h > 0 then
      return found.w .. "×" .. found.h
    end
  elseif id == "taken" then
    return found.taken
  end
  return nil
end

return M
