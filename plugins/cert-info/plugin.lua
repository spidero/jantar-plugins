-- Certificates and keys in amber's sidebar: whom an X.509 certificate is for, who issued
-- it, from and until when it is valid (and whether it has expired), its other names and
-- key; how many certificates a bundle holds; what kind of key or request a PEM file is.
-- Read from the PEM or DER file. No program is run.

local M = {}

local LABELS = {
  subject = { en = "Issued to", pl = "Dla", de = "Ausgestellt für", es = "Emitido para", lt = "Išduotas", lv = "Izdots", et = "Väljastatud", nb = "Utstedt til", fr = "Délivré à" },
  issuer = { en = "Issued by", pl = "Wystawca", de = "Aussteller", es = "Emisor", lt = "Išdavė", lv = "Izdevējs", et = "Väljastaja", nb = "Utstedt av", fr = "Émetteur" },
  self_signed = { en = "self-signed", pl = "podpisany sam przez siebie", de = "selbst signiert", es = "autofirmado", lt = "pasirašytas savo paties", lv = "pašparakstīts", et = "isesigneeritud", nb = "selvsignert", fr = "auto-signé" },
  valid_from = { en = "Valid from", pl = "Ważny od", de = "Gültig ab", es = "Válido desde", lt = "Galioja nuo", lv = "Derīgs no", et = "Kehtib alates", nb = "Gyldig fra", fr = "Valide du" },
  valid_to = { en = "Valid until", pl = "Ważny do", de = "Gültig bis", es = "Válido hasta", lt = "Galioja iki", lv = "Derīgs līdz", et = "Kehtib kuni", nb = "Gyldig til", fr = "Valide jusqu'au" },
  expired = { en = "expired", pl = "wygasł", de = "abgelaufen", es = "caducado", lt = "nebegalioja", lv = "beidzies", et = "aegunud", nb = "utløpt", fr = "expiré" },
  days_left = { en = "%d days left", pl = "zostało %d dni", de = "noch %d Tage", es = "quedan %d días", lt = "liko %d d.", lv = "atlikušas %d dienas", et = "jäänud %d päeva", nb = "%d dager igjen", fr = "encore %d jours" },
  names = { en = "Names", pl = "Nazwy", de = "Namen", es = "Nombres", lt = "Vardai", lv = "Nosaukumi", et = "Nimed", nb = "Navn", fr = "Noms" },
  key = { en = "Key", pl = "Klucz", de = "Schlüssel", es = "Clave", lt = "Raktas", lv = "Atslēga", et = "Võti", nb = "Nøkkel", fr = "Clé" },
  ca = { en = "Authority", pl = "Urząd certyfikacji", de = "Zertifizierungsstelle", es = "Autoridad", lt = "Sertifikavimo įstaiga", lv = "Sertifikācijas iestāde", et = "Sertifitseerimiskeskus", nb = "Sertifiseringsinstans", fr = "Autorité" },
  yes = { en = "yes", pl = "tak", de = "ja", es = "sí", lt = "taip", lv = "jā", et = "jah", nb = "ja", fr = "oui" },
  count = { en = "Certificates", pl = "Certyfikaty", de = "Zertifikate", es = "Certificados", lt = "Sertifikatai", lv = "Sertifikāti", et = "Sertifikaate", nb = "Sertifikater", fr = "Certificats" },
  kind = { en = "Kind", pl = "Rodzaj", de = "Art", es = "Tipo", lt = "Rūšis", lv = "Veids", et = "Liik", nb = "Type", fr = "Type" },
  private_key = { en = "private key", pl = "klucz prywatny", de = "privater Schlüssel", es = "clave privada", lt = "privatusis raktas", lv = "privātā atslēga", et = "privaatvõti", nb = "privat nøkkel", fr = "clé privée" },
  public_key = { en = "public key", pl = "klucz publiczny", de = "öffentlicher Schlüssel", es = "clave pública", lt = "viešasis raktas", lv = "publiskā atslēga", et = "avalik võti", nb = "offentlig nøkkel", fr = "clé publique" },
  request = { en = "certificate request", pl = "wniosek o certyfikat", de = "Zertifikatsanforderung", es = "solicitud de certificado", lt = "sertifikato užklausa", lv = "sertifikāta pieprasījums", et = "sertifikaaditaotlus", nb = "sertifikatforespørsel", fr = "demande de certificat" },
  encrypted_key = { en = "encrypted private key", pl = "zaszyfrowany klucz prywatny", de = "verschlüsselter privater Schlüssel", es = "clave privada cifrada", lt = "užšifruotas privatusis raktas", lv = "šifrēta privātā atslēga", et = "krüpteeritud privaatvõti", nb = "kryptert privat nøkkel", fr = "clé privée chiffrée" },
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

local B64 = {}
do
  local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  for i = 1, #chars do B64[chars:byte(i)] = i - 1 end
end

local function unbase64(s)
  local out, acc, n = {}, 0, 0
  for i = 1, #s do
    local v = B64[s:byte(i)]
    if v then
      acc, n = (acc << 6) | v, n + 6
      if n >= 8 then
        n = n - 8
        out[#out + 1] = string.char((acc >> n) & 0xFF)
      end
    end
  end
  return table.concat(out)
end

-- One DER element at `i`: (tag, start of its value, end of its value).
local function element(d, i)
  local tag, len = d:byte(i), d:byte(i + 1)
  if not tag or not len then return nil end
  local at = i + 2
  if len >= 0x80 then
    local k = len & 0x7F
    if k == 0 or k > 4 then return nil end
    len = 0
    for j = 0, k - 1 do len = (len << 8) | (d:byte(at + j) or 0) end
    at = at + k
  end
  if at + len - 1 > #d then return nil end
  return tag, at, at + len - 1
end

-- The children of the constructed element whose value is [from, to].
local function children(d, from, to)
  local list, i = {}, from
  while i <= to do
    local tag, a, b = element(d, i)
    if not tag then break end
    list[#list + 1] = { tag = tag, a = a, b = b }
    i = b + 1
  end
  return list
end

local function oid(d, a, b)
  local first = d:byte(a)
  local parts = { first // 40, first % 40 }
  local v = 0
  for i = a + 1, b do
    local c = d:byte(i)
    v = (v << 7) | (c & 0x7F)
    if c < 0x80 then parts[#parts + 1] = v v = 0 end
  end
  return table.concat(parts, ".")
end

local function str(d, e)
  local s = d:sub(e.a, e.b)
  if e.tag == 0x1E then -- BMPString
    local out = {}
    for i = 1, #s - 1, 2 do out[#out + 1] = utf8.char((s:byte(i) << 8) | s:byte(i + 1)) end
    return table.concat(out)
  end
  if e.tag == 0x14 then return latin1(s) end
  return utf8_or_latin1(s)
end

-- A Name: its common name, else its organisation, else its first value.
local function name_of(d, e)
  local found = {}
  for _, set in ipairs(children(d, e.a, e.b)) do
    for _, atv in ipairs(children(d, set.a, set.b)) do
      local kv = children(d, atv.a, atv.b)
      if #kv == 2 and kv[1].tag == 6 then found[oid(d, kv[1].a, kv[1].b)] = str(d, kv[2]) end
    end
  end
  local cn, o = found["2.5.4.3"], found["2.5.4.10"]
  if cn and o and not cn:find(o, 1, true) then return cn .. " (" .. o .. ")" end
  return cn or o or found["2.5.4.11"]
end

-- UTCTime or GeneralizedTime → seconds since 1970 (UTC) and "YYYY-MM-DD".
local function time_of(d, e)
  local s = d:sub(e.a, e.b)
  local y, mo, da, h, mi
  if e.tag == 0x17 then
    y, mo, da, h, mi = s:match("^(%d%d)(%d%d)(%d%d)(%d%d)(%d%d)")
    if y then y = tonumber(y) y = y + (y < 50 and 2000 or 1900) end
  else
    y, mo, da, h, mi = s:match("^(%d%d%d%d)(%d%d)(%d%d)(%d%d)(%d%d)")
    y = tonumber(y)
  end
  if not y then return nil end
  mo, da = tonumber(mo), tonumber(da)
  -- Days since 1970 (civil from days, H. Hinnant).
  local yy = mo <= 2 and y - 1 or y
  local era = yy // 400
  local yoe = yy - era * 400
  local doy = (153 * (mo + (mo > 2 and -3 or 9)) + 2) // 5 + da - 1
  local doe = yoe * 365 + yoe // 4 - yoe // 100 + doy
  local days = era * 146097 + doe - 719468
  return days * 86400 + tonumber(h) * 3600 + tonumber(mi) * 60, string.format("%04d-%02d-%02d", y, mo, da)
end

local CURVES = { ["1.2.840.10045.3.1.7"] = "P-256", ["1.3.132.0.34"] = "P-384", ["1.3.132.0.35"] = "P-521" }

local function key_of(d, spki)
  local parts = children(d, spki.a, spki.b)
  if #parts < 2 then return nil end
  local alg = children(d, parts[1].a, parts[1].b)
  if not alg[1] or alg[1].tag ~= 6 then return nil end
  local id = oid(d, alg[1].a, alg[1].b)
  if id == "1.2.840.113549.1.1.1" then
    -- BIT STRING { SEQUENCE { modulus, exponent } }
    local bits = parts[2]
    local seq = children(d, bits.a + 1, bits.b)[1]
    local mod = seq and children(d, seq.a, seq.b)[1]
    if mod then
      local len = mod.b - mod.a + 1
      if d:byte(mod.a) == 0 then len = len - 1 end
      return "RSA " .. len * 8
    end
    return "RSA"
  elseif id == "1.2.840.10045.2.1" then
    local curve = alg[2] and alg[2].tag == 6 and CURVES[oid(d, alg[2].a, alg[2].b)]
    return "ECDSA" .. (curve and (" " .. curve) or "")
  elseif id == "1.3.101.112" then return "Ed25519"
  elseif id == "1.3.101.113" then return "Ed448" end
  return id
end

local function certificate(d)
  local _, a, b = element(d, 1)
  if not a then return nil end
  local top = children(d, a, b)
  local tbs = top[1] and children(d, top[1].a, top[1].b)
  if not tbs or #tbs < 6 then return nil end
  local i = tbs[1].tag == 0xA0 and 2 or 1
  local issuer, validity, subject, spki = tbs[i + 2], tbs[i + 3], tbs[i + 4], tbs[i + 5]
  local c = { issuer = name_of(d, issuer), subject = name_of(d, subject) }
  c.self = d:sub(issuer.a, issuer.b) == d:sub(subject.a, subject.b)
  local times = children(d, validity.a, validity.b)
  if times[1] then _, c.from = time_of(d, times[1]) end
  if times[2] then c.until_s, c.to = time_of(d, times[2]) end
  c.key = spki and key_of(d, spki)
  -- Extensions [3]: other names (2.5.29.17) and whether it is an authority (2.5.29.19).
  for k = i + 6, #tbs do
    if tbs[k].tag == 0xA3 then
      local exts = children(d, tbs[k].a, tbs[k].b)[1]
      for _, ext in ipairs(exts and children(d, exts.a, exts.b) or {}) do
        local kv = children(d, ext.a, ext.b)
        local id = kv[1] and kv[1].tag == 6 and oid(d, kv[1].a, kv[1].b)
        local value = kv[#kv]
        if id == "2.5.29.17" and value.tag == 4 then
          local seq = children(d, value.a, value.b)[1]
          local names = {}
          for _, n in ipairs(seq and children(d, seq.a, seq.b) or {}) do
            if n.tag == 0x82 then names[#names + 1] = d:sub(n.a, n.b) end
          end
          c.names = names
        elseif id == "2.5.29.19" and value.tag == 4 then
          local seq = children(d, value.a, value.b)[1]
          local first = seq and children(d, seq.a, seq.b)[1]
          c.ca = first and first.tag == 1 and d:byte(first.a) ~= 0
        end
      end
    end
  end
  return c
end

function M.details(path, info)
  local rows, add = rows_maker()
  local data = jantar.read_bytes(path, 0, CHUNK)
  if not data then return rows end
  local der, count
  local kind = data:match("%-%-%-%-%-BEGIN ([%u ]+)%-%-%-%-%-")
  if kind then
    -- Certificates in the whole file (a bundle), up to 8 MB.
    count = 0
    local pos, carry = 0, ""
    while pos < 8 * 1048576 do
      local part = pos == 0 and data or jantar.read_bytes(path, pos, CHUNK)
      if not part or #part == 0 then break end
      local text = carry .. part
      count = count + select(2, text:gsub("%-%-%-%-%-BEGIN CERTIFICATE%-%-%-%-%-", ""))
      carry = text:sub(-26):gsub("^.*%-%-%-%-%-BEGIN CERTIFICATE%-%-%-%-%-", "")
      pos = pos + #part
      if #part < CHUNK then break end
    end
    if kind == "CERTIFICATE" or kind == "TRUSTED CERTIFICATE" then
      der = unbase64(data:match("%-%-%-%-%-BEGIN [%u ]+%-%-%-%-%-(.-)%-%-%-%-%-END") or "")
    elseif kind:find("ENCRYPTED PRIVATE KEY", 1, true) then add("kind", label("encrypted_key")) return rows
    elseif kind:find("PRIVATE KEY", 1, true) then
      local algo = kind:match("^(%u+) PRIVATE KEY")
      add("kind", label("private_key") .. (algo and (" (" .. algo .. ")") or ""))
      return rows
    elseif kind:find("PUBLIC KEY", 1, true) then add("kind", label("public_key")) return rows
    elseif kind:find("REQUEST", 1, true) then add("kind", label("request")) return rows
    else return rows end
  elseif data:byte(1) == 0x30 then
    der, count = data, 1
  else
    return rows
  end
  local ok, c = pcall(certificate, der)
  if not ok or not c then return rows end
  add("subject", c.subject)
  add("issuer", c.self and label("self_signed") or c.issuer)
  add("valid_from", c.from)
  if c.to then
    local left = c.until_s and (c.until_s - os.time()) // 86400
    local note = left and (left < 0 and label("expired") or string.format(label("days_left"), left))
    add("valid_to", c.to .. (note and (" (" .. note .. ")") or ""))
  end
  if c.names and #c.names > 0 then
    local text = table.concat(c.names, ", ", 1, math.min(#c.names, 5))
    if #c.names > 5 then text = text .. " … (" .. #c.names .. ")" end
    add("names", text)
  end
  add("key", c.key)
  if c.ca then add("ca", label("yes")) end
  if count and count > 1 then add("count", tostring(count)) end
  return rows
end

return M
