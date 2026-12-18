local h = ...

-- A clock the test moves by hand: the plugin gets os.time and os.date when it is loaded.
local real_time, real_date = os.time, os.date
local now = real_time({ year = 2026, month = 12, day = 18, hour = 9, min = 0, sec = 0 })
os.time = function(t) if t then return real_time(t) end return now end
os.date = function(f, t) return real_date(f, t or now) end
local function wait(seconds)
  now = now + seconds
  h.tick()
end
local function note(title, body)
  return "notify-send -a Pomodoro -i alarm '" .. title .. "' '" .. body .. "' 2>/dev/null"
end
h.commands[note("Work done", "Time for a short break.")] = { "", 0 }
h.commands[note("Work done", "Time for a long break.")] = { "", 0 }
h.commands[note("Break over", "Back to work.")] = { "", 0 }

-- Idle: the work length, faded.
local p = h.load()
h.eq(p.view("panel"), { text = "25:00", icon = "alarm", dim = true }, "idle: 25:00, faded")
h.eq(p.view("desktop").lines, { "Click to start", "Round 1 of 4", "Today: 0" }, "idle: a hint on the tile")

-- A left click starts work; it counts down by the wall clock.
p.click("left")
wait(47)
h.eq(p.view("panel"), { text = "Work 24:13", icon = "alarm", value = 1 - 1453 / 1500, dim = false }, "running: work counts down")

-- Paused and resumed: the paused time does not count.
p.click("left")
now = now + 600
h.tick()
h.eq(p.view("panel").text, "Work 24:13", "paused: the time stands")
h.eq(p.view("desktop").lines[1], "Work (paused)", "paused: said on the tile")
p.click("left")
wait(24 * 60 + 13)
-- Work ends: a notification, the short break starts by itself, one done today.
h.tick()
h.eq(p.view("panel").text, "Break 5:00", "after work: a short break")
h.eq(p.view("desktop").lines, { "Break", "Round 1 of 4", "Today: 1" }, "after work: counted today")
wait(300)
h.tick()
h.eq(p.view("panel").text, "Work 25:00", "after the break: work again")
h.eq(p.view("desktop").lines[2], "Round 2 of 4", "after the break: the next round")

-- The fourth work part ends in a long break, then the rounds start over.
for _ = 1, 2 do wait(1500); h.tick(); wait(300); h.tick() end
h.eq(p.view("desktop").lines[2], "Round 4 of 4", "the fourth round")
wait(1500)
h.tick()
h.eq(p.view("panel").text, "Long break 15:00", "after four rounds: a long break")
wait(900)
h.tick()
h.eq(p.view("desktop").lines, { "Work", "Round 1 of 4", "Today: 4" }, "after the long break: round 1")

-- The computer slept through the end of a part: it ends when the clock jumps.
now = now + 3600
p.time_changed()
h.eq(p.view("panel").text, "Break 5:00", "after sleep: the part that ended is over")

-- A middle click stops it.
p.click("middle")
h.eq(p.view("panel"), { text = "25:00", icon = "alarm", dim = true }, "middle click: stopped")
h.eq(p.view("desktop").lines[2], "Round 1 of 4", "middle click: rounds start over")

-- A new day counts from zero.
now = now + 86400
h.eq(p.view("desktop").lines[3], "Today: 0", "a new day: zero")

-- Without auto, the next part waits for a click; without notify, no notification;
-- other lengths; Polish.
h.lang = "pl"
h.commands = {} -- a notification would fail the test
p = h.load({ work = 50, short = 10, auto = false, notify = false })
h.eq(p.view("panel").text, "50:00", "a longer work part")
p.click("left")
wait(3000)
h.tick()
h.eq(p.view("panel"), { text = "Przerwa 10:00", icon = "media-playback-pause", value = 0, dim = true },
  "without auto: the break waits")
h.eq(p.view("desktop").lines[1], "Przerwa (wstrzymana)", "in Polish")
wait(600)
h.eq(p.view("panel").text, "Przerwa 10:00", "without auto: still waiting")
p.click("left")
wait(60)
h.eq(p.view("panel").text, "Przerwa 9:00", "a click starts the break")

os.time, os.date = real_time, real_date
