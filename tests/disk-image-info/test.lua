local h = ...

-- Rows as a table: label -> text.
local function rows_of(p, path, size)
  local out = {}
  for _, r in ipairs(p.details(path, { name = path:match("[^/]*$"), size = size or #h.files[path], mtime = 1 }) or {}) do
    out[r[1]] = r[2]
  end
  return out
end

h.lang = "pl"
local p = h.load()

-- Bytes at given offsets (1-based), the rest zero.
local function image(size, parts)
  local t = {}
  local at = 1
  table.sort(parts, function(a, b) return a[1] < b[1] end)
  for _, part in ipairs(parts) do
    t[#t + 1] = ("\0"):rep(part[1] - at)
    t[#t + 1] = part[2]
    at = part[1] + #part[2]
  end
  t[#t + 1] = ("\0"):rep(size - at + 1)
  return table.concat(t)
end
local function pad(s, n) return s .. (" "):rep(n - #s) end

-- ISO 9660: the primary volume descriptor at 32 KiB, an El Torito boot record after it,
-- and an MBR (a hybrid image, as Debian's).
local pvd = 32769
h.files["/i/live.iso"] = image(36864, {
  { 511, "\85\170" },
  { pvd, "\1CD001\1" }, { pvd + 40, pad("JANTAR LIVE", 32) },
  { pvd + 80, string.pack("<I4>I4", 500000, 500000) }, { pvd + 128, string.pack("<I2>I2", 2048, 2048) },
  { pvd + 318, pad("JANTAR", 128) }, { pvd + 574, pad("XORRISO", 128) }, { pvd + 813, "2026122213450000" },
  { 34817, "\0CD001\1EL TORITO SPECIFICATION" },
})
h.eq(rows_of(p, "/i/live.iso"), {
  ["Etykieta"] = "JANTAR LIVE",
  ["Program"] = "XORRISO",
  ["Rodzaj"] = "obraz płyty (ISO 9660)",
  ["Rozmiar"] = "977 MB",
  ["Rozruchowy"] = "tak (także z USB)",
  ["Utworzono"] = "2026-12-22 13:45",
  ["Wydawca"] = "JANTAR",
}, "a hybrid ISO")

-- An MBR with two partitions.
local function entry(kind, sectors) return ("\0"):rep(4) .. string.char(kind) .. ("\0"):rep(3) .. string.pack("<I4I4", 2048, sectors) end
h.files["/i/mbr.img"] = image(512, { { 447, entry(0x0C, 61440) .. entry(0x83, 2000000) }, { 511, "\85\170" } })
h.eq(rows_of(p, "/i/mbr.img"), {
  ["Partycje"] = "MBR, 2: FAT32 30 MB; Linux 977 MB",
  ["Rodzaj"] = "obraz dysku",
}, "MBR partitions")

-- The first sectors of images made with sfdisk, mkfs.ext4 and qemu-img.
h.files_from("/i/gpt.img", "gpt.bin")
h.eq(rows_of(p, "/i/gpt.img", 104857600), {
  ["Partycje"] = "GPT, 2: EFI 20 MB „EFI”; Linux 78 MB „root”",
  ["Rodzaj"] = "obraz dysku",
}, "GPT partitions with names")
h.files_from("/i/ext4.img", "ext4.bin")
h.eq(rows_of(p, "/i/ext4.img", 67108864), {
  ["Etykieta"] = "dane",
  ["Rodzaj"] = "obraz dysku",
  ["System plików"] = "ext4",
}, "ext4 with a label")
h.files_from("/i/disk.qcow2", "disk.qcow2")
h.eq(rows_of(p, "/i/disk.qcow2", 196768), {
  ["Rodzaj"] = "qcow2 3",
  ["Rozmiar dysku"] = "20 GB",
}, "qcow2: the disk it stands for")
