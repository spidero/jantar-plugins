local h = ...

local function rows_of(p, path, data, size)
  h.files[path] = data
  local out = {}
  for _, r in ipairs(p.details(path, { name = path:match("[^/]*$"), size = size or #data, mtime = 1 }) or {}) do
    out[r[1]] = r[2]
  end
  return out
end

h.lang = "pl"
local p = h.load()

-- MP4 boxes built here.
local function box(kind, ...) local body = table.concat({ ... }) return string.pack(">I4", #body + 8) .. kind .. body end
local function full(kind, ...) return box(kind, "\0\0\0\0", ...) end
local z = function(n) return ("\0"):rep(n) end
local function lang(code)
  local a, b, c = code:byte(1, 3)
  return ((a - 0x60) << 10) | ((b - 0x60) << 5) | (c - 0x60)
end
local function tkhd(w, h_) return full("tkhd", z(72), string.pack(">I4I4", w << 16, h_ << 16)) end
local function mdhd(scale, dur, code) return full("mdhd", string.pack(">I4I4I4I4I2I2", 0, 0, scale, dur, lang(code), 0)) end
local function hdlr(kind) return full("hdlr", z(4), kind, z(13)) end
local function stsd(entry) return full("stsd", string.pack(">I4", 1), entry) end
local video_entry = string.pack(">I4", 86) .. "avc1" .. z(6) .. string.pack(">I2", 1) .. z(70)
local audio_entry = string.pack(">I4", 36) .. "mp4a" .. z(6) .. string.pack(">I2", 1) .. z(8)
  .. string.pack(">I2I2I2I2I4", 2, 16, 0, 0, 48000 << 16)
local mp4 = box("ftyp", "isom", z(4), "isomavc1")
  .. box("mdat", z(64))
  .. box("moov",
    full("mvhd", string.pack(">I4I4I4I4", 0, 0, 1000, 90000), z(80)),
    box("trak", tkhd(1920, 1080), box("mdia", mdhd(30000, 2700000, "und"), hdlr("vide"),
      box("minf", box("stbl", stsd(video_entry), full("stts", string.pack(">I4I4I4", 1, 2700, 1000)))))),
    box("trak", tkhd(0, 0), box("mdia", mdhd(48000, 4320000, "pol"), hdlr("soun"),
      box("minf", box("stbl", stsd(audio_entry)))))
  )
h.eq(rows_of(p, "/a.mp4", mp4, 11250000), {
  ["Rozdzielczość"] = "1920 × 1080 (Full HD)", ["Długość"] = "1:30", ["Obraz"] = "H.264 · 30 kl./s",
  ["Dźwięk"] = "AAC · 48 kHz · stereo · pol", ["Bitrate"] = "1 Mb/s",
}, "MP4 with the movie box after the media data")

-- Matroska elements built here.
local function size(n) return n < 127 and string.char(0x80 | n) or string.pack(">I2", 0x4000 | n) end
local function el(id, ...) local body = table.concat({ ... }) return id .. size(#body) .. body end
local mkv = el("\26\69\223\163", el("\66\130", "matroska"))
  .. "\24\83\128\103" .. "\1\255\255\255\255\255\255\255" -- a Segment of unknown size
  .. el("\21\73\169\102", el("\42\215\177", "\15\66\64"), el("\68\137", string.pack(">d", 3725000)),
    el("\123\169", "Film"))
  .. el("\22\84\174\107",
    el("\174", el("\131", "\1"), el("\134", "V_MPEG4/ISO/AVC"), el("\35\227\131", string.pack(">I4", 41708333)),
      el("\224", el("\176", string.pack(">I2", 1280)), el("\186", string.pack(">I2", 720)))),
    el("\174", el("\131", "\2"), el("\134", "A_OPUS"), el("\34\181\156", "pol"),
      el("\225", el("\181", string.pack(">d", 48000)), el("\159", "\6"))),
    el("\174", el("\131", "\2"), el("\134", "A_AC3"), el("\34\181\156", "eng"),
      el("\225", el("\181", string.pack(">f", 44100)), el("\159", "\2"))),
    el("\174", el("\131", "\17"), el("\134", "S_TEXT/UTF8"), el("\34\181\156", "eng")),
    el("\174", el("\131", "\17"), el("\134", "S_HDMV/PGS")))
  .. el("\31\67\182\117", z(32))
h.eq(rows_of(p, "/b.mkv", mkv, 465625000), {
  ["Tytuł"] = "Film", ["Rozdzielczość"] = "1280 × 720 (HD)", ["Długość"] = "1:02:05",
  ["Obraz"] = "H.264 · 23,976 kl./s",
  ["Ścieżki dźwięku"] = "2: Opus · 48 kHz · 5.1 · pol; AC-3 · 44,1 kHz · stereo · eng",
  ["Napisy"] = "2: eng, PGS", ["Bitrate"] = "1 Mb/s",
}, "Matroska: two sound tracks, subtitles")

h.eq(rows_of(p, "/c.avi", "not a film"), {}, "not a film: nothing")
