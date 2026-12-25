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

-- control.tar.xz and control.tar.zst (dpkg-deb -Zxz, -Zzstd), unpacked by amber.
h.unpack_from("xz", "control.tar.xz", "control-xz.tar")
h.unpack_from("zstd", "control.tar.zst", "control-zst.tar")
for _, kind in ipairs({ { "xz", "xz" }, { "zst", "zstd" } }) do
  local path = "/p/hello-" .. kind[1] .. "_1.0-1_all.deb"
  h.files_from(path, "hello-" .. kind[1] .. "_1.0-1_all.deb")
  h.eq(rows_of(p, path), {
    ["Architektura"] = "all",
    ["Format"] = "Debian (DEB)",
    ["Opiekun"] = "Test",
    ["Opis"] = "packed with " .. kind[2],
    ["Paczka"] = "hello-" .. kind[1],
    ["Po instalacji"] = "12 KB",
    ["Sekcja"] = "misc",
    ["Strona"] = "https://example.org/hello",
    ["Wersja"] = "1.0-1",
    ["Zainstalowana"] = "nie",
  }, "deb: control from control.tar." .. kind[1])
end
