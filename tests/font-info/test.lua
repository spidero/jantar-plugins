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

-- A font of three glyphs made with fontTools, and the same font as WOFF.
h.files_from("/f/test.ttf", "test.ttf")
h.files_from("/f/test.woff", "test.woff")
local ttf = rows_of(p, "/f/test.ttf")
h.eq(ttf, {
  ["Format"] = "TrueType",
  ["Glify"] = "3",
  ["Grubość"] = "700 (Bold)",
  ["Licencja"] = "SIL Open Font License",
  ["Projektant"] = "Jantar Test",
  ["Rodzina"] = "Bursztyn Sans",
  ["Styl"] = "Bold",
  ["Wersja"] = "1.002",
}, "TrueType")
h.eq(rows_of(p, "/f/test.woff"), {
  ["Format"] = "WOFF, TrueType",
  ["Glify"] = "3",
  ["Grubość"] = "700 (Bold)",
  ["Licencja"] = "SIL Open Font License",
  ["Projektant"] = "Jantar Test",
  ["Rodzina"] = "Bursztyn Sans",
  ["Styl"] = "Bold",
  ["Wersja"] = "1.002",
}, "WOFF: tables inflated")

-- The same font as WOFF2 (fontTools): its brotli stream unpacked by amber.
h.files_from("/f/test.woff2", "test.woff2")
h.unpack_from("brotli", "test.woff2.br", "test.woff2.tables")
h.eq(rows_of(p, "/f/test.woff2"), {
  ["Format"] = "WOFF2, TrueType",
  ["Glify"] = "3",
  ["Grubość"] = "700 (Bold)",
  ["Licencja"] = "SIL Open Font License",
  ["Projektant"] = "Jantar Test",
  ["Rodzina"] = "Bursztyn Sans",
  ["Styl"] = "Bold",
  ["Wersja"] = "1.002",
}, "WOFF2: tables unpacked")
