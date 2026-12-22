-- Video information for amber's sidebar: a film's resolution, length, picture and sound
-- codecs, frame rate, audio and subtitle tracks and bitrate, read from the file's headers
-- (MP4, MOV, M4V, 3GP, MKV, WebM, AVI). No program is run and nothing is decoded.

local M = {}

local CHUNK = 65536

local LABELS = {
  title = { en = "Title", pl = "Tytuł", de = "Titel", es = "Título", lt = "Pavadinimas", lv = "Nosaukums", et = "Pealkiri", nb = "Tittel", fr = "Titre" },
  resolution = { en = "Resolution", pl = "Rozdzielczość", de = "Auflösung", es = "Resolución", lt = "Raiška", lv = "Izšķirtspēja", et = "Eraldusvõime", nb = "Oppløsning", fr = "Résolution" },
  length = { en = "Length", pl = "Długość", de = "Dauer", es = "Duración", lt = "Trukmė", lv = "Ilgums", et = "Kestus", nb = "Lengde", fr = "Durée" },
  picture = { en = "Picture", pl = "Obraz", de = "Bild", es = "Imagen", lt = "Vaizdas", lv = "Attēls", et = "Pilt", nb = "Bilde", fr = "Image" },
  sound = { en = "Sound", pl = "Dźwięk", de = "Ton", es = "Sonido", lt = "Garsas", lv = "Skaņa", et = "Heli", nb = "Lyd", fr = "Son" },
  sound_tracks = { en = "Sound tracks", pl = "Ścieżki dźwięku", de = "Tonspuren", es = "Pistas de sonido", lt = "Garso takeliai", lv = "Skaņas celiņi", et = "Helirajad", nb = "Lydspor", fr = "Pistes audio" },
  subtitles = { en = "Subtitles", pl = "Napisy", de = "Untertitel", es = "Subtítulos", lt = "Subtitrai", lv = "Subtitri", et = "Subtiitrid", nb = "Undertekster", fr = "Sous-titres" },
  bitrate = { en = "Bitrate", pl = "Bitrate", de = "Bitrate", es = "Tasa de bits", lt = "Bitų sparta", lv = "Bitu pārraides ātrums", et = "Bitikiirus", nb = "Bitrate", fr = "Débit" },
  fps = { en = "%s fps", pl = "%s kl./s", de = "%s B/s", es = "%s fps", lt = "%s kadr./s", lv = "%s kadri/s", et = "%s kaadrit/s", nb = "%s bilder/s", fr = "%s i/s" },
  mono = { en = "mono", pl = "mono", de = "Mono", es = "mono", lt = "mono", lv = "mono", et = "mono", nb = "mono", fr = "mono" },
  stereo = { en = "stereo", pl = "stereo", de = "Stereo", es = "estéreo", lt = "stereo", lv = "stereo", et = "stereo", nb = "stereo", fr = "stéréo" },
  none = { en = "none", pl = "brak", de = "keine", es = "ninguno", lt = "nėra", lv = "nav", et = "puudub", nb = "ingen", fr = "aucun" },
}

local function label(key)
  local l = LABELS[key]
  return l[jantar.lang()] or l.en
end

local function decimal(x, places)
  local s = string.format("%." .. places .. "f", x)
  if places > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  if jantar.lang() ~= "en" then s = s:gsub("%.", ",") end
  return s
end

local function clock(seconds)
  seconds = math.floor(seconds + 0.5)
  local h, m, s = seconds // 3600, seconds // 60 % 60, seconds % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
  return string.format("%d:%02d", m, s)
end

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

