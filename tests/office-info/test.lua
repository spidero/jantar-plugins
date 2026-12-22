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

-- Small documents made for the test (Python's zipfile, deflated).
for _, f in ipairs({ "test.docx", "test.xlsx", "test.odt" }) do h.files_from("/d/" .. f, f) end
h.eq(rows_of(p, "/d/test.docx"), {
  ["Autor"] = "Anna Nowak",
  ["Ostatnio zapisał"] = "Jan Kowalski",
  ["Program"] = "Microsoft Office Word 16",
  ["Strony"] = "12",
  ["Słowa"] = "3456",
  ["Tytuł"] = "Raport roczny",
  ["Utworzono"] = "2024-03-01 09:30",
  ["Zmieniono"] = "2024-04-02 15:45",
}, "Word document: core.xml and app.xml")
h.eq(rows_of(p, "/d/test.xlsx"), {
  ["Arkusze"] = "3",
  ["Autor"] = "Anna Nowak",
  ["Ostatnio zapisał"] = "Jan Kowalski",
  ["Tytuł"] = "Budżet",
  ["Utworzono"] = "2024-03-01 09:30",
  ["Zmieniono"] = "2024-04-02 15:45",
}, "Excel workbook: sheets counted")
h.eq(rows_of(p, "/d/test.odt"), {
  ["Autor"] = "Ewa",
  ["Program"] = "LibreOffice 24.2.7.2",
  ["Strony"] = "3",
  ["Słowa"] = "777",
  ["Tytuł"] = "Notatki & plany",
  ["Utworzono"] = "2023-11-05 08:00",
  ["Zmieniono"] = "2023-12-24 18:00",
}, "OpenDocument text: meta.xml")
h.files["/d/x.doc"] = "\208\207\17\224\161\177\26\225" .. ("\0"):rep(504)
h.eq(rows_of(p, "/d/x.doc"), {}, "an old binary document: nothing")
