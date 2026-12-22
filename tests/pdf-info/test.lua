local h = ...

local function rows_of(p, path, data)
  h.files[path] = data
  local out = {}
  for _, r in ipairs(p.details(path, { name = path:match("[^/]*$"), size = #data, mtime = 1 }) or {}) do
    out[r[1]] = r[2]
  end
  return out
end

-- A PDF built here: objects, a cross-reference table with their places, the trailer.
local function pdf(version, objects, trailer)
  local s = "%PDF-" .. version .. "\n%\226\227\207\211\n"
  local places = {}
  for i, o in ipairs(objects) do
    places[i] = #s
    s = s .. i .. " 0 obj\n" .. o .. "\nendobj\n"
  end
  local xref = #s
  s = s .. "xref\n0 " .. (#objects + 1) .. "\n0000000000 65535 f \n"
  for i = 1, #objects do s = s .. string.format("%010d 00000 n \n", places[i]) end
  return s .. "trailer\n<< /Size " .. (#objects + 1) .. " " .. trailer .. " >>\nstartxref\n" .. xref .. "\n%%EOF\n"
end

h.lang = "pl"
local p = h.load()

local doc = pdf("1.7", {
  "<< /Type /Catalog /Pages 2 0 R >>",
  "<< /Type /Pages /Kids [3 0 R] /Count 12 /MediaBox [0 0 595.28 841.89] >>",
  "<< /Type /Page /Parent 2 0 R >>",
  "<< /Title (Raport \\(roczny\\) 2024) /Author <FEFF017B00F301420077> /Subject (Finanse)"
    .. " /CreationDate (D:20240501123015+02'00') /ModDate (D:20240602080000Z)"
    .. " /Creator (Writer) /Producer (LibreOffice 7.6) >>",
}, "/Root 1 0 R /Info 4 0 R")
h.eq(rows_of(p, "/a.pdf", doc), {
  ["Tytuł"] = "Raport (roczny) 2024", ["Autor"] = "Żółw", ["Temat"] = "Finanse", ["Strony"] = "12",
  ["Rozmiar strony"] = "A4, pionowo (210 × 297 mm)", ["Utworzono"] = "2024-05-01 12:30",
  ["Zmieniono"] = "2024-06-02 08:00", ["Program"] = "Writer", ["PDF z"] = "LibreOffice 7.6",
  ["Wersja"] = "PDF 1.7",
}, "the information dictionary through the cross-reference table, a UTF-16 author")

-- Letter, landscape, and the count from the linearization dictionary.
local lin = pdf("1.4", {
  "<< /Linearized 1 /L 1000 /N 3 >>",
  "<< /Type /Catalog >>",
  "<< /Type /Page /MediaBox [0 0 792 612] >>",
}, "/Root 2 0 R")
h.eq(rows_of(p, "/b.pdf", lin), {
  ["Strony"] = "3", ["Rozmiar strony"] = "Letter, poziomo (279 × 216 mm)",
  ["Wersja"] = "PDF 1.4, do szybkiego wyświetlania w sieci",
}, "linearized, US Letter landscape")

-- Encrypted: its strings are not read.
local enc = pdf("1.6", {
  "<< /Type /Catalog /Pages 2 0 R >>",
  "<< /Type /Pages /Count 1 >>",
  "<< /Title (zaszyfrowane bajty) >>",
}, "/Root 1 0 R /Info 3 0 R /Encrypt 9 0 R")
h.eq(rows_of(p, "/c.pdf", enc), { ["Strony"] = "1", ["Wersja"] = "PDF 1.6", ["Zaszyfrowany"] = "tak" },
  "encrypted: no title")

h.eq(rows_of(p, "/d.pdf", "not a PDF"), {}, "not a PDF: nothing")
