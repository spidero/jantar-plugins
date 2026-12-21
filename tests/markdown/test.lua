local h = ...

local p = h.load()
local head = function(t) return { text = t, style = "head" } end
local code = function(t) return { text = t, style = "code" } end
local muted = function(t) return { text = t, style = "muted" } end

h.eq(p.render("# Title\nSome *text* with **marks**,\njoined into one paragraph.\n\nNext `a*b*c` one."), {
  head("Title"), "",
  "Some text with marks, joined into one paragraph.", "",
  "Next a*b*c one.",
}, "a heading, paragraphs joined, emphasis left out, code spans kept")

h.eq(p.render("Title\n=====\nSub\n---\ntext"), { head("Title"), "", head("Sub"), "", "text" },
  "underlined headings")

h.eq(p.render("## Closed ##\n\n---\n\nend"), { head("Closed"), "", muted(("─"):rep(24)), "", "end" },
  "closing hashes and a rule")

h.eq(p.render("- one\n- two\n  more\n  - inner\n1. first\n2) second\n- [ ] todo\n- [x] done"), {
  "• one", "• two more", "   • inner", "1. first", "2. second", "☐ todo", "☑ done",
}, "lists: bullets, a continued item, nesting, numbers, tasks")

h.eq(p.render("text\n\n```lua\nlocal x = 1\n\n  print(x)\n```\nafter"), {
  "text", "", code("local x = 1"), code(""), code("  print(x)"), "", "after",
}, "a fenced code block, kept as it is")

h.eq(p.render("~~~~\n```\n~~~~"), { code("```") }, "a fence inside another kind of fence")

h.eq(p.render("para\n\n    indented code\n    more"), { "para", "", code("indented code"), code("more") },
  "indented code")

h.eq(p.render("> quoted\n> more\n\nplain"), { muted("quoted more"), "", "plain" }, "a quote, muted")

h.eq(p.render("| a | b |\n|---|:-:|\n| 1 | 2 |"), { code("| a | b |"), code("| 1 | 2 |") },
  "a table in a fixed-width font, without its rule line")

h.eq(p.render("See [the guide](https://x.org/g) and ![logo](l.png), <https://x.org>.\n\\*not em\\* &amp; <b>bold</b>"),
  { "See the guide and logo, https://x.org. *not em* & bold" }, "links, pictures, escapes, entities, tags")

h.eq(p.render("first  \nsecond"), { "first", "second" }, "two spaces at the end break the line")

h.eq(p.render("---\ntitle: Notes\n---\n# Notes"), { code("title: Notes"), "", head("Notes") },
  "front matter shown as code")

h.eq(p.render("snake_case_name and _em_"), { "snake_case_name and em" }, "underscores inside words stay")

-- Through preview: read from the file.
h.files["/n.md"] = "# Hi\n\ntext"
h.eq(p.preview("/n.md", { name = "n.md", size = 12 }), { head("Hi"), "", "text" }, "preview reads the file")
h.eq(p.preview("/none.md", { name = "none.md", size = 3 }), nil, "a file that cannot be read: the viewer's own view")
local big = ("word "):rep(30000) -- 150 kB: read in parts
h.files["/big.md"] = big
local out = p.preview("/big.md", { name = "big.md", size = #big })
h.eq(#out, 1, "a big file is read whole, in parts")
h.eq(#out[1], #big - 1, "every part of it")
