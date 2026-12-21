-- Markdown in amber's viewer (F3): headings, paragraphs joined and wrapped, lists with
-- bullets, quotes, code blocks and tables in a fixed-width font; emphasis marks and link
-- targets are left out. Tab in the viewer shows the file as it is.

local M = {}

-- Read this much of a file at most.
local LIMIT = 512 * 1024
local CHUNK = 65536

local function read_all(path, size)
  if size <= CHUNK then return jantar.read(path) end
  local parts, at = {}, 0
  while at < math.min(size, LIMIT) do
    local part = jantar.read_bytes(path, at, CHUNK)
    if not part or part == "" then break end
    parts[#parts + 1] = part
    at = at + #part
  end
  return table.concat(parts), size > LIMIT
end

-- Inline marks: `code`, **strong**, *emphasis*, links and pictures, escapes.
local function inline(s)
  local codes = {}
  -- Code spans first, kept as they are.
  s = s:gsub("(`+)(.-)%1", function(_, c)
    codes[#codes + 1] = c
    return "\1" .. #codes .. "\2"
  end)
  s = s:gsub("\\([%p])", function(c)
    codes[#codes + 1] = c
    return "\1" .. #codes .. "\2"
  end)
  s = s:gsub("!%[([^%]]*)%]%b()", "%1")
  s = s:gsub("%[([^%]]+)%]%b()", "%1")
  s = s:gsub("%[([^%]]+)%]%[[^%]]*%]", "%1")
  s = s:gsub("<(%a[%w+.-]*:[^>%s]+)>", "%1")
  s = s:gsub("<(/?%a[^>]*)>", "")
  s = s:gsub("%*%*(.-)%*%*", "%1")
  s = s:gsub("__(.-)__", "%1")
  s = s:gsub("~~(.-)~~", "%1")
  s = s:gsub("%*([^%s*][^*]-)%*", "%1")
  s = s:gsub("%f[%w_]_([^_]+)_%f[^%w_]", "%1")
  s = s:gsub("&nbsp;", " "):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&quot;", '"'):gsub("&amp;", "&")
  return (s:gsub("\1(%d+)\2", function(n) return codes[tonumber(n)] end))
end

-- The lines of `text` as the viewer's lines.
function M.render(text)
  local out = {}
  local para = nil -- the paragraph being joined: { text, style, prefix }
  local fence = nil -- the fence of the code block we are in
  local blank = true -- the last line written was empty (or there is none)

  local function put(line)
    out[#out + 1] = line
    blank = (type(line) == "string" and line == "")
  end
  local function gap()
    if not blank then put("") end
  end
  local function flush()
    if para then
      local t = inline(para.text)
      if para.style then put({ text = t, style = para.style }) else put(t) end
      para = nil
    end
  end

  local lines = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""):gsub("\t", "    "))
  end
  -- Front matter (YAML between --- lines) at the very top: shown as code.
  local first = 1
  if lines[1] == "---" then
    for i = 2, math.min(#lines, 200) do
      if lines[i] == "---" or lines[i] == "..." then
        for k = 2, i - 1 do put({ text = lines[k], style = "code" }) end
        put("")
        first = i + 1
        break
      end
    end
  end

  for i = first, #lines do
    local line = lines[i]
    if fence then
      local close = line:match("^%s*([`~]+)%s*$")
      if close and close:sub(1, 1) == fence:sub(1, 1) and #close >= #fence and not close:find(close:sub(1, 1) == "`" and "~" or "`", 1, true) then
        fence = nil
        put("")
      else
        put({ text = line, style = "code" })
      end
    else
      local f = line:match("^%s*(```+)") or line:match("^%s*(~~~+)")
      local head_mark, head = line:match("^%s*(#+)%s+(.-)%s*#*%s*$")
      if not head_mark then head_mark, head = line:match("^%s*(#+)%s*$"), "" end
      if f then
        flush()
        gap()
        fence = f
      elseif head_mark and #head_mark <= 6 then
        flush()
        gap()
        put({ text = inline(head), style = "head" })
        put("")
      elseif para and not para.style and line:match("^%s*=+%s*$") then
        para.style = "head"
        flush()
        put("")
      elseif para and not para.style and not para.prefix and line:match("^%s*%-%-+%s*$") then
        para.style = "head"
        flush()
        put("")
      elseif line:match("^%s*([-*_])%s*%1%s*%1[-*_%s]*$") then
        flush()
        gap()
        put({ text = ("─"):rep(24), style = "muted" })
        put("")
      elseif line:match("^%s*$") then
        flush()
        gap()
      elseif line:match("^%s*|") then
        flush()
        if not line:match("^%s*|[%s:|-]+|?%s*$") then put({ text = line:match("^%s*(.-)%s*$"), style = "code" }) end
      elseif line:match("^    ") and (blank or not para) and not (para and para.prefix) then
        flush()
        put({ text = line:sub(5), style = "code" })
      else
        local quote = line:match("^%s*>%s?(.*)$")
        local indent, bullet, rest = line:match("^(%s*)([-*+])%s+(.*)$")
        local oindent, num, orest = line:match("^(%s*)(%d+)[.)]%s+(.*)$")
        if quote then
          if para and para.style == "muted" then
            para.text = para.text .. " " .. quote
          else
            flush()
            para = { text = quote, style = "muted" }
          end
        elseif bullet and not line:match("^%s*([-*_])%s*%1%s*%1") then
          flush()
          local level = math.min(#indent // 2, 4)
          local box, box_rest = rest:match("^%[([ xX])%]%s+(.*)$")
          local mark = "•"
          if box then mark, rest = (box == " " and "☐" or "☑"), box_rest end
          para = { text = (" "):rep(level * 3) .. mark .. " " .. rest, prefix = true }
        elseif num then
          flush()
          local level = math.min(#oindent // 2, 4)
          para = { text = (" "):rep(level * 3) .. num .. ". " .. orest, prefix = true }
        elseif para then
          -- Two spaces at the end: a line break.
          if para.hard then
            flush()
            para = { text = line:match("^%s*(.-)%s*$") }
          else
            para.text = para.text .. " " .. line:match("^%s*(.-)%s*$")
          end
        else
          para = { text = line:match("^%s*(.-)%s*$") }
        end
        if para then para.hard = line:match("  $") ~= nil end
      end
    end
  end
  flush()
  while out[#out] == "" do out[#out] = nil end
  return out
end

function M.preview(path, info)
  local text, cut = read_all(path, info.size or 0)
  if not text then return nil end
  local out = M.render(text)
  if cut then
    out[#out + 1] = ""
    out[#out + 1] = { text = "…", style = "muted" }
  end
  return out
end

return M
