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

h.files["/t/a.txt"] = "Zażółć gęślą jaźń\nsecond line here\n"
h.eq(rows_of(p, "/t/a.txt"), {
  ["Kodowanie"] = "UTF-8",
  ["Końce linii"] = "Unix (LF)",
  ["Linie"] = "2",
  ["Najdłuższa linia"] = "17 znaków",
  ["Słowa"] = "6",
  ["Znaki"] = "35",
}, "UTF-8 text")
h.files["/t/b.txt"] = "one\r\ntwo three\r\nfour"
h.eq(rows_of(p, "/t/b.txt"), {
  ["Kodowanie"] = "ASCII",
  ["Końce linii"] = "Windows (CRLF), bez znaku nowej linii na końcu",
  ["Linie"] = "3",
  ["Najdłuższa linia"] = "9 znaków",
  ["Słowa"] = "4",
  ["Znaki"] = "20",
}, "Windows line endings, no newline at the end")
h.files["/t/c.txt"] = "\239\187\191abc\n"
h.eq(rows_of(p, "/t/c.txt"), {
  ["Kodowanie"] = "UTF-8 (BOM)",
  ["Końce linii"] = "Unix (LF)",
  ["Linie"] = "1",
  ["Słowa"] = "1",
  ["Znaki"] = "5",
}, "UTF-8 with a BOM")
h.files["/t/d.bin"] = "abc\0def"
h.eq(rows_of(p, "/t/d.bin"), {}, "NUL bytes: not text")
