local h = ...

-- An empty note: a hint, yellow, editable, the other colors in its menu.
local p = h.load()
local v = p.view("desktop", "a1")
h.eq(v.body, "", "a new note is empty")
h.eq(v.lines, { "Click to write…" }, "an empty note shows a hint")
h.eq(v.background, "#f6e27a", "a new note is yellow")
h.ok(v.editable, "a note is editable")
h.eq(v.title, false, "a note has no heading")
h.eq(#v.menu, 4, "the menu offers the four other colors")
h.eq(v.menu[1], { "pink", "Color: pink" }, "the first other color")

-- Writing saves the text in a file of its own, with the note's color.
p.edited("Milk\nBread", "a1")
h.eq(h.data["a1.txt"], "Milk\nBread", "the text is saved in a1.txt")
h.eq(h.data["colors.txt"], "a1 yellow\n", "the color is saved")
v = p.view("desktop", "a1")
h.eq(v.body, "Milk\nBread", "the note shows its text")
h.eq(v.lines, nil, "no hint on a written note")

-- Another note is separate.
h.eq(p.view("desktop", "b2").body, "", "a second note has its own text")
p.menu("blue", "b2")
h.eq(p.view("desktop", "b2").background, "#aed4f2", "the menu changes a note's color")
h.eq(p.view("desktop", "a1").background, "#f6e27a", "the other note keeps its color")
h.eq(h.data["colors.txt"], "a1 yellow\nb2 blue\n", "both colors saved")

-- Loaded again (after a restart), notes come back from their files.
p = h.load()
h.eq(p.view("desktop", "a1").body, "Milk\nBread", "the text comes back")
h.eq(p.view("desktop", "b2").background, "#aed4f2", "the color comes back")

-- Erasing the text removes the file.
p.edited("", "b2")
h.eq(h.data["b2.txt"], nil, "an emptied note has no file")

-- Removing a note keeps its text once, to bring back into an empty note.
p.removed("a1")
h.eq(h.data["a1.txt"], nil, "a removed note's file is gone")
h.eq(h.data["colors.txt"], "b2 blue\n", "and its color")
h.eq(h.data["removed.txt"], "Milk\nBread", "its text is kept in removed.txt")
v = p.view("desktop", "b2")
h.eq(v.menu[#v.menu], { "restore", "Bring back the removed note" }, "an empty note offers it back")
p.menu("restore", "b2")
h.eq(p.view("desktop", "b2").body, "Milk\nBread", "the removed text is back")
h.eq(h.data["removed.txt"], nil, "only once")
v = p.view("desktop", "b2")
h.eq(v.menu[#v.menu][1] ~= "restore", true, "no more to bring back")

-- A tile without an id, odd ids, the setting and the language.
h.data = {}
h.lang = "pl"
p = h.load({ color = "pink" })
v = p.view("desktop", nil)
h.eq(v.lines, { "Kliknij, żeby pisać…" }, "Polish hint")
h.eq(v.background, "#f7b6cf", "a new note takes the color from the settings")
p.edited("x", nil)
h.eq(h.data["note.txt"], "x", "a tile without an id uses note.txt")
p.edited("y", "../../etc")
h.eq(h.data["______etc.txt"], "y", "an id never leaves the folder")
