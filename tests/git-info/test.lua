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
