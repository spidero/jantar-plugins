-- Disk images in amber's sidebar: an ISO's label, publisher, date and whether it starts
-- a computer (also from a USB stick); a disk image's partitions (MBR or GPT) or file
-- system (ext, FAT, NTFS, Btrfs, XFS, squashfs, LUKS) and label; a qcow2 image's size.
-- Read from the image's first sectors. No program is run.

local M = {}

local LABELS = {
  label_ = { en = "Label", pl = "Etykieta", de = "Bezeichnung", es = "Etiqueta", lt = "Etiketė", lv = "Etiķete", et = "Silt", nb = "Etikett", fr = "Étiquette" },
  kind = { en = "Kind", pl = "Rodzaj", de = "Art", es = "Tipo", lt = "Rūšis", lv = "Veids", et = "Liik", nb = "Type", fr = "Type" },
  publisher = { en = "Publisher", pl = "Wydawca", de = "Herausgeber", es = "Editor", lt = "Leidėjas", lv = "Izdevējs", et = "Väljaandja", nb = "Utgiver", fr = "Éditeur" },
  made_with = { en = "Made with", pl = "Program", de = "Erstellt mit", es = "Creado con", lt = "Sukurta su", lv = "Izveidots ar", et = "Loodud programmiga", nb = "Laget med", fr = "Créé avec" },
  created = { en = "Created", pl = "Utworzono", de = "Erstellt", es = "Creado", lt = "Sukurta", lv = "Izveidots", et = "Loodud", nb = "Opprettet", fr = "Créé le" },
  boot = { en = "Starts a computer", pl = "Rozruchowy", de = "Startfähig", es = "Arrancable", lt = "Paleidžiamasis", lv = "Sāknējams", et = "Käivitatav", nb = "Oppstartbar", fr = "Amorçable" },
  size = { en = "Size", pl = "Rozmiar", de = "Größe", es = "Tamaño", lt = "Dydis", lv = "Izmērs", et = "Suurus", nb = "Størrelse", fr = "Taille" },
  disk_size = { en = "Disk size", pl = "Rozmiar dysku", de = "Datenträgergröße", es = "Tamaño del disco", lt = "Disko dydis", lv = "Diska izmērs", et = "Ketta suurus", nb = "Diskstørrelse", fr = "Taille du disque" },
  partitions = { en = "Partitions", pl = "Partycje", de = "Partitionen", es = "Particiones", lt = "Skaidiniai", lv = "Nodalījumi", et = "Partitsioonid", nb = "Partisjoner", fr = "Partitions" },
  file_system = { en = "File system", pl = "System plików", de = "Dateisystem", es = "Sistema de archivos", lt = "Failų sistema", lv = "Failu sistēma", et = "Failisüsteem", nb = "Filsystem", fr = "Système de fichiers" },
  cd = { en = "CD/DVD image (ISO 9660)", pl = "obraz płyty (ISO 9660)", de = "CD/DVD-Abbild (ISO 9660)", es = "imagen de CD/DVD (ISO 9660)", lt = "CD/DVD atvaizdas (ISO 9660)", lv = "CD/DVD attēls (ISO 9660)", et = "CD/DVD tõmmis (ISO 9660)", nb = "CD/DVD-bilde (ISO 9660)", fr = "image CD/DVD (ISO 9660)" },
  disk = { en = "disk image", pl = "obraz dysku", de = "Datenträgerabbild", es = "imagen de disco", lt = "disko atvaizdas", lv = "diska attēls", et = "kettatõmmis", nb = "diskbilde", fr = "image disque" },
  uefi_bios = { en = "yes (UEFI and BIOS, also from USB)", pl = "tak (UEFI i BIOS, także z USB)", de = "ja (UEFI und BIOS, auch von USB)", es = "sí (UEFI y BIOS, también desde USB)", lt = "taip (UEFI ir BIOS, ir iš USB)", lv = "jā (UEFI un BIOS, arī no USB)", et = "jah (UEFI ja BIOS, ka USB-lt)", nb = "ja (UEFI og BIOS, også fra USB)", fr = "oui (UEFI et BIOS, aussi depuis USB)" },
  yes_cd = { en = "yes (from a CD/DVD)", pl = "tak (z płyty)", de = "ja (von CD/DVD)", es = "sí (desde CD/DVD)", lt = "taip (iš CD/DVD)", lv = "jā (no CD/DVD)", et = "jah (CD/DVD-lt)", nb = "ja (fra CD/DVD)", fr = "oui (depuis un CD/DVD)" },
  yes_usb = { en = "yes (also from USB)", pl = "tak (także z USB)", de = "ja (auch von USB)", es = "sí (también desde USB)", lt = "taip (ir iš USB)", lv = "jā (arī no USB)", et = "jah (ka USB-lt)", nb = "ja (også fra USB)", fr = "oui (aussi depuis USB)" },
  no = { en = "no", pl = "nie", de = "nein", es = "no", lt = "ne", lv = "nē", et = "ei", nb = "nei", fr = "non" },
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

local MBR_TYPES = { [0x07] = "NTFS/exFAT", [0x0B] = "FAT32", [0x0C] = "FAT32", [0x0E] = "FAT16", [0x06] = "FAT16",
  [0x83] = "Linux", [0x82] = "swap", [0x8E] = "LVM", [0xEF] = "EFI", [0xEE] = "GPT", [0x05] = "extended", [0x0F] = "extended",
  [0xFD] = "RAID", [0xA5] = "FreeBSD", [0xAF] = "macOS", [0x00] = nil }
local GPT_TYPES = {
  ["C12A7328-F81F-11D2-BA4B-00A0C93EC93B"] = "EFI", ["0FC63DAF-8483-4772-8E79-3D69D8477DE4"] = "Linux",
  ["0657FD6D-A4AB-43C4-84E5-0933C84B4F4F"] = "swap", ["EBD0A0A2-B9E5-4433-87C0-68B6B72699C7"] = "Windows",
  ["E3C9E316-0B5C-4DB8-817D-F92DF00215AE"] = "MS reserved", ["DE94BBA4-06D1-4D40-A16A-BFD50179D6AC"] = "Windows recovery",
  ["21686148-6449-6E6F-744E-656564454649"] = "BIOS boot", ["4F68BCE3-E8CD-4DB1-96E7-FBCAF984B709"] = "Linux /",
  ["933AC7E1-2EB4-4F13-B844-0E14E2AEF915"] = "Linux /home", ["E6D6D379-F507-44C2-A23C-238F2A3DF928"] = "LVM",
  ["CA7D7CCB-63ED-4C53-861C-1742536059CC"] = "LUKS", ["48465300-0000-11AA-AA11-00306543ECAC"] = "macOS (HFS+)",
  ["7C3457EF-0000-11AA-AA11-00306543ECAC"] = "macOS (APFS)",
}

local function guid(b)
  local d1, d2, d3 = string.unpack("<I4I2I2", b)
  return string.format("%08X-%04X-%04X-%s-%s", d1, d2, d3, b:sub(9, 10):gsub(".", function(c) return string.format("%02X", c:byte()) end),
    b:sub(11, 16):gsub(".", function(c) return string.format("%02X", c:byte()) end))
end

local function utf16le(s)
  local out = {}
  for i = 1, #s - 1, 2 do
    local u = s:byte(i) | (s:byte(i + 1) << 8)
    if u == 0 then break end
    if u < 0xD800 or u > 0xDFFF then out[#out + 1] = utf8.char(u) end
  end
  return table.concat(out)
end

-- A file system starting at `at`: (name, label).
local function file_system(get, at)
  local b = get(at, 4096)
  if not b or #b < 1088 then return nil end
  if string.unpack("<I2", b, 1024 + 57) == 0xEF53 then
    local compat = string.unpack("<I4", b, 1024 + 97)
    local incompat = string.unpack("<I4", b, 1024 + 97 + 4)
    local name = (incompat & 0x40) ~= 0 and "ext4" or (compat & 4) ~= 0 and "ext3" or "ext2"
    return name, trim(b:sub(1024 + 121, 1024 + 136))
  end
  if b:sub(83, 90) == "FAT32   " then return "FAT32", trim(b:sub(72, 82)) end
  if b:sub(55, 62):match("^FAT1[26]") then return b:sub(55, 59), trim(b:sub(44, 54)) end
  if b:sub(4, 11) == "NTFS    " then return "NTFS", nil end
  if b:sub(4, 11) == "EXFAT   " then return "exFAT", nil end
  if b:sub(1, 4) == "hsqs" then return "squashfs", nil end
  if b:sub(1, 6) == "LUKS\186\190" then return "LUKS " .. string.unpack(">I2", b, 7), trim(b:sub(25, 72)) end
  if b:sub(1, 4) == "XFSB" then return "XFS", trim(b:sub(109, 120)) end
  local bt = get(at + 65536 + 64, 8)
  if bt == "_BHRfS_M" then
    local l = get(at + 65536 + 299, 256)
    return "Btrfs", l and trim(l)
  end
  return nil
end

local function iso_date(s)
  local y, mo, d, h, mi = s:match("^(%d%d%d%d)(%d%d)(%d%d)(%d%d)(%d%d)")
  if not y or y == "0000" then return nil end
  return y .. "-" .. mo .. "-" .. d .. " " .. h .. ":" .. mi
end

function M.details(path, info)
  local rows, add = rows_maker()
  local get = reader(path)
  local head = get(0, 512)
  if not head then return rows end
  -- qcow2: the disk it stands for.
  if head:sub(1, 4) == "QFI\251" then
    add("kind", "qcow2 " .. string.unpack(">I4", head, 5))
    add("disk_size", bytes_text(string.unpack(">I8", head, 25)))
    return rows
  end
  local mbr = #head == 512 and head:sub(511, 512) == "\85\170"
  local pvd = get(32768, 2048)
  if pvd and pvd:sub(2, 6) == "CD001" and pvd:byte(1) == 1 then
    add("kind", label("cd"))
    add("label_", trim(pvd:sub(41, 72)))
    add("publisher", trim(pvd:sub(319, 446)))
    add("made_with", trim(pvd:sub(575, 702)))
    add("created", iso_date(pvd:sub(814, 830)))
    local blocks, bsize = string.unpack("<I4", pvd, 81), string.unpack("<I2", pvd, 129)
    add("size", bytes_text(blocks * bsize))
    local br = get(34816, 64)
    local torito = br and br:sub(2, 6) == "CD001" and br:byte(1) == 0 and br:sub(8, 30):find("EL TORITO", 1, true)
    local uefi = get(512, 8) == "EFI PART"
    for k = 0, 3 do
      if mbr and head:byte(447 + k * 16 + 4) == 0xEF then uefi = true end
    end
    if torito and uefi then add("boot", label("uefi_bios"))
    elseif torito and mbr then add("boot", label("yes_usb"))
    elseif torito then add("boot", label("yes_cd"))
    else add("boot", label("no")) end
    return rows
  end
  local fs, fs_label = file_system(get, 0)
  if fs then
    add("kind", label("disk"))
    add("file_system", fs)
    add("label_", fs_label)
    return rows
  end
  if not mbr then return rows end
  add("kind", label("disk"))
  local parts = {}
  local sector = 512
  local first_type = head:byte(447 + 4)
  if first_type == 0xEE then
    local g = get(512, 92)
    if g and g:sub(1, 8) == "EFI PART" then
      local entries, n, esize = string.unpack("<I8I4I4", g, 73)
      for k = 0, math.min(n, 128) - 1 do
        local e = get(entries * sector + k * esize, 128)
        if not e then break end
        local t = guid(e:sub(1, 16))
        if t ~= "00000000-0000-0000-0000-000000000000" then
          local lo, hi = string.unpack("<I8I8", e, 33)
          local name = utf16le(e:sub(57, 128))
          local kind = GPT_TYPES[t] or "?"
          parts[#parts + 1] = kind .. " " .. bytes_text((hi - lo + 1) * sector) .. (name ~= "" and (" „" .. name .. "”") or "")
        end
      end
      add("partitions", "GPT, " .. #parts .. ": " .. table.concat(parts, "; "))
      return rows
    end
  end
  for k = 0, 3 do
    local e = head:sub(447 + k * 16, 462 + k * 16)
    local t = e:byte(5)
    if t ~= 0 then
      local count = string.unpack("<I4", e, 13)
      parts[#parts + 1] = (MBR_TYPES[t] or string.format("0x%02X", t)) .. " " .. bytes_text(count * sector)
    end
  end
  if #parts > 0 then add("partitions", "MBR, " .. #parts .. ": " .. table.concat(parts, "; ")) end
  return rows
end

return M
