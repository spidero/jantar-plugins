local h = ...

-- A clock the test sets: the plugin gets os.time and os.date when it is loaded.
local real_time, real_date = os.time, os.date
local now
os.time = function(t) if t then return real_time(t) end return now end
os.date = function(f, t) return real_date(f, t or now) end
local function at(year, month, day, hour, min)
  now = real_time({ year = year, month = month, day = day, hour = hour or 10, min = min or 0, sec = 0 })
end

-- 18 December 2026, in Polish.
h.lang = "pl"
at(2026, 12, 18)
local p = h.load()
h.eq(p.view("panel"), { text = "Imieniny: Gracjana, Bogusława", icon = "x-office-calendar" }, "panel: today")
h.eq(p.view("desktop"), {
  text = "Gracjana, Bogusława",
  icon = "x-office-calendar",
  lines = { "Jutro: Urbana, Dariusza", "Pojutrze: Bogumiła, Dominika" },
}, "tile: today, tomorrow, the day after")

-- Without the label.
p = h.load({ label = false })
h.eq(p.view("panel").text, "Gracjana, Bogusława", "panel: names only")

-- Midnight: the timer moves it to the next day.
at(2026, 12, 18, 23, 59)
p = h.load()
at(2026, 12, 19, 0, 0)
now = now + 1
h.tick()
h.eq(p.view("panel").text, "Imieniny: Urbana, Dariusza", "after midnight: the next day")

-- The computer slept through midnight.
at(2026, 12, 23)
p.time_changed()
h.eq(p.view("panel").text, "Imieniny: Wiktorii, Sławomiry", "after sleep: the right day")

-- The end of the year, and 29 February only in a leap year.
at(2026, 12, 31)
h.eq(p.view("desktop").lines[1], "Jutro: Mieczysława, Mieszka", "31 December: tomorrow is 1 January")
at(2028, 2, 28)
h.eq(p.view("desktop").lines[1], "Jutro: Rufina, Hilarego", "a leap year: 29 February")
at(2027, 2, 28)
h.eq(p.view("desktop").lines[1], "Jutro: Antoniny, Radosława", "not a leap year: 1 March")

-- In English, the names stay Polish (they are the Polish calendar's).
h.lang = "en"
at(2026, 12, 24)
p = h.load()
h.eq(p.view("panel").text, "Name day: Adama, Ewy", "English: the label")
h.eq(p.view("desktop").lines[2], "Day after: Dionizego, Szczepana", "English: the day after")

-- Every day of a leap year has names.
local missing = {}
local day = real_time({ year = 2028, month = 1, day = 1, hour = 12 })
for _ = 1, 366 do
  now = day
  if p.view("panel") == nil then missing[#missing + 1] = real_date("%m-%d", day) end
  day = day + 86400
end
h.eq(missing, {}, "every day of a leap year has names")

os.time, os.date = real_time, real_date
