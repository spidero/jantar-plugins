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

-- A repository of one commit (made at noon UTC, so the date is the same anywhere).
h.files_from("/r/.git/HEAD", "HEAD")
h.files_from("/r/.git/config", "config")
h.files_from("/r/.git/refs/heads/main", "main")
h.files_from("/r/.git/objects/a3/f28c855bf9b345e65633377464de76e2955a0c", "commit")
h.files["/r/src/a.c"] = "int x;\n"
h.eq(rows_of(p, "/r/src/a.c"), {
  ["Gałąź"] = "main",
  ["Ostatni commit"] = "a3f28c85 Pierwszy commit: zażółć gęślą jaźń (Ewa Test, 2024-05-01)",
  ["Repozytorium"] = "r",
  ["Sklonowane z"] = "example.org/team/project",
}, "a file two levels down")
h.files["/elsewhere/b.txt"] = "x"
h.eq(rows_of(p, "/elsewhere/b.txt"), {}, "outside a repository: nothing")

-- The file's state, asked of git after the answer (`more`, Jantar 0.15).
local function state(out, code)
  local cmd = "command -v git >/dev/null || exit 127; git --no-optional-locks -C '/r' status --porcelain=v1 --ignored -- '/r/src/a.c' 2>/dev/null"
  h.commands[cmd] = { out, code }
  local later = {}
  p.details("/r/src/a.c", { name = "a.c", size = 7, mtime = 1 }, function(lines)
    for _, l in ipairs(lines) do later[l[1]] = l[2] end
  end)
  h.tick()
  return later
end
h.eq(state("", 0), { ["Stan"] = "bez zmian" }, "state: unchanged")
h.eq(state(" M src/a.c\n", 0), { ["Stan"] = "zmieniony, niedodany" }, "state: changed")
h.eq(state("M  src/a.c\n", 0), { ["Stan"] = "zmieniony, dodany do commita" }, "state: staged")
h.eq(state("MM src/a.c\n", 0), { ["Stan"] = "zmieniony, częściowo dodany" }, "state: partly staged")
h.eq(state("A  src/a.c\n", 0), { ["Stan"] = "nowy, dodany do commita" }, "state: added")
h.eq(state("?? src/a.c\n", 0), { ["Stan"] = "nieśledzony" }, "state: not tracked")
h.eq(state("!! src/a.c\n", 0), { ["Stan"] = "ignorowany" }, "state: ignored")
h.eq(state("UU src/a.c\n", 0), { ["Stan"] = "konflikt" }, "state: conflict")
h.eq(state("", 127), {}, "no git: no state")
