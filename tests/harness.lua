-- Runs a plugin's tests without Jantar: a fake `jantar` table answers from recorded data.
--
--   lua5.4 tests/harness.lua NAME
--
-- loads tests/NAME/test.lua, which gets the harness `h` as its argument:
--
--   h.files[path] = text          what jantar.read(path) returns (and read_bytes parts of)
--   h.files_from(path, file)      the same, from a file in tests/NAME/
--   h.commands[command] = {out, code}, h.urls[url] = body   for jantar.run, jantar.fetch
--   h.dirs[dir] = {names}         for jantar.list
--   h.data[name] = text           the plugin's data files (jantar.save, load, delete)
--   h.spawned                     the commands given to jantar.spawn, in order
--   h.service                     the command jantar.service runs now, or nil
--   h.service_ends(code)          it ends by itself
--   h.unpack_from(format, packed, plain)   jantar.unpack(<packed's bytes>, format) gives
--                                 plain's bytes (files in tests/NAME/, made with xz, zstd,
--                                 brotli); other data is "not recorded"
--   h.lang = "pl"                 for jantar.lang
--   local p = h.load(settings)    the plugin, after p.init(settings with plugin.toml's defaults)
--   h.tick(n)                     fires the timers due (n rounds, default 1)
--   h.eq(a, b, what), h.ok(v, what)
--   h.manifest()                  the text of its plugin.toml
--   h.board(p, place, width, height [, mask])   the cells of p.view for such a board, checked
--   h.count(cells, set)           how many of them are one of the bytes in `set`
--
-- The plugin runs with the same libraries the shell gives it (no io, os.execute,
-- require, load...), so a test also catches what the shell would refuse.

local name = assert(arg[1], "usage: lua5.4 tests/harness.lua NAME")
local root = arg[0]:match("^(.*)/tests/harness%.lua$") or "."
local h = { files = {}, commands = {}, urls = {}, dirs = {}, data = {}, lang = "en", logs = {}, spawned = {} }
local unpacked = {}
local timers = {}
local service_ended
local failures = 0

local function read_file(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("a")
  f:close()
  return s
end

function h.files_from(path, file)
  h.files[path] = read_file(root .. "/tests/" .. name .. "/" .. file)
end

function h.unpack_from(format, packed, plain)
  local dir = root .. "/tests/" .. name .. "/"
  unpacked[format .. "\0" .. read_file(dir .. packed)] = read_file(dir .. plain)
end

local function show(v)
  if type(v) ~= "table" then return string.format("%q", v) end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. show(v[k]) end
  return "{" .. table.concat(parts, ", ") .. "}"
end

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

function h.eq(got, want, what)
  if same(got, want) then
    print("ok    " .. what)
  else
    failures = failures + 1
    print("FAIL  " .. what .. "\n      got:  " .. show(got) .. "\n      want: " .. show(want))
  end
end

function h.ok(v, what)
  h.eq(not not v, true, what)
end

-- A board of cells as the shell gives and takes it: view(place, nil, board) must return
-- width * height bytes, each empty (".") or with a color. Returns the view's cells.
function h.board(p, place, width, height, mask)
  local v = p.view(place, nil, { width = width, height = height, mask = mask })
  local c = assert(v and v.cells, "no cells")
  assert(c.width == width and c.height == height and #c.data == width * height, "a board of another size")
  for byte in c.data:gmatch("[^.]") do assert(c.colors[byte], "no color for " .. byte) end
  for byte, color in pairs(c.colors) do
    assert(#byte == 1 and (color:match("^#%x%x%x%x%x%x$") or color:match("^#%x%x%x%x%x%x%x%x$")
      or color:match("^accent$") or color:match("^accent%x%x$")), "bad color " .. color)
  end
  return c
end

-- How many cells of a board are one of the bytes in the pattern `set`.
function h.count(cells, set)
  return select(2, cells.data:gsub("[" .. set .. "]", ""))
end

-- A small JSON reader for jantar.json (objects, arrays, strings, numbers, true/false/null).
local function json(text)
  local i = 1
  local value
  local function ws() i = text:find("[^ \t\r\n]", i) or #text + 1 end
  local function str()
    local out = {}
    i = i + 1
    while true do
      local c = text:sub(i, i)
      if c == "" then error("unterminated string") end
      if c == '"' then i = i + 1; return table.concat(out) end
      if c == "\\" then
        local e = text:sub(i + 1, i + 1)
        if e == "u" then
          out[#out + 1] = utf8.char(tonumber(text:sub(i + 2, i + 5), 16))
          i = i + 6
        else
          out[#out + 1] = ({ b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" })[e] or e
          i = i + 2
        end
      else
        out[#out + 1] = c
        i = i + 1
      end
    end
  end
  function value()
    ws()
    local c = text:sub(i, i)
    if c == "{" then
      local t = {}
      i = i + 1; ws()
      if text:sub(i, i) == "}" then i = i + 1; return t end
      repeat
        ws()
        local k = str()
        ws(); assert(text:sub(i, i) == ":", "':' expected"); i = i + 1
        t[k] = value()
        ws()
        c = text:sub(i, i); i = i + 1
      until c ~= ","
      assert(c == "}", "'}' expected")
      return t
    elseif c == "[" then
      local t = {}
      i = i + 1; ws()
      if text:sub(i, i) == "]" then i = i + 1; return t end
      repeat
        t[#t + 1] = value()
        ws()
        c = text:sub(i, i); i = i + 1
      until c ~= ","
      assert(c == "]", "']' expected")
      return t
    elseif c == '"' then
      return str()
    end
    for word, v in pairs({ ["true"] = true, ["false"] = false, ["null"] = json }) do
      if text:sub(i, i + #word - 1) == word then
        i = i + #word
        if v == json then return nil end
        return v
      end
    end
    local num = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", i)
    assert(num and #num > 0, "a value expected at " .. i)
    i = i + #num
    return tonumber(num)
  end
  local ok, v = pcall(value)
  if not ok then return nil, v end
  return v
end

local jantar = {
  read = function(path)
    local t = h.files[path]
    if t == nil then return nil, path .. ": No such file or directory" end
    return t:sub(1, 65536) -- as Jantar: at most 64 KiB
  end,
  read_bytes = function(path, offset, len)
    assert(math.type(offset) == "integer" and offset >= 0 and math.type(len) == "integer"
      and len >= 1 and len <= 65536, "read_bytes: an offset from 0 and a length from 1 to 65536")
    local t = h.files[path]
    if t == nil then return nil, path .. ": No such file or directory" end
    return t:sub(offset + 1, offset + len)
  end,
  unpack = function(data, format, limit)
    assert(type(data) == "string" and (format == "xz" or format == "zstd" or format == "brotli"),
      "jantar.unpack(data, \"xz\"|\"zstd\"|\"brotli\" [, limit])")
    local plain = unpacked[format .. "\0" .. data]
    if not plain then return nil, "unpack: not recorded" end
    limit = math.min(limit or 1048576, 4194304)
    return plain:sub(1, limit)
  end,
  timer = function(seconds, fn)
    assert(type(seconds) == "number" and type(fn) == "function", "jantar.timer(seconds, fn)")
    timers[#timers + 1] = fn
  end,
  run = function(command, fn)
    local r = h.commands[command]
    assert(r, "no recorded output for command: " .. command)
    timers[#timers + 1] = function() fn(r[1], r[2] or 0) end
  end,
  fetch = function(url, fn)
    assert(url:match("^https://"), "jantar.fetch: only https:// addresses")
    local body = h.urls[url]
    timers[#timers + 1] = function()
      if body then fn(body) else fn(nil, "HTTP 404") end
    end
  end,
  spawn = function(command)
    assert(type(command) == "string", "jantar.spawn(command)")
    h.spawned[#h.spawned + 1] = command
    return true
  end,
  service = function(command, fn)
    assert(type(command) == "string" and type(fn) == "function", "jantar.service(command, fn)")
    if h.service then return false end
    h.service, service_ended = command, fn
    return true
  end,
  service_stop = function()
    local was = h.service ~= nil
    h.service, service_ended = nil, nil
    return was
  end,
  list = function(dir)
    local names = h.dirs[dir]
    if not names then return nil, dir .. ": No such file or directory" end
    return names
  end,
  save = function(file, text)
    assert(type(file) == "string" and type(text) == "string", "jantar.save(name, text)")
    assert(file:match("^[%w_-][%w._-]*$") and #file <= 64, "jantar.save: bad file name " .. file)
    assert(#text <= 64 * 1024, "jantar.save: larger than 64 KiB")
    h.data[file] = text
    return true
  end,
  load = function(file)
    assert(file:match("^[%w_-][%w._-]*$") and #file <= 64, "jantar.load: bad file name " .. file)
    return h.data[file]
  end,
  delete = function(file)
    assert(file:match("^[%w_-][%w._-]*$") and #file <= 64, "jantar.delete: bad file name " .. file)
    local had = h.data[file] ~= nil
    h.data[file] = nil
    return had
  end,
  json = json,
  lang = function() return h.lang end,
  log = function(...) h.logs[#h.logs + 1] = table.concat({ ... }, " ") end,
}

-- The text of the plugin's plugin.toml.
function h.manifest()
  return read_file(root .. "/plugins/" .. name .. "/plugin.toml")
end

-- The settings' defaults from plugin.toml (only the simple `default = ...` lines).
local function defaults()
  local toml = read_file(root .. "/plugins/" .. name .. "/plugin.toml")
  local d, key = {}, nil
  for line in toml:gmatch("[^\n]+") do
    local k = line:match('^key%s*=%s*"([^"]+)"')
    if k then key = k end
    local v = line:match("^default%s*=%s*(.-)%s*$")
    if key and v then
      if v == "true" or v == "false" then
        d[key] = v == "true"
      elseif v:match('^".*"$') then
        d[key] = v:sub(2, -2)
      else
        d[key] = tonumber(v)
      end
      key = nil
    end
  end
  return d
end

local plugin
function h.load(settings)
  local env = {
    jantar = jantar,
    print = function(...) jantar.log(...) end,
    string = string, table = table, math = math, utf8 = utf8,
    os = { date = os.date, time = os.time, clock = os.clock, difftime = os.difftime },
    assert = assert, error = error, ipairs = ipairs, pairs = pairs, next = next,
    pcall = pcall, xpcall = xpcall, select = select, tonumber = tonumber,
    tostring = tostring, type = type, rawequal = rawequal, rawget = rawget,
    rawset = rawset, rawlen = rawlen, setmetatable = setmetatable,
    getmetatable = getmetatable, unpack = table.unpack,
  }
  local path = root .. "/plugins/" .. name .. "/plugin.lua"
  local chunk = assert(load(read_file(path), "@" .. path, "t", env))
  timers = {}
  h.service, service_ended = nil, nil
  plugin = chunk()
  local cfg = defaults()
  for k, v in pairs(settings or {}) do cfg[k] = v end
  if plugin.init then plugin.init(cfg) end
  return plugin
end

function h.service_ends(code)
  local fn = assert(service_ended, "no service runs")
  h.service, service_ended = nil, nil
  fn(code)
end

function h.tick(n)
  for _ = 1, n or 1 do
    local due = timers
    timers = {}
    for _, fn in ipairs(due) do fn() end
  end
end

local test = assert(loadfile(root .. "/tests/" .. name .. "/test.lua"))
test(h)
if failures > 0 then
  print(name .. ": " .. failures .. " failed")
  os.exit(1)
end
print(name .. ": all passed")
