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

for _, f in ipairs({ "test.zip", "test.tar", "test.tar.gz", "notes.txt.gz" }) do h.files_from("/a/" .. f, f) end
h.eq(rows_of(p, "/a/test.zip"), {
  ["Format"] = "ZIP",
  ["Katalogi"] = "1",
  ["Pliki"] = "2",
  ["Po rozpakowaniu"] = "6,1 KB",
  ["Spakowane do"] = "1 %",
}, "ZIP: files, folders, sizes")
h.eq(rows_of(p, "/a/test.tar"), {
  ["Format"] = "tar",
  ["Katalogi"] = "1",
  ["Pliki"] = "2",
  ["Po rozpakowaniu"] = "6,1 KB",
}, "tar: its headers walked")
h.eq(rows_of(p, "/a/test.tar.gz"), {
  ["Format"] = "tar + gzip",
  ["Po rozpakowaniu"] = "10 KB",
  ["Spakowane do"] = "2 %",
  ["W środku"] = "test.tar",
}, "tar.gz")
h.eq(rows_of(p, "/a/notes.txt.gz"), {
  ["Format"] = "gzip",
  ["Po rozpakowaniu"] = "9,8 KB",
  ["Spakowane do"] = "1 %",
  ["W środku"] = "notes.txt",
}, "gzip of one file: its name and size")
h.files["/a/x.7z"] = "7z\188\175\39\28\0\4" .. ("\0"):rep(100)
h.eq(rows_of(p, "/a/x.7z"), {
  ["Format"] = "7z 0.4",
}, "7z: the format only")
