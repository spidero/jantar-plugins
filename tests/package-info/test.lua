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

h.files_from("/p/hello-test_2.10-3_amd64.deb", "hello-test_2.10-3_amd64.deb")
h.files["/var/lib/dpkg/status"] = "Package: other\nStatus: install ok installed\nVersion: 1\n\nPackage: hello-test\nStatus: install ok installed\nArchitecture: amd64\nVersion: 2.10-2\nDescription: example package\n\n"
h.eq(rows_of(p, "/p/hello-test_2.10-3_amd64.deb"), {
  ["Architektura"] = "amd64",
  ["Format"] = "Debian (DEB)",
  ["Opiekun"] = "Test",
  ["Opis"] = "example package",
  ["Paczka"] = "hello-test",
  ["Po instalacji"] = "280 KB",
  ["Sekcja"] = "devel",
  ["Wersja"] = "2.10-3",
  ["Zainstalowana"] = "2.10-2",
  ["Zależności"] = "libc6",
}, "deb: control from control.tar.gz, the installed version")
