-- PDF information for amber's sidebar: a document's title, author, subject, pages, page
-- size, when it was made and by which program, its PDF version and whether it is
-- encrypted. Read from the document information dictionary (found through the
-- cross-reference table) and the start and end of the file. No program is run; what
-- sits in compressed object streams is not read.

local M = {}

local CHUNK = 65536
-- Bytes of an object read at most.
local OBJECT = 8192

local LABELS = {
  title = { en = "Title", pl = "Tytuł", de = "Titel", es = "Título", lt = "Pavadinimas", lv = "Nosaukums", et = "Pealkiri", nb = "Tittel", fr = "Titre" },
  author = { en = "Author", pl = "Autor", de = "Autor", es = "Autor", lt = "Autorius", lv = "Autors", et = "Autor", nb = "Forfatter", fr = "Auteur" },
  subject = { en = "Subject", pl = "Temat", de = "Thema", es = "Asunto", lt = "Tema", lv = "Tēma", et = "Teema", nb = "Emne", fr = "Sujet" },
  pages = { en = "Pages", pl = "Strony", de = "Seiten", es = "Páginas", lt = "Puslapiai", lv = "Lappuses", et = "Lehekülgi", nb = "Sider", fr = "Pages" },
  page_size = { en = "Page size", pl = "Rozmiar strony", de = "Seitengröße", es = "Tamaño de página", lt = "Puslapio dydis", lv = "Lappuses izmērs", et = "Lehe suurus", nb = "Sidestørrelse", fr = "Taille de page" },
  created = { en = "Created", pl = "Utworzono", de = "Erstellt", es = "Creado", lt = "Sukurta", lv = "Izveidots", et = "Loodud", nb = "Opprettet", fr = "Créé le" },
  modified = { en = "Changed", pl = "Zmieniono", de = "Geändert", es = "Modificado", lt = "Pakeista", lv = "Mainīts", et = "Muudetud", nb = "Endret", fr = "Modifié le" },
  creator = { en = "Made with", pl = "Program", de = "Erstellt mit", es = "Creado con", lt = "Sukurta su", lv = "Izveidots ar", et = "Loodud programmiga", nb = "Laget med", fr = "Créé avec" },
  producer = { en = "PDF by", pl = "PDF z", de = "PDF von", es = "PDF de", lt = "PDF iš", lv = "PDF no", et = "PDF looja", nb = "PDF fra", fr = "PDF par" },
  version = { en = "Version", pl = "Wersja", de = "Version", es = "Versión", lt = "Versija", lv = "Versija", et = "Versioon", nb = "Versjon", fr = "Version" },
  encrypted = { en = "Encrypted", pl = "Zaszyfrowany", de = "Verschlüsselt", es = "Cifrado", lt = "Užšifruotas", lv = "Šifrēts", et = "Krüpteeritud", nb = "Kryptert", fr = "Chiffré" },
  yes = { en = "yes", pl = "tak", de = "ja", es = "sí", lt = "taip", lv = "jā", et = "jah", nb = "ja", fr = "oui" },
  web = { en = "fast web view", pl = "do szybkiego wyświetlania w sieci", de = "für schnelle Webanzeige", es = "vista web rápida", lt = "greitam peržiūrėjimui internete", lv = "ātrai skatīšanai tīmeklī", et = "kiireks veebivaateks", nb = "rask nettvisning", fr = "affichage web rapide" },
  portrait = { en = "portrait", pl = "pionowo", de = "hoch", es = "vertical", lt = "stačias", lv = "vertikāli", et = "püsti", nb = "stående", fr = "portrait" },
  landscape = { en = "landscape", pl = "poziomo", de = "quer", es = "horizontal", lt = "gulsčias", lv = "horizontāli", et = "põiki", nb = "liggende", fr = "paysage" },
}

local function label(key)
  local l = LABELS[key]
  return l[jantar.lang()] or l.en
end

local function latin1(s)
  return (s:gsub("[\128-\255]", function(c) return utf8.char(c:byte()) end))
end

