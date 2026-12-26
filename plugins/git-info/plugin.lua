-- Git in amber's sidebar: for a file inside a Git repository, the repository, the
-- branch, where it was cloned from and the branch's last commit (its message when the
-- commit is not packed), read from the .git folder. Whether the file itself is changed
-- is asked of git a moment later (`git status`, when git is installed; Jantar 0.15).

local M = {}

local LABELS = {
  repository = { en = "Repository", pl = "Repozytorium", de = "Repository", es = "Repositorio", lt = "Saugykla", lv = "Repozitorijs", et = "Hoidla", nb = "Depot", fr = "Dépôt" },
  branch = { en = "Branch", pl = "Gałąź", de = "Zweig", es = "Rama", lt = "Šaka", lv = "Zars", et = "Haru", nb = "Gren", fr = "Branche" },
  detached = { en = "none (commit %s)", pl = "brak (commit %s)", de = "keiner (Commit %s)", es = "ninguna (commit %s)", lt = "nėra (commit %s)", lv = "nav (commit %s)", et = "puudub (commit %s)", nb = "ingen (commit %s)", fr = "aucune (commit %s)" },
  remote = { en = "Cloned from", pl = "Sklonowane z", de = "Geklont von", es = "Clonado de", lt = "Klonuota iš", lv = "Klonēts no", et = "Kloonitud", nb = "Klonet fra", fr = "Cloné depuis" },
  state = { en = "State", pl = "Stan", de = "Zustand", es = "Estado", lt = "Būsena", lv = "Stāvoklis", et = "Olek", nb = "Tilstand", fr = "État" },
  unchanged = { en = "unchanged", pl = "bez zmian", de = "unverändert", es = "sin cambios", lt = "nepakeistas", lv = "nemainīts", et = "muutmata", nb = "uendret", fr = "inchangé" },
  changed = { en = "changed, not staged", pl = "zmieniony, niedodany", de = "geändert, nicht vorgemerkt", es = "modificado, sin preparar", lt = "pakeistas, neįtrauktas", lv = "mainīts, nav pievienots", et = "muudetud, lisamata", nb = "endret, ikke lagt til", fr = "modifié, non indexé" },
  staged = { en = "changed, staged for commit", pl = "zmieniony, dodany do commita", de = "geändert, vorgemerkt", es = "modificado, preparado", lt = "pakeistas, įtrauktas", lv = "mainīts, pievienots", et = "muudetud, lisatud", nb = "endret, lagt til", fr = "modifié, indexé" },
  partly = { en = "changed, partly staged", pl = "zmieniony, częściowo dodany", de = "geändert, teilweise vorgemerkt", es = "modificado, preparado en parte", lt = "pakeistas, iš dalies įtrauktas", lv = "mainīts, daļēji pievienots", et = "muudetud, osaliselt lisatud", nb = "endret, delvis lagt til", fr = "modifié, partiellement indexé" },
  added = { en = "new, staged for commit", pl = "nowy, dodany do commita", de = "neu, vorgemerkt", es = "nuevo, preparado", lt = "naujas, įtrauktas", lv = "jauns, pievienots", et = "uus, lisatud", nb = "ny, lagt til", fr = "nouveau, indexé" },
  untracked = { en = "not tracked", pl = "nieśledzony", de = "nicht verfolgt", es = "sin seguimiento", lt = "nesekamas", lv = "neizsekots", et = "jälgimata", nb = "ikke sporet", fr = "non suivi" },
  ignored = { en = "ignored", pl = "ignorowany", de = "ignoriert", es = "ignorado", lt = "ignoruojamas", lv = "ignorēts", et = "ignoreeritud", nb = "ignorert", fr = "ignoré" },
  conflict = { en = "conflict", pl = "konflikt", de = "Konflikt", es = "conflicto", lt = "konfliktas", lv = "konflikts", et = "konflikt", nb = "konflikt", fr = "conflit" },
  last_commit = { en = "Last commit", pl = "Ostatni commit", de = "Letzter Commit", es = "Último commit", lt = "Paskutinis commit", lv = "Pēdējais commit", et = "Viimane commit", nb = "Siste commit", fr = "Dernier commit" },
}

