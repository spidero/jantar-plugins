-- JSON in amber's viewer (F3): indented, one value a line, keys in the file's order.
-- A file that is not JSON is left to the viewer. Tab shows the file as it is.

local M = {}

local LIMIT = 512 * 1024
local CHUNK = 65536
-- Lines shown at most (the viewer keeps 20000).
local MAX_LINES = 19000

local function read_all(path, size)
  if size <= CHUNK then return jantar.read(path) end
  if size > LIMIT then return nil end -- cut JSON would not parse
  local parts, at = {}, 0
  while at < size do
    local part = jantar.read_bytes(path, at, CHUNK)
    if not part or part == "" then break end
    parts[#parts + 1] = part
    at = at + #part
  end
  return table.concat(parts)
end

local LITERAL = { ["true"] = true, ["false"] = true, ["null"] = true }

-- `text` indented by `step` spaces; nil (and why) when it is not JSON.
function M.format(text, step)
  local pad = (" "):rep(step or 2)
  local out, cur = {}, {}
  local stack = {} -- "{" or "[" of each open level
  -- A value just ended: another one needs a comma or a colon first.
  local after_value = false
  local i, n = 1, #text
  local seen = false

  local function emit()
    if #cur > 0 then
      out[#out + 1] = pad:rep(#stack) .. table.concat(cur)
      cur = {}
    end
  end
  local function skip_ws()
    i = text:find("[^ \t\r\n]", i) or n + 1
  end

  if text:sub(1, 3) == "\239\187\191" then i = 4 end -- a byte order mark
  while true do
    skip_ws()
    if i > n then break end
    if #out >= MAX_LINES then
      out[#out + 1] = "…"
      return out
    end
    local c = text:sub(i, i)
    local starts_value = c == '"' or c == "{" or c == "[" or not c:find("[,:%]}]")
    if starts_value and after_value and #stack > 0 then return nil, "a value without a comma before it" end
    after_value = starts_value or c == "}" or c == "]"
    if c == '"' then
      local j = i + 1
      while true do
        local k = text:find('["\\]', j)
        if not k then return nil, "a string without its end" end
        if text:sub(k, k) == "\\" then
          j = k + 2
        else
          cur[#cur + 1] = text:sub(i, k)
          i = k + 1
          break
        end
      end
      seen = true
    elseif c == "{" or c == "[" then
      local close = c == "{" and "}" or "]"
      i = i + 1
      skip_ws()
      if text:sub(i, i) == close then
        cur[#cur + 1] = c .. close
        i = i + 1
      else
        cur[#cur + 1] = c
        emit()
        stack[#stack + 1] = c
        after_value = false
      end
      seen = true
    elseif c == "}" or c == "]" then
      local open = stack[#stack]
      if open ~= (c == "}" and "{" or "[") then return nil, "a bracket that does not match" end
      emit()
      stack[#stack] = nil
      cur[#cur + 1] = c
      i = i + 1
    elseif c == "," then
      if #stack == 0 then return nil, "a comma outside an object or a list" end
      cur[#cur + 1] = ","
      emit()
      i = i + 1
    elseif c == ":" then
      if stack[#stack] ~= "{" then return nil, "a colon outside an object" end
      cur[#cur + 1] = ": "
      i = i + 1
    else
      local word = text:match("^[^%s,:%[%]{}\"]+", i)
      if not word or not (LITERAL[word] or word:match("^%-?%d+%.?%d*[eE]?[-+]?%d*$")) then
        return nil, "not a JSON value at byte " .. i
      end
      cur[#cur + 1] = word
      i = i + #word
      seen = true
    end
    if #stack == 0 and #cur > 0 then
      -- A value at the top level ends here (JSON Lines have one a line).
      emit()
    end
  end
  emit()
  if #stack > 0 then return nil, "not closed" end
  if not seen then return nil, "empty" end
  return out
end

function M.preview(path, info)
  local text = read_all(path, info.size or 0)
  if not text then return nil end
  local lines, err = M.format(text, 2)
  if not lines then
    jantar.log(info.name .. ": " .. err)
    return nil
  end
  local out = {}
  for k, l in ipairs(lines) do out[k] = { text = l, style = "code" } end
  return out
end

return M
