local h = ...

local p = h.load()

h.eq(p.format('{"b":1,"a":[true,false,null],"c":{"d":"x, y: {z}"},"e":[],"f":{}}'), {
  "{",
  '  "b": 1,',
  '  "a": [',
  "    true,",
  "    false,",
  "    null",
  "  ],",
  '  "c": {',
  '    "d": "x, y: {z}"',
  "  },",
  '  "e": [],',
  '  "f": {}',
  "}",
}, "indented, keys in the file's order, brackets inside strings left alone")

h.eq(p.format('[ "a\\"b\\\\", -1.5e3 ]'), { "[", '  "a\\"b\\\\",', "  -1.5e3", "]" },
  "escaped quotes and backslashes, numbers")
h.eq(p.format('{"a":1}\n{"a":2}\n'), { '{', '  "a": 1', '}', '{', '  "a": 2', '}' }, "JSON Lines: one value after another")
h.eq(p.format("\239\187\191 42 "), { "42" }, "a byte order mark and a bare value")
h.eq(p.format('{"a":[1,2}'), nil, "a bracket that does not match")
h.eq(p.format('{"a":1'), nil, "not closed")
h.eq(p.format('{"a" "b"}'), nil, "a missing colon")
h.eq(p.format('[1 2]'), nil, "a missing comma")
h.eq(p.format('{"a":"x}'), nil, "a string without its end")
h.eq(p.format("# not json"), nil, "text")
h.eq(p.format(""), nil, "empty")

h.files["/a.json"] = '{"k":[1]}'
h.eq(p.preview("/a.json", { name = "a.json", size = 9 }), {
  { text = "{", style = "code" },
  { text = '  "k": [', style = "code" },
  { text = "    1", style = "code" },
  { text = "  ]", style = "code" },
  { text = "}", style = "code" },
}, "preview: code lines")
h.files["/b.json"] = "{broken"
h.eq(p.preview("/b.json", { name = "b.json", size = 7 }), nil, "broken JSON: the viewer's own view")
h.ok(h.logs[#h.logs]:match("^b.json: "), "and why, in the log")

-- A big file, read in parts.
local function list(count)
  local items = {}
  for k = 1, count do items[k] = '{"id":' .. k .. "}" end
  return "[" .. table.concat(items, ",") .. "]"
end
local big = list(5000)
h.files["/big.json"] = big
local out = p.preview("/big.json", { name = "big.json", size = #big })
h.eq(#out, 2 + 5000 * 3, "a big file is read in parts")
h.eq(out[#out - 1].text, "  }", "to its end")
big = list(9000)
h.files["/long.json"] = big
out = p.preview("/long.json", { name = "long.json", size = #big })
h.eq({ #out, out[#out].text }, { 19001, "…" }, "too many lines: cut, with … at the end")
h.eq(p.preview("/huge.json", { name = "huge.json", size = 600 * 1024 }), nil, "over 512 KiB: the viewer's own view")
