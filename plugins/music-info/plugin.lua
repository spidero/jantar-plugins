-- Music information for amber's sidebar: the artist, title, album, year, genre and track
-- of a song and how long it plays, with its bitrate and sample rate, read from the file's
-- tags and headers (MP3 with ID3, FLAC, Ogg Vorbis and Opus, M4A). No program is run.

local M = {}

local CHUNK = 65536

local LABELS = {
  artist = { en = "Artist", pl = "Wykonawca", de = "Interpret", es = "Artista", lt = "Atlikėjas", lv = "Izpildītājs", et = "Esitaja", nb = "Artist", fr = "Artiste" },
  title = { en = "Title", pl = "Tytuł", de = "Titel", es = "Título", lt = "Pavadinimas", lv = "Nosaukums", et = "Pealkiri", nb = "Tittel", fr = "Titre" },
  album = { en = "Album", pl = "Album", de = "Album", es = "Álbum", lt = "Albumas", lv = "Albums", et = "Album", nb = "Album", fr = "Album" },
  album_artist = { en = "Album artist", pl = "Wykonawca albumu", de = "Albuminterpret", es = "Artista del álbum", lt = "Albumo atlikėjas", lv = "Albuma izpildītājs", et = "Albumi esitaja", nb = "Albumartist", fr = "Artiste de l'album" },
  year = { en = "Year", pl = "Rok", de = "Jahr", es = "Año", lt = "Metai", lv = "Gads", et = "Aasta", nb = "År", fr = "Année" },
  genre = { en = "Genre", pl = "Gatunek", de = "Genre", es = "Género", lt = "Žanras", lv = "Žanrs", et = "Žanr", nb = "Sjanger", fr = "Genre" },
  track = { en = "Track", pl = "Utwór", de = "Titelnummer", es = "Pista", lt = "Takelis", lv = "Celiņš", et = "Lugu", nb = "Spor", fr = "Piste" },
  length = { en = "Length", pl = "Długość", de = "Dauer", es = "Duración", lt = "Trukmė", lv = "Ilgums", et = "Kestus", nb = "Lengde", fr = "Durée" },
  bitrate = { en = "Bitrate", pl = "Bitrate", de = "Bitrate", es = "Tasa de bits", lt = "Bitų sparta", lv = "Bitu pārraides ātrums", et = "Bitikiirus", nb = "Bitrate", fr = "Débit" },
  sound = { en = "Sound", pl = "Dźwięk", de = "Ton", es = "Sonido", lt = "Garsas", lv = "Skaņa", et = "Heli", nb = "Lyd", fr = "Son" },
  mono = { en = "mono", pl = "mono", de = "Mono", es = "mono", lt = "mono", lv = "mono", et = "mono", nb = "mono", fr = "mono" },
  stereo = { en = "stereo", pl = "stereo", de = "Stereo", es = "estéreo", lt = "stereo", lv = "stereo", et = "stereo", nb = "stereo", fr = "stéréo" },
  channels = { en = "%d channels", pl = "%d kanałów", de = "%d Kanäle", es = "%d canales", lt = "%d kanalai", lv = "%d kanāli", et = "%d kanalit", nb = "%d kanaler", fr = "%d canaux" },
  bits = { en = "%d-bit", pl = "%d bitów", de = "%d Bit", es = "%d bits", lt = "%d bitų", lv = "%d biti", et = "%d bitti", nb = "%d bit", fr = "%d bits" },
}

local function label(key)
  local l = LABELS[key]
  return l[jantar.lang()] or l.en
end

-- A decimal number in the interface language's way (a comma but in English).
local function decimal(x, places)
  local s = string.format("%." .. places .. "f", x):gsub("%.?0+$", "")
  if jantar.lang() ~= "en" then s = s:gsub("%.", ",") end
  return s
end

local function clock(seconds)
  seconds = math.floor(seconds + 0.5)
  local h, m, s = seconds // 3600, seconds // 60 % 60, seconds % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
  return string.format("%d:%02d", m, s)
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

-- Text in Latin-1 as UTF-8.
local function latin1(s)
  return (s:gsub("[\128-\255]", function(c) return utf8.char(c:byte()) end))
end

