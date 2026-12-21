local h = ...

-- Headers built here, so no binary files: only the bytes the plugin reads.
local function png(w, h_) return "\137PNG\r\n\26\n" .. string.pack(">I4c4I4I4", 13, "IHDR", w, h_) .. ("\0"):rep(20) end

-- A TIFF block (little or big endian) with IFD0 = { orientation, a pointer to the EXIF
-- directory } and that directory = { DateTimeOriginal }.
local function tiff(little, orientation, date)
  local e = little and "<" or ">"
  local ifd0 = 8
  local sub = ifd0 + 2 + 2 * 12 + 4
  local text = sub + 2 + 12 + 4
  local t = (little and "II" or "MM") .. string.pack(e .. "I2I4", 42, ifd0)
  t = t .. string.pack(e .. "I2", 2)
  t = t .. string.pack(e .. "I2I2I4I2I2", 0x0112, 3, 1, orientation, 0)
  t = t .. string.pack(e .. "I2I2I4I4", 0x8769, 4, 1, sub)
  t = t .. string.pack(e .. "I4", 0)
  t = t .. string.pack(e .. "I2", 1)
  t = t .. string.pack(e .. "I2I2I4I4", 0x9003, 2, #date + 1, text)
  t = t .. string.pack(e .. "I4", 0)
  return t .. date .. "\0"
end

local function segment(marker, body) return "\255" .. string.char(marker) .. string.pack(">I2", #body + 2) .. body end

local function jpeg(w, h_, exif, pad)
  local s = "\255\216"
  if exif then s = s .. segment(0xE1, "Exif\0\0" .. exif) end
  if pad then s = s .. segment(0xE2, ("x"):rep(pad)) .. segment(0xE2, ("x"):rep(pad)) end
  return s .. segment(0xC0, string.pack(">BI2I2B", 8, h_, w, 3) .. ("\0"):rep(9)) .. "\255\218"
end

local info = function(name) return { name = name, size = 1, mtime = 1, mime = "image/png" } end
local p = h.load()
local function cols(path, data)
  h.files[path] = data
  return { p.column("size", path, info(path)), p.column("taken", path, info(path)) }
end

h.eq(cols("/a.png", png(1920, 1080)), { "1920×1080" }, "PNG: dimensions, no date")
h.eq(cols("/b.gif", "GIF89a" .. string.pack("<I2I2", 320, 200) .. ("\0"):rep(20)), { "320×200" }, "GIF")
h.eq(cols("/c.bmp", "BM" .. ("\0"):rep(16) .. string.pack("<i4i4", 640, -480) .. ("\0"):rep(8)), { "640×480" },
  "BMP drawn top down")
local riff = function(kind, data) return "RIFF" .. string.pack("<I4", 100) .. "WEBP" .. kind .. string.pack("<I4", 50) .. data end
h.eq(cols("/d.webp", riff("VP8X", "\0\0\0\0" .. string.pack("<I3I3", 799, 599) .. ("\0"):rep(10))), { "800×600" },
  "WebP (extended)")
h.eq(cols("/e.webp", riff("VP8 ", "\0\0\0\157\1\42" .. string.pack("<I2I2", 1024, 768) .. ("\0"):rep(4))),
  { "1024×768" }, "WebP (lossy)")
-- Lossless: 14 bits of width-1 and of height-1 after the 0x2f signature.
local w1, h1 = 299, 199
local bits = w1 | (h1 << 14)
h.eq(cols("/f.webp", riff("VP8L", "\47" .. string.pack("<I4", bits) .. ("\0"):rep(6))), { "300×200" },
  "WebP (lossless)")

h.eq(cols("/g.jpg", jpeg(4000, 3000)), { "4000×3000" }, "JPEG without EXIF")
h.eq(cols("/h.jpg", jpeg(4000, 3000, tiff(true, 1, "2024:05:01 12:30:15"))), { "4000×3000", "2024-05-01 12:30" },
  "JPEG with EXIF (Intel byte order): the date taken")
h.eq(cols("/i.jpg", jpeg(4000, 3000, tiff(false, 6, "2023:12:24 18:05:00"))), { "3000×4000", "2023-12-24 18:05" },
  "JPEG with EXIF (Motorola byte order), turned: width and height swap")
h.eq(cols("/j.jpg", jpeg(64, 48, tiff(true, 1, "0000:00:00 00:00:00"))), { "64×48" }, "an empty date is left out")
-- Segments past the first 64 KiB (a big thumbnail in front of the frame).
h.eq(cols("/k.jpg", jpeg(5000, 2500, nil, 40000)), { "5000×2500" }, "a frame header past 64 KiB is found")

h.eq(cols("/l.png", "not a picture at all, just text that is long enough"), {}, "not a picture: empty cells")
h.eq(cols("/m.jpg", "\255\216\255\224\0"), {}, "a cut JPEG: empty cells")
h.files["/none.png"] = nil
h.eq({ p.column("size", "/none.png", info("/none.png")) }, {}, "a file that cannot be read: an empty cell")
h.eq(p.column("other", "/a.png", info("/a.png")), nil, "an unknown column: nothing")