local function trim(s)
  if not s then return nil end
  s = s:gsub("%z.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- Codecs by their four characters (MP4, AVI) or Matroska ids.
local CODECS = {
  avc1 = "H.264", avc3 = "H.264", H264 = "H.264", h264 = "H.264", X264 = "H.264", x264 = "H.264",
  hev1 = "H.265", hvc1 = "H.265", HEVC = "H.265", av01 = "AV1", vp08 = "VP8", vp09 = "VP9",
  mp4v = "MPEG-4", XVID = "Xvid", xvid = "Xvid", DIVX = "DivX", divx = "DivX", DX50 = "DivX", FMP4 = "MPEG-4",
  MJPG = "Motion JPEG", mjpg = "Motion JPEG", jpeg = "Motion JPEG", ["s263"] = "H.263", ["h263"] = "H.263",
  apch = "ProRes", apcn = "ProRes", apcs = "ProRes", apco = "ProRes", ap4h = "ProRes",
  mp4a = "AAC", ["ac-3"] = "AC-3", ["ec-3"] = "E-AC-3", Opus = "Opus", fLaC = "FLAC", alac = "ALAC",
  [".mp3"] = "MP3", lpcm = "PCM", sowt = "PCM", twos = "PCM",
  ["V_MPEG4/ISO/AVC"] = "H.264", ["V_MPEGH/ISO/HEVC"] = "H.265", V_VP8 = "VP8", V_VP9 = "VP9", V_AV1 = "AV1",
  ["V_MPEG4/ISO/ASP"] = "MPEG-4", V_MPEG2 = "MPEG-2", V_THEORA = "Theora", V_MJPEG = "Motion JPEG",
  A_AAC = "AAC", ["A_AAC/MPEG4/LC"] = "AAC", ["A_AAC/MPEG2/LC"] = "AAC", A_OPUS = "Opus", A_VORBIS = "Vorbis",
  A_AC3 = "AC-3", A_EAC3 = "E-AC-3", A_DTS = "DTS", A_FLAC = "FLAC", ["A_MPEG/L3"] = "MP3", ["A_MPEG/L2"] = "MP2",
  A_TRUEHD = "TrueHD", ["A_PCM/INT/LIT"] = "PCM",
  ["S_TEXT/UTF8"] = "SRT", ["S_TEXT/ASS"] = "ASS", ["S_TEXT/SSA"] = "SSA", ["S_HDMV/PGS"] = "PGS",
  S_VOBSUB = "VobSub", ["S_TEXT/WEBVTT"] = "WebVTT", tx3g = "Timed Text", wvtt = "WebVTT",
}
local WAVE = { [0x0001] = "PCM", [0x0055] = "MP3", [0x0050] = "MP2", [0x2000] = "AC-3", [0x00FF] = "AAC", [0x1610] = "AAC", [0x2001] = "DTS" }

local function codec(id)
  if not id then return nil end
  return CODECS[id] or CODECS[id:match("^[^/]+/[^/]+/[^/]+") or ""] or trim(id)
end

-- MP4 / MOV --------------------------------------------------------------------------------

local function boxes(get, from, to, each)
  local pos, n = from, 0
  while pos + 8 <= to and n < 1000 do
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

local function language(packed)
  if not packed or packed == 0 or packed == 0x7FFF then return nil end
  local code = string.char(((packed >> 10) & 31) + 0x60, ((packed >> 5) & 31) + 0x60, (packed & 31) + 0x60)
  if code == "und" or not code:match("^%l%l%l$") then return nil end
  return code
end

local function mp4(get, size)
  local found = { tracks = {} }
  boxes(get, 0, size, function(kind, body, stop)
    if kind ~= "moov" then return end
    boxes(get, body, stop, function(k, b, e)
      if k == "mvhd" then
        local h = get(b, 32)
        if h then
          local scale, dur
          if h:byte(1) == 1 then scale, dur = string.unpack(">I4I8", h, 21)
          else scale, dur = string.unpack(">I4I4", h, 13) end
          if scale > 0 then found.seconds = dur / scale end
        end
      elseif k == "udta" then
        boxes(get, b, e, function(uk, ub, ue)
          if uk == "\169nam" then
            local d = get(ub, math.min(ue - ub, 1024))
            if d and #d > 4 then found.title = trim(d:sub(5)) end
          elseif uk == "meta" then
            boxes(get, ub + 4, ue, function(mk, mb, me)
              if mk ~= "ilst" then return end
              boxes(get, mb, me, function(ik, ib, ie)
                if ik == "\169nam" then
                  local d = get(ib, math.min(ie - ib, 1024))
                  if d and #d >= 16 and d:sub(5, 8) == "data" then
                    found.title = trim(d:sub(17, string.unpack(">I4", d)))
                  end
                end
              end)
            end)
          end
        end)
      elseif k == "trak" then
        local t = {}
        local function walk(from, to)
          boxes(get, from, to, function(tk, tb, te)
            if tk == "tkhd" then
              local h = get(tb, math.min(te - tb, 96))
              if h then
                local at = h:byte(1) == 1 and 89 or 77
                if #h >= at + 7 then
                  t.w, t.h = string.unpack(">I4", h, at) >> 16, string.unpack(">I4", h, at + 4) >> 16
                end
              end
            elseif tk == "mdia" or tk == "minf" or tk == "stbl" then
              walk(tb, te)
            elseif tk == "mdhd" then
              local h = get(tb, math.min(te - tb, 36))
              if h then
                local scale, dur, lang
                if h:byte(1) == 1 and #h >= 34 then scale, dur, lang = string.unpack(">I4I8I2", h, 21)
                elseif #h >= 22 then scale, dur, lang = string.unpack(">I4I4I2", h, 13) end
                t.scale, t.duration, t.lang = scale, dur, language(lang)
              end
            elseif tk == "hdlr" then
              local h = get(tb, 12)
              if h then t.kind = h:sub(9, 12) end
            elseif tk == "stsd" then
              local h = get(tb + 8, 36)
              if h and #h >= 36 then
                t.codec = h:sub(5, 8)
                if t.kind == "soun" then
                  t.channels = string.unpack(">I2", h, 25)
                  t.rate = string.unpack(">I4", h, 33) >> 16
                end
              end
            elseif tk == "stts" then
              local h = get(tb, math.min(te - tb, 8 + 8 * 64))
              if h and #h >= 8 then
                local n = string.unpack(">I4", h, 5)
                local samples = 0
                for i = 0, math.min(n, 64) - 1 do
                  local c = h:byte(9 + i * 8) and string.unpack(">I4", h, 9 + i * 8)
                  if c then samples = samples + c end
                end
                if n <= 64 then t.samples = samples
                elseif #h >= 16 then t.delta = string.unpack(">I4", h, 13) end
              end
            end
          end)
        end
        walk(b, e)
        found.tracks[#found.tracks + 1] = t
      end
    end)
    return true
  end)
  local out = { seconds = found.seconds, title = found.title, audio = {}, subs = {} }
  for _, t in ipairs(found.tracks) do
    if t.kind == "vide" and not out.video then
      local fps
      if t.samples and t.duration and t.duration > 0 and t.scale and t.scale > 0 then
        fps = t.samples / (t.duration / t.scale)
      elseif t.delta and t.delta > 0 and t.scale then
        fps = t.scale / t.delta -- the first frames' rate (many changes of rate)
      end
      out.video = { codec = codec(t.codec), w = t.w, h = t.h, fps = fps }
    elseif t.kind == "soun" then
      out.audio[#out.audio + 1] = { codec = codec(t.codec), channels = t.channels, rate = t.rate, lang = t.lang }
    elseif t.kind == "sbtl" or t.kind == "subt" or t.kind == "text" or t.kind == "clcp" then
      out.subs[#out.subs + 1] = { codec = codec(t.codec), lang = t.lang }
    end
  end
  return out
end

-- Matroska / WebM -------------------------------------------------------------------------

-- A variable-length number at `i` of `s`: (value, its length); `keep` keeps the length
-- marker (element ids do).
local function vint(s, i, keep)
  local first = s:byte(i)
  if not first or first == 0 then return nil end
  local len = 1
  while (first & (0x80 >> (len - 1))) == 0 do len = len + 1 end
  if #s < i + len - 1 then return nil end
  local v = keep and first or (first & ((0x80 >> (len - 1)) - 1))
  local all_ones = v == ((0x80 >> (len - 1)) - 1)
  for k = 1, len - 1 do
    local b = s:byte(i + k)
    v = (v << 8) | b
    if b ~= 0xFF then all_ones = false end
  end
  return v, len, (not keep) and all_ones
end

local function uint(s)
  local v = 0
  for k = 1, #s do v = (v << 8) | s:byte(k) end
  return v
end

local function float(s)
  if #s == 4 then return (string.unpack(">f", s)) end
  if #s == 8 then return (string.unpack(">d", s)) end
  return nil
end

-- The elements in [from, to): calls each(id, start of its data, its size); unknown sizes
-- run to `to`.
local function elements(get, from, to, each)
  local pos, n = from, 0
  while pos < to and n < 2000 do
    local h = get(pos, math.min(12, to - pos))
    if not h then return end
    local id, il = vint(h, 1, true)
    if not id then return end
    local size, sl, unknown = vint(h, il + 1)
    if not size then return end
    local data = pos + il + sl
    if unknown then size = to - data end
    if each(id, data, size) then return end
    pos, n = data + size, n + 1
  end
end

local function matroska(get, size)
  local out = { audio = {}, subs = {} }
  local scale, duration = 1000000, nil
  local function read(at, len) return len <= 4096 and get(at, math.max(len, 1)) or nil end
  elements(get, 0, size, function(id, data, len)
    if id ~= 0x18538067 then return end -- Segment
    local have_info, have_tracks = false, false
    elements(get, data, data + len, function(sid, sdata, slen)
      if sid == 0x1549A966 then -- Info
        have_info = true
        elements(get, sdata, sdata + slen, function(iid, idata, ilen)
          local v = read(idata, ilen)
          if not v then return end
          if iid == 0x2AD7B1 then scale = uint(v)
          elseif iid == 0x4489 then duration = float(v)
          elseif iid == 0x7BA9 then out.title = trim(v) end
        end)
      elseif sid == 0x1654AE6B then -- Tracks
        have_tracks = true
        elements(get, sdata, sdata + slen, function(tid, tdata, tlen)
          if tid ~= 0xAE then return end
          local t = {}
          elements(get, tdata, tdata + tlen, function(eid, edata, elen)
            if eid == 0x83 then t.type = uint(read(edata, elen) or "")
            elseif eid == 0x86 then t.codec = trim(read(edata, elen) or "")
            elseif eid == 0x22B59C then t.lang = trim(read(edata, elen) or "")
            elseif eid == 0x22B59D then t.bcp = trim(read(edata, elen) or "")
            elseif eid == 0x23E383 then t.frame_ns = uint(read(edata, elen) or "")
            elseif eid == 0xE0 then
              elements(get, edata, edata + elen, function(vid, vdata, vlen)
                if vid == 0xB0 then t.w = uint(read(vdata, vlen) or "")
                elseif vid == 0xBA then t.h = uint(read(vdata, vlen) or "") end
              end)
            elseif eid == 0xE1 then
              elements(get, edata, edata + elen, function(aid, adata, alen)
                if aid == 0xB5 then t.rate = float(read(adata, alen) or "")
                elseif aid == 0x9F then t.channels = uint(read(adata, alen) or "") end
              end)
            end
          end)
          local lang = t.bcp or t.lang
          if lang == "und" then lang = nil end
          if t.type == 1 and not out.video then
            out.video = { codec = codec(t.codec), w = t.w, h = t.h, fps = t.frame_ns and t.frame_ns > 0 and 1e9 / t.frame_ns or nil }
          elseif t.type == 2 then
            out.audio[#out.audio + 1] = { codec = codec(t.codec), channels = t.channels, rate = t.rate and math.floor(t.rate + 0.5), lang = lang }
          elseif t.type == 17 then
            out.subs[#out.subs + 1] = { codec = codec(t.codec), lang = lang }
          end
        end)
      elseif sid == 0x1F43B675 then -- the first Cluster: the headers are behind
        return true
      end
      if have_info and have_tracks then return true end
    end)
    return true
  end)
  if duration then out.seconds = duration * scale / 1e9 end
  return out
end

-- AVI ------------------------------------------------------------------------------------------

local function avi(get, size)
  local out = { audio = {}, subs = {} }
  local head = get(0, math.min(CHUNK, size))
  if not head then return out end
  local a = head:find("avih", 1, true)
  if a and #head >= a + 47 then
    local us, _, _, _, frames = string.unpack("<I4I4I4I4I4", head, a + 8)
    local w, h = string.unpack("<I4I4", head, a + 40)
    if us > 0 and frames > 0 then out.seconds = frames * us / 1e6 end
    out.video = { w = w, h = h, fps = us > 0 and 1e6 / us or nil }
  end
  local i = 1
  while true do
    local s = head:find("strh", i, true)
    if not s or #head < s + 40 then break end
    local kind, handler = head:sub(s + 8, s + 11), head:sub(s + 12, s + 15)
    local scale, rate = string.unpack("<I4I4", head, s + 28)
    local f = head:find("strf", s + 8, true)
    if kind == "vids" and out.video then
      local fourcc = f and head:sub(f + 24, f + 27) or handler
      out.video.codec = codec(trim(fourcc) or trim(handler))
      if scale > 0 and rate > 0 then out.video.fps = rate / scale end
    elseif kind == "auds" and f and #head >= f + 15 then
      local tag, channels, srate = string.unpack("<I2I2I4", head, f + 8)
      out.audio[#out.audio + 1] = { codec = WAVE[tag] or string.format("0x%04X", tag), channels = channels, rate = srate }
    end
    i = s + 4
  end
  return out
end

-- ------------------------------------------------------------------------------------------

local function inspect(path, info)
  local get = reader(path)
  local head = get(0, 12)
  if not head then return {} end
  if head:sub(5, 8) == "ftyp" or head:sub(5, 8) == "moov" or head:sub(5, 8) == "mdat"
    or head:sub(5, 8) == "wide" or head:sub(5, 8) == "free" then
    return mp4(get, info.size)
  elseif head:sub(1, 4) == "\26\69\223\163" then
    return matroska(get, info.size)
  elseif head:sub(1, 4) == "RIFF" and head:sub(9, 12) == "AVI " then
    return avi(get, info.size)
  end
  return {}
end

local NAMES = {
  { 7680, 4320, "8K" }, { 3840, 2160, "4K UHD" }, { 4096, 2160, "4K" }, { 2560, 1440, "QHD" },
  { 1920, 1080, "Full HD" }, { 1280, 720, "HD" }, { 720, 576, "PAL" }, { 720, 480, "NTSC" },
}

-- A frame rate near a usual one (within 2 %) is that one.
local RATES = { 23.976, 24, 25, 29.97, 30, 48, 50, 59.94, 60, 100, 119.88, 120 }

local function usual_fps(fps)
  local best, off = fps, 0.02
  for _, r in ipairs(RATES) do
    local d = math.abs(fps - r) / r
    if d <= off then best, off = r, d end
  end
  return best
end

local function resolution(w, h)
  local text = w .. " × " .. h
  for _, n in ipairs(NAMES) do
    if (w == n[1] and h <= n[2] and h >= n[2] * 0.75) or (h == n[2] and w <= n[1] and w >= n[1] * 0.9) then
      return text .. " (" .. n[3] .. ")"
    end
  end
  return text
end

local function sound_text(a)
  local parts = { a.codec or "?" }
  if a.rate and a.rate > 0 then parts[#parts + 1] = decimal(a.rate / 1000, 3) .. " kHz" end
  if a.channels == 1 then parts[#parts + 1] = label("mono")
  elseif a.channels == 2 then parts[#parts + 1] = label("stereo")
  elseif a.channels == 6 then parts[#parts + 1] = "5.1"
  elseif a.channels == 8 then parts[#parts + 1] = "7.1"
  elseif a.channels and a.channels > 2 then parts[#parts + 1] = a.channels .. " ch" end
  if a.lang then parts[#parts + 1] = a.lang end
  return table.concat(parts, " · ")
end

function M.details(path, info)
  local f = inspect(path, info)
  local rows = {}
  local function add(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
  add("title", f.title)
  local v = f.video
  if v and v.w and v.h and v.w > 0 and v.h > 0 then add("resolution", resolution(v.w, v.h)) end
  if f.seconds and f.seconds > 0 then add("length", clock(f.seconds)) end
  if v and v.codec then
    local text = v.codec
    if v.fps and v.fps > 0 and v.fps < 1000 then text = text .. " · " .. string.format(label("fps"), decimal(usual_fps(v.fps), 3)) end
    add("picture", text)
  end
  if f.audio then
    if #f.audio == 1 then
      add("sound", sound_text(f.audio[1]))
    elseif #f.audio > 1 then
      local list = {}
      for _, a in ipairs(f.audio) do list[#list + 1] = sound_text(a) end
      add("sound_tracks", #f.audio .. ": " .. table.concat(list, "; "))
    elseif v then
      add("sound", label("none"))
    end
  end
  if f.subs and #f.subs > 0 then
    local langs = {}
    for _, s in ipairs(f.subs) do langs[#langs + 1] = s.lang or s.codec or "?" end
    add("subtitles", #f.subs .. ": " .. table.concat(langs, ", "))
  end
  if f.seconds and f.seconds > 0 and (v or (f.audio and #f.audio > 0)) then
    local mbps = info.size * 8 / f.seconds / 1e6
    if mbps >= 1 then add("bitrate", decimal(mbps, 1) .. " Mb/s")
    else add("bitrate", math.floor(mbps * 1000 + 0.5) .. " kb/s") end
  end
  return rows
end

return M