local function utf16be(s)
  local out, i = {}, 1
  while i + 1 <= #s do
    local u = (s:byte(i) << 8) | s:byte(i + 1)
    i = i + 2
    if u >= 0xD800 and u <= 0xDBFF and i + 1 <= #s then
      local lo = (s:byte(i) << 8) | s:byte(i + 1)
      u = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
      i = i + 2
    end
    if u ~= 0 then out[#out + 1] = utf8.char(u) end
  end
  return table.concat(out)
end

-- A string's bytes as text: UTF-16 with its mark, UTF-8 with its mark, else
-- PDFDocEncoding (taken as Latin-1).
local function text_of(bytes)
  local s
  if bytes:sub(1, 2) == "\254\255" then s = utf16be(bytes:sub(3))
  elseif bytes:sub(1, 3) == "\239\187\191" then s = bytes:sub(4)
  else s = latin1(bytes) end
  s = s:gsub("[%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

local ESCAPES = { n = "\n", r = "\r", t = "\t", b = "\b", f = "\f", ["("] = "(", [")"] = ")", ["\\"] = "\\" }

-- The literal string starting at `i` (its "("): its bytes.
local function literal(s, i)
  local out, depth = {}, 0
  i = i + 1
  while i <= #s do
    local c = s:sub(i, i)
    if c == "\\" then
      local n = s:sub(i + 1, i + 1)
      local oct = s:match("^[0-7][0-7]?[0-7]?", i + 1)
      if oct then
        out[#out + 1] = string.char(tonumber(oct, 8) & 0xFF)
        i = i + 1 + #oct
      elseif n == "\r" or n == "\n" then
        i = i + 2
        if n == "\r" and s:sub(i, i) == "\n" then i = i + 1 end
      else
        out[#out + 1] = ESCAPES[n] or n
        i = i + 2
      end
    else
      if c == "(" then depth = depth + 1
      elseif c == ")" then
        if depth == 0 then break end
        depth = depth - 1
      end
      out[#out + 1] = c
      i = i + 1
    end
  end
  return table.concat(out)
end

-- The value of `/key` in the dictionary text `d`, as text (a string) or nil.
local function string_value(d, key)
  local at = d:find("/" .. key .. "%f[^%w]")
  if not at then return nil end
  local i = d:find("[^%s]", at + #key + 1)
  if not i then return nil end
  local c = d:sub(i, i)
  if c == "(" then return text_of(literal(d, i)) end
  if c == "<" and d:sub(i + 1, i + 1) ~= "<" then
    local hex = d:match("^<([%x%s]*)>", i)
    if not hex then return nil end
    hex = hex:gsub("%s", "")
    if #hex % 2 == 1 then hex = hex .. "0" end
    return text_of((hex:gsub("%x%x", function(h) return string.char(tonumber(h, 16)) end)))
  end
  return nil
end

-- "D:20240501123015+02'00'" → "2024-05-01 12:30"
local function date_text(s)
  if not s then return nil end
  local y, mo, d, h, mi = s:match("^D?:?(%d%d%d%d)(%d?%d?)(%d?%d?)(%d?%d?)(%d?%d?)")
  if not y then return nil end
  local out = y
  if mo ~= "" then out = out .. "-" .. mo end
  if d ~= "" then out = out .. "-" .. d end
  if h ~= "" and mi ~= "" then out = out .. " " .. h .. ":" .. mi end
  return out
end

-- The file's start and end, and the objects found through them.
local function document(path, size)
  local doc = { path = path, size = size }
  doc.head = jantar.read_bytes(path, 0, math.min(CHUNK, math.max(size, 1))) or ""
  if size > CHUNK then
    doc.tail_at = size - CHUNK
    doc.tail = jantar.read_bytes(path, doc.tail_at, CHUNK) or ""
  else
    doc.tail_at, doc.tail = 0, doc.head
  end
  return doc
end

-- The trailer's text: after the last "trailer", else the cross-reference stream's dictionary.
local function trailer(doc)
  local t = doc.tail
  local last
  local i = 1
  while true do
    local j = t:find("trailer", i, true)
    if not j then break end
    last, i = j, j + 7
  end
  if last then return t:sub(last, last + 2048) end
  local x = t:find("/Type%s*/XRef")
  if x then return t:sub(math.max(1, x - 1024), x + 1024) end
  return ""
end

-- Where object `n` starts, from the classic cross-reference table at startxref.
local function xref_offset(doc, n)
  local start = 0
  local i = 1
  while true do
    local a, b, v = doc.tail:find("startxref%s+(%d+)", i)
    if not a then break end
    start, i = tonumber(v), b + 1
  end
  if not start or start <= 0 or start >= doc.size then return nil end
  local t = jantar.read_bytes(doc.path, start, math.min(CHUNK, doc.size - start))
  if not t or t:sub(1, 4) ~= "xref" then return nil end
  local pos = 5
  for _ = 1, 100 do
    local a, b, first, count = t:find("^%s*(%d+)%s+(%d+)[ \t]*\r?\n?", pos)
    if not a then return nil end
    first, count = tonumber(first), tonumber(count)
    local entries = b + 1
    if n >= first and n < first + count then
      local at = start + entries - 1 + (n - first) * 20
      local e = jantar.read_bytes(doc.path, at, 20)
      local off, kind = (e or ""):match("^(%d+)%s+%d+%s+([nf])")
      if kind == "n" then return tonumber(off) end
      return nil
    end
    pos = entries + count * 20
    if pos > #t then return nil end
  end
  return nil
end

-- The text of object `n` (up to its "endobj"), or nil.
local function object(doc, n)
  if not n then return nil end
  local pattern = "%f[%d]" .. n .. "%s+%d+%s+obj"
  local at = xref_offset(doc, n)
  if at then
    local t = jantar.read_bytes(doc.path, at, math.min(OBJECT, doc.size - at))
    if t and t:find("^%s*" .. pattern) then
      local e = t:find("endobj", 1, true)
      return e and t:sub(1, e) or t
    end
  end
  for _, part in ipairs({ doc.head, doc.tail }) do
    local a = part:find(pattern)
    if a then
      local e = part:find("endobj", a, true)
      return part:sub(a, e or (a + OBJECT))
    end
  end
  return nil
end

local function ref(d, key)
  local n = (d or ""):match("/" .. key .. "%s+(%d+)%s+%d+%s+R")
  return n and tonumber(n)
end

local SIZES = {
  { "A3", 297, 420 }, { "A4", 210, 297 }, { "A5", 148, 210 }, { "A6", 105, 148 },
  { "B5", 176, 250 }, { "Letter", 216, 279 }, { "Legal", 216, 356 },
}

local function page_size(w_pt, h_pt)
  local w, h = w_pt * 25.4 / 72, h_pt * 25.4 / 72
  if w <= 0 or h <= 0 then return nil end
  local short, long = math.min(w, h), math.max(w, h)
  local name
  for _, s in ipairs(SIZES) do
    if math.abs(short - s[2]) <= 2 and math.abs(long - s[3]) <= 2 then name = s[1] break end
  end
  local mm = string.format("%d × %d mm", math.floor(w + 0.5), math.floor(h + 0.5))
  local way = label(w > h and "landscape" or "portrait")
  if name then return name .. ", " .. way .. " (" .. mm .. ")" end
  return mm
end

local function inspect(path, info)
  local doc = document(path, info.size)
  local found = {}
  found.version = doc.head:match("^%%PDF%-(%d%.%d)")
  if not found.version then return found end
  local tr = trailer(doc)
  found.encrypted = tr:find("/Encrypt", 1, true) ~= nil
  local lin = doc.head:sub(1, 2048):match("/Linearized.-/N%s+(%d+)")
  found.web = doc.head:sub(1, 2048):find("/Linearized", 1, true) ~= nil
  -- The document information dictionary.
  local i = object(doc, ref(tr, "Info"))
  if i and not found.encrypted then
    found.title = string_value(i, "Title")
    found.author = string_value(i, "Author")
    found.subject = string_value(i, "Subject")
    found.creator = string_value(i, "Creator")
    found.producer = string_value(i, "Producer")
    found.created = date_text(string_value(i, "CreationDate"))
    found.modified = date_text(string_value(i, "ModDate"))
  end
  -- Pages: the catalog's page tree, else the linearization's count, else the largest
  -- /Count of a page tree in sight.
  local root = object(doc, ref(tr, "Root"))
  local pages = object(doc, ref(root, "Pages"))
  local count = pages and pages:match("/Count%s+(%d+)")
  count = count or lin
  if not count then
    local best = 0
    for _, part in ipairs({ doc.head, doc.tail }) do
      for d in part:gmatch("/Type%s*/Pages[^>]->>") do
        local c = tonumber(d:match("/Count%s+(%d+)") or 0)
        if c > best then best = c end
      end
    end
    if best > 0 then count = tostring(best) end
  end
  found.pages = count and tonumber(count)
  -- The first page's size (the tree's own when it gives one).
  local box = (pages or ""):match("/MediaBox%s*(%b[])") or doc.head:match("/MediaBox%s*(%b[])")
    or doc.tail:match("/MediaBox%s*(%b[])")
  if box then
    local nums = {}
    for v in box:gmatch("[-%d%.]+") do nums[#nums + 1] = tonumber(v) end
    if #nums == 4 and nums[1] and nums[3] then
      found.size = page_size(nums[3] - nums[1], nums[4] - nums[2])
    end
  end
  return found
end

function M.details(path, info)
  local f = inspect(path, info)
  local rows = {}
  local function add(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
  add("title", f.title)
  add("author", f.author)
  add("subject", f.subject)
  if f.pages and f.pages > 0 then add("pages", tostring(f.pages)) end
  add("page_size", f.size)
  add("created", f.created)
  if f.modified ~= f.created then add("modified", f.modified) end
  add("creator", f.creator)
  if f.producer ~= f.creator then add("producer", f.producer) end
  if f.version then add("version", "PDF " .. f.version .. (f.web and (", " .. label("web")) or "")) end
  if f.encrypted then add("encrypted", label("yes")) end
  return rows
end

return M
