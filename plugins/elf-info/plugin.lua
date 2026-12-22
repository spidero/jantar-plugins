-- Programs and libraries in amber's sidebar: what an ELF file is (a program, a library,
-- an object file), for which processor, the libraries it needs, its loader, and whether
-- it keeps its symbols and debugging information. Read from the ELF headers. No program
-- is run.

local M = {}

local LABELS = {
  kind = { en = "Kind", pl = "Rodzaj", de = "Art", es = "Tipo", lt = "Rūšis", lv = "Veids", et = "Liik", nb = "Type", fr = "Type" },
  program = { en = "program", pl = "program", de = "Programm", es = "programa", lt = "programa", lv = "programma", et = "programm", nb = "program", fr = "programme" },
  static_program = { en = "program, statically linked", pl = "program, linkowany statycznie", de = "Programm, statisch gelinkt", es = "programa, enlazado estáticamente", lt = "programa, susieta statiškai", lv = "programma, statiski saistīta", et = "programm, staatiliselt lingitud", nb = "program, statisk lenket", fr = "programme, lié statiquement" },
  library = { en = "shared library", pl = "biblioteka współdzielona", de = "gemeinsame Bibliothek", es = "biblioteca compartida", lt = "bendroji biblioteka", lv = "koplietojamā bibliotēka", et = "jagatud teek", nb = "delt bibliotek", fr = "bibliothèque partagée" },
  object = { en = "object file", pl = "plik obiektowy", de = "Objektdatei", es = "archivo objeto", lt = "objektinis failas", lv = "objektfails", et = "objektifail", nb = "objektfil", fr = "fichier objet" },
  core = { en = "core dump", pl = "zrzut pamięci", de = "Speicherabzug", es = "volcado de memoria", lt = "atminties iškrova", lv = "atmiņas izmete", et = "mälutõmmis", nb = "minnedump", fr = "vidage mémoire" },
  arch = { en = "Processor", pl = "Procesor", de = "Prozessor", es = "Procesador", lt = "Procesorius", lv = "Procesors", et = "Protsessor", nb = "Prosessor", fr = "Processeur" },
  bits = { en = "%d-bit", pl = "%d bity", de = "%d Bit", es = "%d bits", lt = "%d bitų", lv = "%d biti", et = "%d-bitine", nb = "%d-bit", fr = "%d bits" },
  libraries = { en = "Libraries", pl = "Biblioteki", de = "Bibliotheken", es = "Bibliotecas", lt = "Bibliotekos", lv = "Bibliotēkas", et = "Teegid", nb = "Biblioteker", fr = "Bibliothèques" },
  soname = { en = "Library name", pl = "Nazwa biblioteki", de = "Bibliotheksname", es = "Nombre de biblioteca", lt = "Bibliotekos pavadinimas", lv = "Bibliotēkas nosaukums", et = "Teegi nimi", nb = "Biblioteksnavn", fr = "Nom de bibliothèque" },
  loader = { en = "Loader", pl = "Program ładujący", de = "Lader", es = "Cargador", lt = "Įkėlėjas", lv = "Ielādētājs", et = "Laadur", nb = "Laster", fr = "Chargeur" },
  symbols = { en = "Symbols", pl = "Symbole", de = "Symbole", es = "Símbolos", lt = "Simboliai", lv = "Simboli", et = "Sümbolid", nb = "Symboler", fr = "Symboles" },
  stripped = { en = "stripped", pl = "usunięte", de = "entfernt", es = "eliminados", lt = "pašalinti", lv = "noņemti", et = "eemaldatud", nb = "fjernet", fr = "supprimés" },
  kept = { en = "kept", pl = "są", de = "vorhanden", es = "presentes", lt = "yra", lv = "ir", et = "olemas", nb = "beholdt", fr = "présents" },
  debug = { en = "with debugging information", pl = "z informacjami do debugowania", de = "mit Debug-Informationen", es = "con información de depuración", lt = "su derinimo informacija", lv = "ar atkļūdošanas informāciju", et = "silumisteabega", nb = "med feilsøkingsinformasjon", fr = "avec informations de débogage" },
  language = { en = "Written in", pl = "Napisany w", de = "Geschrieben in", es = "Escrito en", lt = "Parašyta", lv = "Rakstīts", et = "Kirjutatud", nb = "Skrevet i", fr = "Écrit en" },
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

local MACHINES = {
  [3] = "x86", [62] = "x86-64", [40] = "ARM", [183] = "ARM64 (AArch64)", [243] = "RISC-V", [8] = "MIPS",
  [20] = "PowerPC", [21] = "PowerPC 64", [22] = "IBM Z (s390)", [2] = "SPARC", [43] = "SPARC 64", [258] = "LoongArch",
  [247] = "BPF", [50] = "IA-64",
}

local function inspect(path)
  local get = reader(path)
  local h = get(0, 64)
  if not h or #h < 52 or h:sub(1, 4) ~= "\127ELF" then return nil end
  local is64, little = h:byte(5) == 2, h:byte(6) == 1
  local e = little and "<" or ">"
  local A = is64 and "I8" or "I4"
  local f = { bits = is64 and 64 or 32 }
  local etype, machine = string.unpack(e .. "I2I2", h, 17)
  f.machine = MACHINES[machine] or ("#" .. machine)
  local phoff, shoff, phentsize, phnum, shentsize, shnum, shstrndx
  if is64 then
    phoff, shoff = string.unpack(e .. "I8I8", h, 33)
    phentsize, phnum, shentsize, shnum, shstrndx = string.unpack(e .. "I2I2I2I2I2", h, 55)
  else
    phoff, shoff = string.unpack(e .. "I4I4", h, 29)
    phentsize, phnum, shentsize, shnum, shstrndx = string.unpack(e .. "I2I2I2I2I2", h, 43)
  end
  -- Program headers: the loader, the dynamic section, the loaded segments.
  local loads, dynamic = {}, nil
  for k = 0, math.min(phnum, 64) - 1 do
    local p = get(phoff + k * phentsize, phentsize)
    if not p then break end
    local ptype = string.unpack(e .. "I4", p)
    local off, vaddr, filesz
    if is64 then off, vaddr, _, filesz = string.unpack(e .. "I8I8I8I8", p, 9)
    else off, vaddr, _, filesz = string.unpack(e .. "I4I4I4I4", p, 5) end
    if ptype == 3 then
      local s = get(off, math.min(filesz, 256))
      f.loader = s and s:match("^[^%z]+")
    elseif ptype == 2 then
      dynamic = { off = off, size = filesz }
    elseif ptype == 1 then
      loads[#loads + 1] = { off = off, vaddr = vaddr, size = filesz }
    end
  end
  if etype == 1 then f.kind = "object"
  elseif etype == 4 then f.kind = "core"
  elseif etype == 2 then f.kind = f.loader and "program" or "static_program"
  elseif etype == 3 then f.kind = f.loader and "program" or "library" end
  -- The dynamic section: the libraries needed and the library's own name.
  if dynamic then
    local entsize = is64 and 16 or 8
    local needed, strtab, soname = {}, nil, nil
    for k = 0, math.min(dynamic.size // entsize, 512) - 1 do
      local d = get(dynamic.off + k * entsize, entsize)
      if not d then break end
      local tag, val = string.unpack(e .. A .. A, d)
      if tag == 0 then break end
      if tag == 1 then needed[#needed + 1] = val
      elseif tag == 5 then strtab = val
      elseif tag == 14 then soname = val end
    end
    if strtab then
      local base
      for _, l in ipairs(loads) do
        if strtab >= l.vaddr and strtab < l.vaddr + l.size then base = l.off + (strtab - l.vaddr) end
      end
      if base then
        local function str(o)
          local s = get(base + o, 256)
          return s and s:match("^[^%z]+")
        end
        f.needed = {}
        for _, o in ipairs(needed) do f.needed[#f.needed + 1] = str(o) end
        if soname then f.soname = str(soname) end
      end
    end
  end
  -- Section names: symbols, debugging information, the language some compilers leave.
  if shoff > 0 and shnum > 0 and shnum < 4096 and shstrndx < shnum then
    local function section(k)
      local s = get(shoff + k * shentsize, shentsize)
      if not s then return nil end
      if is64 then
        local name, stype = string.unpack(e .. "I4I4", s)
        local off, size = string.unpack(e .. "I8I8", s, 25)
        return name, stype, off, size
      end
      local name, stype = string.unpack(e .. "I4I4", s)
      local off, size = string.unpack(e .. "I4I4", s, 17)
      return name, stype, off, size
    end
    local _, _, stroff, strsize = section(shstrndx)
    local names = {}
    if stroff then
      for k = 0, shnum - 1 do
        local n = section(k)
        if n and n < strsize then
          local s = get(stroff + n, 64)
          local nm = s and s:match("^[^%z]+")
          if nm then names[nm] = true end
        end
      end
    end
    f.symtab = names[".symtab"] or false
    f.debug = names[".debug_info"] or names[".zdebug_info"] or false
    if names[".go.buildinfo"] or names[".gopclntab"] then f.language = "Go"
    elseif names[".rustc"] then f.language = "Rust" end
  end
  return f
end

function M.details(path, info)
  local rows, add = rows_maker()
  local f = inspect(path)
  if not f then return rows end
  add("kind", f.kind and label(f.kind))
  add("arch", f.machine .. ", " .. string.format(label("bits"), f.bits))
  if f.needed and #f.needed > 0 then
    local text = table.concat(f.needed, ", ", 1, math.min(#f.needed, 6))
    if #f.needed > 6 then text = text .. " … (" .. #f.needed .. ")" end
    add("libraries", text)
  end
  add("soname", f.soname)
  add("loader", f.loader)
  if f.symtab ~= nil then
    local s = label(f.symtab and "kept" or "stripped")
    if f.debug then s = s .. ", " .. label("debug") end
    add("symbols", s)
  end
  add("language", f.language)
  return rows
end

return M
