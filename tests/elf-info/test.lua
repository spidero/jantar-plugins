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

-- Built with gcc -Os -s: a program needing libtest.so.1, and that library.
h.files_from("/e/hello", "hello")
h.files_from("/e/libtest.so.1", "libtest.so.1")
h.eq(rows_of(p, "/e/hello"), {
  ["Biblioteki"] = "libtest.so.1, libc.so.6",
  ["Procesor"] = "x86-64, 64 bity",
  ["Program ładujący"] = "/lib64/ld-linux-x86-64.so.2",
  ["Rodzaj"] = "program",
  ["Symbole"] = "usunięte",
}, "a program")
h.eq(rows_of(p, "/e/libtest.so.1"), {
  ["Nazwa biblioteki"] = "libtest.so.1",
  ["Procesor"] = "x86-64, 64 bity",
  ["Rodzaj"] = "biblioteka współdzielona",
  ["Symbole"] = "usunięte",
}, "a library with a soname")
