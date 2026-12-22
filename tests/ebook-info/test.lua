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

h.files_from("/b/test.epub", "test.epub")
h.eq(rows_of(p, "/b/test.epub"), {
  ["Autor"] = "Adam Mickiewicz",
  ["Format"] = "EPUB 3.0",
  ["ISBN"] = "9788373271234",
  ["Język"] = "pl",
  ["Temat"] = "Epopeja",
  ["Tytuł"] = "Pan Tadeusz",
  ["Wydano"] = "1834-06-28",
  ["Wydawca"] = "Wolne Lektury",
}, "EPUB 3: the package's metadata")
h.files["/b/broken.epub"] = "PK\3\4 not really"
h.eq(rows_of(p, "/b/broken.epub"), {}, "a broken file: nothing")
