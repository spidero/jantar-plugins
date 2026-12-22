-- Text files in amber's sidebar: how many lines, words and characters, the encoding
-- (UTF-8, UTF-16, ASCII or an 8-bit one) and the line endings (Unix, Windows, old Mac),
-- counted over the first 8 MB. No program is run.

local M = {}

local LABELS = {
  lines = { en = "Lines", pl = "Linie", de = "Zeilen", es = "Líneas", lt = "Eilutės", lv = "Rindas", et = "Ridu", nb = "Linjer", fr = "Lignes" },
  words = { en = "Words", pl = "Słowa", de = "Wörter", es = "Palabras", lt = "Žodžiai", lv = "Vārdi", et = "Sõnu", nb = "Ord", fr = "Mots" },
  chars = { en = "Characters", pl = "Znaki", de = "Zeichen", es = "Caracteres", lt = "Simboliai", lv = "Rakstzīmes", et = "Märke", nb = "Tegn", fr = "Caractères" },
  encoding = { en = "Encoding", pl = "Kodowanie", de = "Kodierung", es = "Codificación", lt = "Koduotė", lv = "Kodējums", et = "Kodeering", nb = "Koding", fr = "Encodage" },
  endings = { en = "Line endings", pl = "Końce linii", de = "Zeilenenden", es = "Fin de línea", lt = "Eilučių pabaigos", lv = "Rindu beigas", et = "Reavahetused", nb = "Linjeslutt", fr = "Fins de ligne" },
  longest = { en = "Longest line", pl = "Najdłuższa linia", de = "Längste Zeile", es = "Línea más larga", lt = "Ilgiausia eilutė", lv = "Garākā rinda", et = "Pikim rida", nb = "Lengste linje", fr = "Ligne la plus longue" },
  eight_bit = { en = "8-bit (not UTF-8: Windows-1250, ISO-8859-2…)", pl = "8-bitowe (nie UTF-8: Windows-1250, ISO-8859-2…)", de = "8 Bit (kein UTF-8: Windows-1252, ISO-8859-1…)", es = "8 bits (no UTF-8: Windows-1252, ISO-8859-1…)", lt = "8 bitų (ne UTF-8: Windows-1257, ISO-8859-13…)", lv = "8 bitu (nav UTF-8: Windows-1257, ISO-8859-13…)", et = "8-bitine (mitte UTF-8: Windows-1257, ISO-8859-15…)", nb = "8-bit (ikke UTF-8: Windows-1252, ISO-8859-1…)", fr = "8 bits (pas UTF-8 : Windows-1252, ISO-8859-1…)" },
  mixed = { en = "mixed", pl = "mieszane", de = "gemischt", es = "mixtos", lt = "mišrios", lv = "jauktas", et = "segamini", nb = "blandet", fr = "mixtes" },
  first = { en = "%s (first 8 MB)", pl = "%s (pierwsze 8 MB)", de = "%s (erste 8 MB)", es = "%s (primeros 8 MB)", lt = "%s (pirmi 8 MB)", lv = "%s (pirmie 8 MB)", et = "%s (esimesed 8 MB)", nb = "%s (første 8 MB)", fr = "%s (8 premiers Mo)" },
  no_newline = { en = "no newline at the end", pl = "bez znaku nowej linii na końcu", de = "kein Zeilenumbruch am Ende", es = "sin salto de línea final", lt = "be naujos eilutės pabaigoje", lv = "bez jaunas rindas beigās", et = "lõpus reavahetuseta", nb = "uten linjeskift til slutt", fr = "sans saut de ligne final" },
  chars_unit = { en = "%s characters", pl = "%s znaków", de = "%s Zeichen", es = "%s caracteres", lt = "%s simbolių", lv = "%s rakstzīmes", et = "%s märki", nb = "%s tegn", fr = "%s caractères" },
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

local MAX = 8 * 1048576

-- 1234567 → "1 234 567"
local function grouped(n)
  local s = tostring(math.floor(n))
  local sep = jantar.lang() == "en" and "," or " "
  return (s:reverse():gsub("(%d%d%d)", "%1" .. sep):reverse():gsub("^" .. sep, ""))
end

function M.details(path, info)
  local rows, add = rows_maker()
  local first = jantar.read_bytes(path, 0, CHUNK)
  if not first or #first == 0 then return rows end
  local encoding
  if first:sub(1, 3) == "\239\187\191" then encoding = "UTF-8 (BOM)"
  elseif first:sub(1, 2) == "\255\254" then encoding = "UTF-16 LE"
  elseif first:sub(1, 2) == "\254\255" then encoding = "UTF-16 BE" end
  if not encoding and first:find("\0", 1, true) then return rows end -- not text
  if encoding and encoding:find("16") then
    add("encoding", encoding)
    return rows
  end
  local lines, words, chars, crlf, cr, lf = 0, 0, 0, 0, 0, 0
  local longest, current = 0, 0
  local ascii, valid = true, true
  local pos, tail_word, last = 0, false, ""
  local carry = ""
  while pos < MAX do
    local part = pos == 0 and first or jantar.read_bytes(path, pos, CHUNK)
    if not part or #part == 0 then break end
    if part:find("\0", 1, true) then return rows end
    local text = carry .. part
    -- Keep an unfinished UTF-8 character for the next part.
    local cut = #text
    for k = #text, math.max(1, #text - 3), -1 do
      local b = text:byte(k)
      if b < 0x80 then break end
      if b >= 0xC0 then
        local need = b >= 0xF0 and 4 or b >= 0xE0 and 3 or 2
        if #text - k + 1 < need then cut = k - 1 end
        break
      end
    end
    carry = text:sub(cut + 1)
    text = text:sub(1, cut)
    if ascii and text:find("[\128-\255]") then ascii = false end
    local n = utf8.len(text)
    if n then chars = chars + n else valid = false chars = chars + #text end
    lf = lf + select(2, text:gsub("\n", ""))
    crlf = crlf + select(2, text:gsub("\r\n", ""))
    cr = cr + select(2, text:gsub("\r", ""))
    local w = select(2, text:gsub("%S+", ""))
    if tail_word and text:find("^%S") then w = w - 1 end
    words = words + w
    tail_word = text:find("%S$") ~= nil
    local function width(line)
      line = line:gsub("\r$", "")
      return utf8.len(line) or #line
    end
    for line in text:gmatch("([^\n]*)\n") do
      local l = current + width(line)
      if l > longest then longest = l end
      current = 0
    end
    current = current + width(text:match("([^\n]*)$") or "")
    last = text:sub(-1)
    pos = pos + #part
    if #part < CHUNK then break end
  end
  if current > longest then longest = current end
  lines = lf + ((last ~= "\n" and last ~= "") and 1 or 0)
  local partial = pos < info.size
  local function maybe(s) return partial and string.format(label("first"), s) or s end
  add("lines", maybe(grouped(lines)))
  add("words", maybe(grouped(words)))
  add("chars", maybe(grouped(chars)))
  if not encoding then encoding = valid and (ascii and "ASCII" or "UTF-8") or label("eight_bit") end
  add("encoding", encoding)
  local endings
  local lone_cr = cr - crlf
  local lone_lf = lf - crlf
  if crlf > 0 and lone_lf == 0 and lone_cr == 0 then endings = "Windows (CRLF)"
  elseif lone_cr > 0 and lf == 0 then endings = "Mac (CR)"
  elseif crlf > 0 or lone_cr > 0 then endings = label("mixed")
  elseif lf > 0 then endings = "Unix (LF)" end
  if endings and last ~= "\n" and not partial then endings = endings .. ", " .. label("no_newline") end
  add("endings", endings)
  if lines > 1 then add("longest", string.format(label("chars_unit"), grouped(longest))) end
  return rows
end

return M