local CHUNK = 65536

local function label(key)
  local l = LABELS[key]
  return l[jantar.lang()] or l.en
end

-- A decimal number in the interface language's way (a comma but in English).
local function decimal(x, places)
  local s = string.format("%." .. places .. "f", x)
  if places > 0 then s = s:gsub("0+$", ""):gsub("%.$", "") end
  if jantar.lang() ~= "en" then s = s:gsub("%.", ",") end
  return s
end

-- 1234567 → "1,2 MB"
local function bytes_text(n)
  local units = { "B", "KB", "MB", "GB", "TB" }
  local i = 1
  while n >= 1024 and i < #units do n, i = n / 1024, i + 1 end
  if i == 1 then return string.format("%d B", n) end
  return decimal(n, n < 10 and 1 or 0) .. " " .. units[i]
end

local function trim(s)
  if not s then return nil end
  s = s:gsub("%z.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

local function latin1(s)
  return (s:gsub("[\128-\255]", function(c) return utf8.char(c:byte()) end))
end

local function utf8_or_latin1(s)
  if utf8.len(s) then return s end
  return latin1(s)
end

-- Bytes of the file at `path` from `at` (0-based), `len` of them (at most CHUNK), read a
-- window at a time.
local function reader(path)
  local buf, base = "", 0
  return function(at, len)
    if at < 0 or len < 1 or len > CHUNK then return nil end
    if at < base or at + len > base + #buf then
      local part = jantar.read_bytes(path, at, CHUNK)
      if not part or #part < len then return nil end
      buf, base = part, at
    end
    return buf:sub(at - base + 1, at - base + len)
  end
end

local function rows_maker()
  local rows = {}
  return rows, function(key, value)
    if value and value ~= "" then rows[#rows + 1] = { label(key), value } end
  end
end

-- Raw DEFLATE (RFC 1951), enough for the small files inside documents and packages: the
-- bytes, or nil and why. At most `limit` bytes come out.
local LEN_BASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEN_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
  4097, 6145, 8193, 12289, 16385, 24577 }
local DIST_EXTRA = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

local function inflate(data, limit)
  limit = limit or 1048576
  local pos, buf, nbits = 1, 0, 0
  local out, n = {}, 0
  local function bits(k)
    while nbits < k do
      local b = data:byte(pos)
      if not b then error("cut") end
      pos, buf, nbits = pos + 1, buf | (b << nbits), nbits + 8
    end
    local v = buf & ((1 << k) - 1)
    buf, nbits = buf >> k, nbits - k
    return v
  end
  -- A Huffman code from code lengths: counts per length and symbols in code order.
  local function huffman(lengths, count)
    local counts, offs, syms = {}, {}, {}
    for i = 0, 15 do counts[i] = 0 end
    for s = 0, count - 1 do counts[lengths[s] or 0] = counts[lengths[s] or 0] + 1 end
    counts[0] = 0
    offs[1] = 0
    for i = 1, 14 do offs[i + 1] = offs[i] + counts[i] end
    for s = 0, count - 1 do
      local l = lengths[s] or 0
      if l > 0 then syms[offs[l]] = s offs[l] = offs[l] + 1 end
    end
    return { counts = counts, syms = syms }
  end
  local function decode(h)
    local code, first, index = 0, 0, 0
    for len = 1, 15 do
      code = code | bits(1)
      local c = h.counts[len]
      if code - c < first then return h.syms[index + code - first] end
      index, first = index + c, (first + c) << 1
      code = code << 1
    end
    error("bad code")
  end
  local fixed_lit, fixed_dist
  local ok, err = pcall(function()
    repeat
      local last, kind = bits(1), bits(2)
      if kind == 0 then
        buf, nbits = 0, 0
        local len = data:byte(pos) | (data:byte(pos + 1) << 8)
        pos = pos + 4
        for i = 0, len - 1 do n = n + 1 out[n] = data:byte(pos + i) end
        pos = pos + len
      else
        local lit, dist
        if kind == 1 then
          if not fixed_lit then
            local l = {}
            for s = 0, 143 do l[s] = 8 end
            for s = 144, 255 do l[s] = 9 end
            for s = 256, 279 do l[s] = 7 end
            for s = 280, 287 do l[s] = 8 end
            fixed_lit = huffman(l, 288)
            local d = {}
            for s = 0, 29 do d[s] = 5 end
            fixed_dist = huffman(d, 30)
          end
          lit, dist = fixed_lit, fixed_dist
        elseif kind == 2 then
          local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
          local cl = {}
          for i = 1, ncode do cl[ORDER[i]] = bits(3) end
          local ch = huffman(cl, 19)
          local lengths, i = {}, 0
          while i < nlen + ndist do
            local s = decode(ch)
            if s < 16 then lengths[i] = s i = i + 1
            else
              local rep, v = 0, 0
              if s == 16 then rep, v = 3 + bits(2), lengths[i - 1]
              elseif s == 17 then rep = 3 + bits(3)
              else rep = 11 + bits(7) end
              for _ = 1, rep do lengths[i] = v i = i + 1 end
            end
          end
          local ll, dl = {}, {}
          for s = 0, nlen - 1 do ll[s] = lengths[s] end
          for s = 0, ndist - 1 do dl[s] = lengths[nlen + s] end
          lit, dist = huffman(ll, nlen), huffman(dl, ndist)
        else
          error("bad block")
        end
        while true do
          local s = decode(lit)
          if s < 256 then
            n = n + 1 out[n] = s
          elseif s == 256 then
            break
          else
            local len = LEN_BASE[s - 256] + bits(LEN_EXTRA[s - 256])
            local ds = decode(dist)
            local d = DIST_BASE[ds + 1] + bits(DIST_EXTRA[ds + 1])
            for _ = 1, len do n = n + 1 out[n] = out[n - d] end
          end
          if n > limit then error("too long") end
        end
      end
    until last == 1 or n > limit
  end)
  if not ok and n == 0 then return nil, err end
  local parts = {}
  for i = 1, n, 4096 do parts[#parts + 1] = string.char(table.unpack(out, i, math.min(i + 4095, n))) end
  return table.concat(parts)
end

-- The repository found for a folder (its .git folder and work tree), kept.
local repos, repo_count = {}, 0

local function read(path, len)
  local s = jantar.read_bytes(path, 0, len or 4096)
  return s
end

local function find_repo(dir)
  local walked = {}
  local d = dir
  for _ = 1, 64 do
    if repos[d] ~= nil then
      for _, w in ipairs(walked) do repos[w] = repos[d] end
      return repos[d] or nil
    end
    walked[#walked + 1] = d
    local head = read(d .. "/.git/HEAD", 256)
    local git = d .. "/.git"
    if not head then
      -- A worktree or submodule: .git is a file naming the folder.
      local link = read(d .. "/.git", 512)
      local to = link and link:match("^gitdir:%s*(%S+)")
      if to then
        git = to:sub(1, 1) == "/" and to or (d .. "/" .. to)
        head = read(git .. "/HEAD", 256)
      end
    end
    if head then
      local r = { git = git, top = d, head = head }
      if repo_count > 256 then repos, repo_count = {}, 0 end
      for _, w in ipairs(walked) do repos[w] = r repo_count = repo_count + 1 end
      return r
    end
    if d == "/" or d == "" then break end
    d = d:match("^(.*)/[^/]*$")
    if d == "" then d = "/" end
  end
  for _, w in ipairs(walked) do repos[w] = false end
  return nil
end

-- The commit `ref` points at: the refs file, else packed-refs.
local function ref_hash(git, ref)
  local s = read(git .. "/" .. ref, 128)
  if s then return s:match("^(%x+)") end
  local common = read(git .. "/commondir", 256)
  if common then
    local c = common:match("^(%S+)")
    local base = c:sub(1, 1) == "/" and c or (git .. "/" .. c)
    s = read(base .. "/" .. ref, 128)
    if s then return s:match("^(%x+)") end
    git = base
  end
  local pos = 0
  while pos < 4 * 1048576 do
    local part = jantar.read_bytes(git .. "/packed-refs", pos, CHUNK)
    if not part or #part == 0 then return nil end
    local h = part:match("\n?(%x+) " .. ref:gsub("%p", "%%%0") .. "\n")
    if h then return h end
    pos = pos + #part
    if #part < CHUNK then return nil end
  end
  return nil
end

-- A loose commit object: (subject, author, time).
local function commit_of(git, hash)
  local data = jantar.read_bytes(git .. "/objects/" .. hash:sub(1, 2) .. "/" .. hash:sub(3), 0, CHUNK)
  if not data and read(git .. "/commondir", 256) then
    local c = read(git .. "/commondir", 256):match("^(%S+)")
    local base = c:sub(1, 1) == "/" and c or (git .. "/" .. c)
    data = jantar.read_bytes(base .. "/objects/" .. hash:sub(1, 2) .. "/" .. hash:sub(3), 0, CHUNK)
  end
  if not data or #data < 3 then return nil end
  local body = inflate(data:sub(3), 65536)
  if not body or body:sub(1, 7) ~= "commit " then return nil end
  local author, when = body:match("\nauthor ([^<\n]-)%s*<[^>]*>%s+(%d+)")
  local subject = body:match("\n\n([^\n]+)")
  return subject, author, tonumber(when)
end

-- A word for sh: in single quotes.
local function quoted(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- The file's state from `git status --porcelain` (its "XY path" line; none: unchanged).
local function state_of(out)
  local xy = out:match("^(..) ")
  if not xy then return "unchanged" end
  local x, y = xy:sub(1, 1), xy:sub(2, 2)
  if xy == "??" then return "untracked" end
  if xy == "!!" then return "ignored" end
  if x == "U" or y == "U" or xy == "AA" or xy == "DD" then return "conflict" end
  if y == " " then return x == "A" and "added" or "staged" end
  return x == " " and "changed" or "partly"
end

function M.details(path, info, more)
  local rows, add = rows_maker()
  local dir = path:match("^(.*)/[^/]*$")
  if not dir or dir == "" then return rows end
  if dir:find("/%.git$") or dir:find("/%.git/") then return rows end
  local r = find_repo(dir)
  if not r then return rows end
  local name = r.top:match("([^/]+)$") or r.top
  add("repository", name)
  local ref = r.head:match("^ref:%s*(%S+)")
  local hash
  if ref then
    add("branch", (ref:gsub("^refs/heads/", "")))
    hash = ref_hash(r.git, ref)
  else
    hash = r.head:match("^(%x+)")
    if hash then add("branch", string.format(label("detached"), hash:sub(1, 8))) end
  end
  local config = read(r.git .. "/config", CHUNK)
  if not config then
    local common = read(r.git .. "/commondir", 256)
    if common then
      local c = common:match("^(%S+)")
      config = read((c:sub(1, 1) == "/" and c or (r.git .. "/" .. c)) .. "/config", CHUNK)
    end
  end
  local url = config and config:match('%[remote "origin"%][^%[]-url%s*=%s*(%S+)')
  if url then
    -- Leave out any password and the usual prefixes.
    url = url:gsub("//[^/@]+@", "//"):gsub("^https?://", ""):gsub("^ssh://", ""):gsub("%.git$", "")
    add("remote", url)
  end
  if hash then
    local subject, author, when = commit_of(r.git, hash)
    local text = hash:sub(1, 8)
    if subject then
      if (utf8.len(subject) or #subject) > 60 then subject = subject:sub(1, (utf8.offset(subject, 58) or 59) - 1) .. "…" end
      text = text .. " " .. subject
      local extra = {}
      if author then extra[#extra + 1] = author end
      if when then extra[#extra + 1] = os.date("%Y-%m-%d", when) end
      if #extra > 0 then text = text .. " (" .. table.concat(extra, ", ") .. ")" end
    end
    add("last_commit", text)
  end
  -- Older Jantar has no `more`: the state is left out.
  if more then
    -- No optional locks: asking never writes the repository's index.
    local command = "command -v git >/dev/null || exit 127; git --no-optional-locks -C " .. quoted(r.top)
      .. " status --porcelain=v1 --ignored -- " .. quoted(path) .. " 2>/dev/null"
    jantar.run(command, function(out, code)
      if code == 0 then more({ { label("state"), label(state_of(out or "")) } }) end
    end)
  end
  return rows
end

return M
