local h = ...

-- Headers built here, so no binary files: only the bytes the plugin reads.
local function rows_of(p, path, data, size)
  h.files[path] = data
  local out = {}
  for _, r in ipairs(p.details(path, { name = path:match("[^/]*$"), size = size or #data, mtime = 1 }) or {}) do
    out[r[1]] = r[2]
  end
  return out
end

local function syncsafe(n)
  return string.char((n >> 21) & 127, (n >> 14) & 127, (n >> 7) & 127, n & 127)
end
local function frame(id, text, enc)
  local body = string.char(enc or 3) .. text
  return id .. string.pack(">I4", #body) .. "\0\0" .. body
end
local function utf16le(s)
  local out = { "\255\254" }
  for _, c in utf8.codes(s) do out[#out + 1] = string.pack("<I2", c) end
  return table.concat(out)
end

h.lang = "pl"
local p = h.load()

-- MP3: an ID3v2.3 tag, then an MPEG-1 layer III frame (128 kb/s, 44.1 kHz, joint stereo)
-- with a Xing header: 1000 frames of 1152 samples.
local frames = frame("TIT2", "Wiosna") .. frame("TPE1", utf16le("Zażółć"), 1) .. frame("TALB", "Pory roku")
  .. frame("TYER", "1999") .. frame("TRCK", "3/12") .. frame("TCON", "(17)Rock")
local tag = "ID3\3\0\0" .. syncsafe(#frames) .. frames
local mpeg = "\255\251\144\100" .. ("\0"):rep(32) .. "Xing" .. string.pack(">I4I4", 1, 1000) .. ("\0"):rep(100)
h.eq(rows_of(p, "/a.mp3", tag .. mpeg, #tag + 417960), {
  ["Wykonawca"] = "Zażółć", ["Tytuł"] = "Wiosna", ["Album"] = "Pory roku", ["Rok"] = "1999",
  ["Gatunek"] = "Rock", ["Utwór"] = "3 / 12", ["Długość"] = "0:26", ["Bitrate"] = "128 kb/s (VBR)",
  ["Dźwięk"] = "MP3 · 44,1 kHz · stereo",
}, "MP3 with ID3v2.3 (UTF-16 artist) and a Xing header")

-- An MP3 without a VBR header: the length from the bitrate; ID3v1 at the end.
local cbr = "\255\251\144\100" .. ("\0"):rep(16000 - 4 - 128)
local v1 = "TAG" .. ("Stara piosenka" .. ("\0"):rep(30)):sub(1, 30) .. ("Ktoś" .. ("\0"):rep(30)):sub(1, 30)
  .. ("\0"):rep(30) .. "1985" .. ("\0"):rep(28) .. "\0\5" .. "\0"
h.eq(rows_of(p, "/b.mp3", cbr .. v1), {
  ["Wykonawca"] = "Ktoś", ["Tytuł"] = "Stara piosenka", ["Rok"] = "1985", ["Utwór"] = "5",
  ["Długość"] = "0:01", ["Bitrate"] = "128 kb/s", ["Dźwięk"] = "MP3 · 44,1 kHz · stereo",
}, "MP3 with ID3v1 only, constant bitrate")

-- FLAC: STREAMINFO (48 kHz, 24 bits, stereo, 10 s) and Vorbis comments.
local packed = (48000 << 44) | (1 << 41) | (23 << 36) | 480000
local info = ("\0"):rep(10) .. string.pack(">I8", packed) .. ("\0"):rep(16)
local function comments(list)
  local s = string.pack("<I4", 4) .. "test" .. string.pack("<I4", #list)
  for _, c in ipairs(list) do s = s .. string.pack("<I4", #c) .. c end
  return s
end
local vc = comments({ "TITLE=Lato", "ARTIST=Vivaldi", "DATE=1725-01-01", "TRACKNUMBER=2", "TRACKTOTAL=4" })
local flac = "fLaC" .. "\0" .. string.pack(">I3", #info) .. info .. "\132" .. string.pack(">I3", #vc) .. vc
h.eq(rows_of(p, "/c.flac", flac), {
  ["Wykonawca"] = "Vivaldi", ["Tytuł"] = "Lato", ["Rok"] = "1725", ["Utwór"] = "2 / 4",
  ["Długość"] = "0:10", ["Dźwięk"] = "FLAC · 48 kHz · 24 bitów · stereo",
}, "FLAC")

-- Ogg Vorbis: the identification and comment headers, a last page at 65 s.
local ogg = "OggS" .. ("\0"):rep(23) .. "\1vorbis" .. string.pack("<I4BI4", 0, 1, 22050) .. ("\0"):rep(8)
  .. "\3vorbis" .. comments({ "ARTIST=Ptaki", "TITLE=Las" })
  .. "OggS\0\4" .. string.pack("<i8", 22050 * 65) .. ("\0"):rep(16)
local r = rows_of(p, "/d.ogg", ogg)
h.eq({ r["Wykonawca"], r["Tytuł"], r["Długość"], r["Dźwięk"] }, { "Ptaki", "Las", "1:05", "Ogg Vorbis · 22,05 kHz · mono" },
  "Ogg Vorbis: tags, length from the last page")

h.eq(rows_of(p, "/e.mp3", "nothing here at all"), {}, "not music: nothing")
h.lang = "en"
h.eq(rows_of(p, "/c2.flac", flac)["Sound"], "FLAC · 48 kHz · 24-bit · stereo", "English labels")