-- UTF-16 (with a byte order mark, else `big`) as UTF-8.
local function utf16(s, big)
  if s:sub(1, 2) == "\255\254" then big, s = false, s:sub(3)
  elseif s:sub(1, 2) == "\254\255" then big, s = true, s:sub(3) end
  local out, i = {}, 1
  while i + 1 <= #s do
    local a, b = s:byte(i, i + 1)
    local u = big and (a << 8 | b) or (b << 8 | a)
    i = i + 2
    if u >= 0xD800 and u <= 0xDBFF and i + 1 <= #s then
      local c, d = s:byte(i, i + 1)
      local lo = big and (c << 8 | d) or (d << 8 | c)
      u = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
      i = i + 2
    end
    if u == 0 then break end
    out[#out + 1] = utf8.char(u)
  end
  return table.concat(out)
end

local function trim(s)
  if not s then return nil end
  s = s:gsub("%z.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- A text that is valid UTF-8, or the same read as Latin-1.
local function utf8_or_latin1(s)
  if utf8.len(s) then return s end
  return latin1(s)
end

-- "3/12" → "3 / 12"
local function track_text(s)
  if not s then return nil end
  local n, of = s:match("^%s*(%d+)%s*/%s*(%d+)")
  if n and tonumber(n) > 0 then return tonumber(n) .. " / " .. tonumber(of) end
  n = s:match("^%s*(%d+)")
  if n and tonumber(n) > 0 then return tostring(tonumber(n)) end
  return nil
end

-- "(17)", "17" or "(17)Rock" → the genre's name when given, else nothing (numbers say little).
local function genre_text(s)
  s = trim(s)
  if not s then return nil end
  s = s:gsub("^%(%d+%)", "")
  if s == "" or s:match("^%d+$") then return nil end
  return s
end

-- MP3 --------------------------------------------------------------------------------

local function syncsafe(s, i)
  local a, b, c, d = s:byte(i, i + 3)
  return (a << 21) | (b << 14) | (c << 7) | d
end

local function id3_text(body)
  local enc = body:byte(1)
  local s = body:sub(2)
  if enc == 0 then return trim(latin1(s:gsub("%z.*$", "")))
  elseif enc == 1 then return trim(utf16(s))
  elseif enc == 2 then return trim(utf16(s, true))
  else return trim(s) end
end

-- The ID3v2 tag at the start: (fields, where the audio starts).
local function id3v2(get)
  local head = get(0, 10)
  if not head or head:sub(1, 3) ~= "ID3" then return {}, 0 end
  local major = head:byte(4)
  local size = syncsafe(head, 7)
  local stop = 10 + size + ((head:byte(6) & 0x10) ~= 0 and 10 or 0)
  local found = {}
  if major ~= 3 and major ~= 4 then return found, stop end
  local pos = 10
  if (head:byte(6) & 0x40) ~= 0 then -- an extended header
    local ext = get(10, 4)
    if not ext then return found, stop end
    pos = pos + (major == 4 and syncsafe(ext, 1) or (string.unpack(">I4", ext) + 4))
  end
  local names = {
    TIT2 = "title", TPE1 = "artist", TALB = "album", TPE2 = "album_artist", TYER = "year",
    TDRC = "year", TCON = "genre", TRCK = "track", TLEN = "tlen",
  }
  local frames = 0
  while pos + 10 <= 10 + size and frames < 200 do
    local fh = get(pos, 10)
    if not fh or not fh:match("^[A-Z0-9][A-Z0-9][A-Z0-9][A-Z0-9]") then break end
    local id = fh:sub(1, 4)
    local len = major == 4 and syncsafe(fh, 5) or string.unpack(">I4", fh, 5)
    if len == 0 then break end
    local key = names[id]
    if key and len <= 4096 and not found[key] then
      local body = get(pos + 10, len)
      if body then found[key] = id3_text(body) end
    end
    pos = pos + 10 + len
    frames = frames + 1
  end
  if found.year then found.year = found.year:match("^(%d%d%d%d)") end
  return found, stop
end

local BITRATES = {
  -- MPEG-1 layers I, II, III; MPEG-2 and 2.5 layer I, layers II and III
  { 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448 },
  { 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384 },
  { 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320 },
  { 32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256 },
  { 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160 },
}
local RATES = { [3] = { 44100, 48000, 32000 }, [2] = { 22050, 24000, 16000 }, [0] = { 11025, 12000, 8000 } }

-- The first MPEG audio frame from `start`: its sound and length (Xing, VBRI or the bitrate).
local function mpeg(get, start, size)
  local data = jantar.read_bytes(M.path, start, CHUNK)
  if not data or #data < 4 then return {} end
  local i = 1
  while i + 3 <= #data do
    local a, b, c, d = data:byte(i, i + 3)
    if a == 0xFF and (b & 0xE0) == 0xE0 then
      local version, layer = (b >> 3) & 3, (b >> 1) & 3
      local bi, ri = c >> 4, (c >> 2) & 3
      if version ~= 1 and layer ~= 0 and bi ~= 0 and bi ~= 15 and ri ~= 3 then
        local rate = RATES[version][ri + 1]
        local table_i
        if version == 3 then table_i = 4 - layer else table_i = layer == 3 and 4 or 5 end
        local kbps = BITRATES[table_i][bi]
        local mono = (d >> 6) == 3
        local samples = layer == 3 and 384 or ((layer == 2 or version == 3) and 1152 or 576)
        local found = { rate = rate, channels = mono and 1 or 2, format = "MP3" }
        if layer ~= 1 then found.format = "MPEG layer " .. (4 - layer) end
        -- A VBR header: the number of frames.
        local side = version == 3 and (mono and 17 or 32) or (mono and 9 or 17)
        local x = data:sub(i + 4 + side, i + 4 + side + 11)
        local frames
        if (x:sub(1, 4) == "Xing" or x:sub(1, 4) == "Info") and #x >= 12 then
          if (string.unpack(">I4", x, 5) & 1) ~= 0 then frames = string.unpack(">I4", x, 9) end
          if x:sub(1, 4) == "Xing" then found.vbr = true end
        elseif data:sub(i + 36, i + 39) == "VBRI" and #data >= i + 49 then
          frames = string.unpack(">I4", data, i + 50)
          found.vbr = true
        end
        local audio = size - (start + i - 1)
        if frames and frames > 0 then
          found.seconds = frames * samples / rate
          found.kbps = audio * 8 / found.seconds / 1000
        else
          found.kbps = kbps
          found.seconds = audio * 8 / (kbps * 1000)
        end
        return found
      end
    end
    i = i + 1
  end
  return {}
end

local function mp3(get, size)
  local found, start = id3v2(get)
  local sound = mpeg(get, start, size)
  for k, v in pairs(sound) do found[k] = v end
  if found.tlen and not found.seconds then found.seconds = (tonumber(found.tlen) or 0) / 1000 end
  -- An ID3v1 tag at the end fills what the start did not say.
  if size >= 128 then
    local t = jantar.read_bytes(M.path, size - 128, 128)
    if t and t:sub(1, 3) == "TAG" then
      local function field(a, b) return trim(utf8_or_latin1(t:sub(a, b))) end
      found.title = found.title or field(4, 33)
      found.artist = found.artist or field(34, 63)
      found.album = found.album or field(64, 93)
      found.year = found.year or field(94, 97)
      if t:byte(126) == 0 and t:byte(127) ~= 0 then found.track = found.track or tostring(t:byte(127)) end
    end
  end
  return found
end

-- Vorbis comments (FLAC, Ogg) -----------------------------------------------------------

local COMMENTS = {
  TITLE = "title", ARTIST = "artist", ALBUM = "album", ALBUMARTIST = "album_artist",
  ["ALBUM ARTIST"] = "album_artist", DATE = "year", YEAR = "year", GENRE = "genre",
  TRACKNUMBER = "track", TRACKTOTAL = "tracktotal", TOTALTRACKS = "tracktotal",
}

local function vorbis_comments(s, i, found)
  if #s < i + 3 then return end
  local vendor = string.unpack("<I4", s, i)
  i = i + 4 + vendor
  if #s < i + 3 then return end
  local n = string.unpack("<I4", s, i)
  i = i + 4
  for _ = 1, math.min(n, 500) do
    if #s < i + 3 then return end
    local len = string.unpack("<I4", s, i)
    local c = s:sub(i + 4, i + 3 + len)
    i = i + 4 + len
    local k, v = c:match("^([^=]+)=(.*)$")
    local key = k and COMMENTS[k:upper()]
    if key and not found[key] then found[key] = trim(v) end
  end
end

local function finish_comments(found)
  if found.year then found.year = found.year:match("^(%d%d%d%d)") end
  if found.track and found.tracktotal and not found.track:find("/") then
    found.track = found.track .. "/" .. found.tracktotal
  end
end

local function flac(get)
  local found = { format = "FLAC" }
  local pos = 4
  for _ = 1, 64 do
    local h = get(pos, 4)
    if not h then break end
    local kind, len = h:byte(1) & 0x7F, string.unpack(">I3", h, 2)
    if kind == 0 and len >= 18 then
      local b = get(pos + 4, 18)
      if b then
        local x = string.unpack(">I8", b, 11)
        found.rate = x >> 44
        found.channels = ((x >> 41) & 7) + 1
        found.bits = ((x >> 36) & 31) + 1
        local samples = x & 0xFFFFFFFFF
        if found.rate > 0 and samples > 0 then found.seconds = samples / found.rate end
      end
    elseif kind == 4 and len <= CHUNK then
      local b = get(pos + 4, len)
      if b then vorbis_comments(b, 1, found) end
    end
    if (h:byte(1) & 0x80) ~= 0 then break end
    pos = pos + 4 + len
  end
  finish_comments(found)
  return found
end

local function ogg(get, size)
  local head = get(0, math.min(CHUNK, size))
  if not head then return {} end
  local found = {}
  local preskip, scale = 0, nil
  local v = head:find("\1vorbis", 1, true)
  local o = head:find("OpusHead", 1, true)
  if v then
    found.format = "Ogg Vorbis"
    found.channels = head:byte(v + 11)
    found.rate = string.unpack("<I4", head, v + 12)
    scale = found.rate
    local c = head:find("\3vorbis", 1, true)
    if c then vorbis_comments(head, c + 7, found) end
  elseif o then
    found.format = "Opus"
    found.channels = head:byte(o + 9)
    preskip = string.unpack("<I2", head, o + 10)
    local input = string.unpack("<I4", head, o + 12)
    if input > 0 then found.rate = input end
    scale = 48000
    local c = head:find("OpusTags", 1, true)
    if c then vorbis_comments(head, c + 8, found) end
  else
    return {}
  end
  finish_comments(found)
  -- The last page's granule position: the samples played.
  local from = math.max(0, size - CHUNK)
  local tail = jantar.read_bytes(M.path, from, math.min(CHUNK, size))
  if tail and scale then
    local last
    local i = 1
    while true do
      local j = tail:find("OggS", i, true)
      if not j then break end
      last, i = j, j + 4
    end
    if last and #tail >= last + 13 then
      local granule = string.unpack("<i8", tail, last + 6)
      if granule > preskip then found.seconds = (granule - preskip) / scale end
    end
  end
  if found.seconds and found.seconds > 0 then found.kbps = size * 8 / found.seconds / 1000 end
  return found
end

-- M4A (MP4 boxes) --------------------------------------------------------------------------

local ITEMS = {
  ["\169nam"] = "title", ["\169ART"] = "artist", ["\169alb"] = "album", aART = "album_artist",
  ["\169day"] = "year", ["\169gen"] = "genre", trkn = "track",
}

-- The boxes in [from, to): calls each(kind, start of its body, its end).
local function boxes(get, from, to, each)
  local pos, n = from, 0
  while pos + 8 <= to and n < 500 do
    local h = get(pos, 16)
    if not h or #h < 8 then return end
    local len, kind = string.unpack(">I4", h), h:sub(5, 8)
    local body = pos + 8
    if len == 1 and #h >= 16 then
      len, body = string.unpack(">I8", h, 9), pos + 16
    elseif len == 0 then
      len = to - pos
    end
    if len < 8 then return end
    if each(kind, body, math.min(pos + len, to)) then return end
    pos, n = pos + len, n + 1
  end
end

local function m4a(get, size)
  local found = { format = "M4A" }
  boxes(get, 0, size, function(kind, body, stop)
    if kind ~= "moov" then return end
    local function walk(from, to)
      boxes(get, from, to, function(k, b, e)
        if k == "mvhd" then
          local h = get(b, 32)
          if h then
            local version = h:byte(1)
            local scale, dur
            if version == 1 then scale, dur = string.unpack(">I4I8", h, 21)
            else scale, dur = string.unpack(">I4I4", h, 13) end
            if scale > 0 then found.seconds = dur / scale end
          end
        elseif k == "trak" or k == "mdia" or k == "minf" or k == "stbl" or k == "udta" or k == "ilst" then
          walk(b, e)
        elseif k == "meta" then
          walk(b + 4, e)
        elseif k == "stsd" then
          local h = get(b + 8, 36)
          if h and #h >= 36 then
            local codec = h:sub(5, 8)
            if codec == "mp4a" then found.format = "AAC"
            elseif codec == "alac" then found.format = "ALAC" end
            found.channels = string.unpack(">I2", h, 25)
            found.bits = codec == "alac" and string.unpack(">I2", h, 27) or nil
            found.rate = string.unpack(">I4", h, 33) >> 16
          end
        elseif ITEMS[k] then
          local d = get(b, math.min(e - b, 4096))
          if d and #d >= 16 and d:sub(5, 8) == "data" then
            local value = d:sub(17, string.unpack(">I4", d))
            if k == "trkn" then
              if #value >= 6 then
                local n, of = string.unpack(">I2I2", value, 3)
                if n > 0 then found.track = of > 0 and (n .. "/" .. of) or tostring(n) end
              end
            else
              found[ITEMS[k]] = trim(value)
            end
          end
        end
      end)
    end
    walk(body, stop)
    return true
  end)
  if found.year then found.year = found.year:match("^(%d%d%d%d)") end
  if found.seconds and found.seconds > 0 then found.kbps = size * 8 / found.seconds / 1000 end
  return found
end

-- -----------------------------------------------------------------------------------------

local function inspect(path, info)
  M.path = path
  local get = reader(path)
  local head = get(0, 12)
  if not head then return {} end
  if head:sub(1, 4) == "fLaC" then return flac(get) end
  if head:sub(1, 4) == "OggS" then return ogg(get, info.size) end
  if head:sub(5, 8) == "ftyp" then return m4a(get, info.size) end
  local lower = (info.name or ""):lower()
  if head:sub(1, 3) == "ID3" or lower:match("%.mp[123]$") or (head:byte(1) == 0xFF and (head:byte(2) & 0xE0) == 0xE0) then
    return mp3(get, info.size)
  end
  return {}
end

function M.details(path, info)
  local f = inspect(path, info)
  local rows = {}
  local function add(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
  add("artist", f.artist and utf8_or_latin1(f.artist))
  add("title", f.title and utf8_or_latin1(f.title))
  add("album", f.album and utf8_or_latin1(f.album))
  if f.album_artist and f.album_artist ~= f.artist then add("album_artist", utf8_or_latin1(f.album_artist)) end
  add("year", f.year)
  add("genre", genre_text(f.genre))
  add("track", track_text(f.track))
  if f.seconds and f.seconds > 0 then add("length", clock(f.seconds)) end
  if f.kbps and f.kbps >= 1 then
    add("bitrate", string.format("%d kb/s", math.floor(f.kbps + 0.5)) .. (f.vbr and " (VBR)" or ""))
  end
  if f.format then
    local parts = { f.format }
    if f.rate and f.rate > 0 then parts[#parts + 1] = decimal(f.rate / 1000, 3) .. " kHz" end
    if f.bits and f.bits > 0 then parts[#parts + 1] = string.format(label("bits"), f.bits) end
    if f.channels == 1 then parts[#parts + 1] = label("mono")
    elseif f.channels == 2 then parts[#parts + 1] = label("stereo")
    elseif f.channels and f.channels > 2 then parts[#parts + 1] = string.format(label("channels"), f.channels) end
    if #parts > 1 then add("sound", table.concat(parts, " · ")) end
  end
  return rows
end

return M
