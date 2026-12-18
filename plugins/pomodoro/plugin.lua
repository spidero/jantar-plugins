-- A focus timer (the Pomodoro technique): work, a short break, and after `rounds` work
-- parts a long break. It counts to a moment on the wall clock, so it stays right after
-- the computer sleeps. A left click starts, pauses and resumes; a middle click stops.
-- The end of each part is announced with notify-send.
-- [plugins.pomodoro] work = 25, short = 5, long = 15   (minutes)
--                    rounds = 4       (work parts before a long break)
--                    auto = true      (the next part starts by itself; else it waits for a click)
--                    notify = true    (a notification at the end of each part)
local p = {}
local length = { work = 25 * 60, short = 5 * 60, long = 15 * 60 }
local rounds, auto, notify = 4, true, true
local phase = "work"   -- "work", "short" or "long"
local state = "idle"   -- "idle", "running" or "paused"
local ends = nil       -- os.time() when the running part ends
local left = nil       -- seconds left of a paused part
local round = 1        -- the work part in this cycle, 1..rounds
local today, day = 0, nil
local generation = 0

local words = {
  pl = { work = "Praca", short = "Przerwa", long = "Długa przerwa", paused = "wstrzymana",
         round = "Runda %d z %d", today = "Dzisiaj: %d", start = "Kliknij, aby zacząć",
         done_work = "Koniec pracy", done_break = "Koniec przerwy",
         next_short = "Czas na krótką przerwę.", next_long = "Czas na długą przerwę.", next_work = "Wracamy do pracy." },
  en = { work = "Work", short = "Break", long = "Long break", paused = "paused",
         round = "Round %d of %d", today = "Today: %d", start = "Click to start",
         done_work = "Work done", done_break = "Break over",
         next_short = "Time for a short break.", next_long = "Time for a long break.", next_work = "Back to work." },
  de = { work = "Arbeit", short = "Pause", long = "Lange Pause", paused = "pausiert",
         round = "Runde %d von %d", today = "Heute: %d", start = "Zum Starten klicken",
         done_work = "Arbeit erledigt", done_break = "Pause vorbei",
         next_short = "Zeit für eine kurze Pause.", next_long = "Zeit für eine lange Pause.", next_work = "Zurück an die Arbeit." },
  es = { work = "Trabajo", short = "Descanso", long = "Descanso largo", paused = "en pausa",
         round = "Ronda %d de %d", today = "Hoy: %d", start = "Haga clic para empezar",
         done_work = "Trabajo terminado", done_break = "Fin del descanso",
         next_short = "Hora de un descanso corto.", next_long = "Hora de un descanso largo.", next_work = "De vuelta al trabajo." },
  lt = { work = "Darbas", short = "Pertrauka", long = "Ilga pertrauka", paused = "pristabdyta",
         round = "%d ratas iš %d", today = "Šiandien: %d", start = "Spustelėkite, kad pradėtumėte",
         done_work = "Darbas baigtas", done_break = "Pertrauka baigėsi",
         next_short = "Laikas trumpai pertraukai.", next_long = "Laikas ilgai pertraukai.", next_work = "Grįžtame prie darbo." },
  lv = { work = "Darbs", short = "Pārtraukums", long = "Garš pārtraukums", paused = "pauzēts",
         round = "%d. kārta no %d", today = "Šodien: %d", start = "Noklikšķiniet, lai sāktu",
         done_work = "Darbs paveikts", done_break = "Pārtraukums beidzies",
         next_short = "Laiks īsam pārtraukumam.", next_long = "Laiks garam pārtraukumam.", next_work = "Atpakaļ pie darba." },
  et = { work = "Töö", short = "Paus", long = "Pikk paus", paused = "peatatud",
         round = "Ring %d/%d", today = "Täna: %d", start = "Alustamiseks klõpsa",
         done_work = "Töö tehtud", done_break = "Paus läbi",
         next_short = "Aeg lühikeseks pausiks.", next_long = "Aeg pikaks pausiks.", next_work = "Tagasi tööle." },
  nb = { work = "Arbeid", short = "Pause", long = "Lang pause", paused = "pauset",
         round = "Runde %d av %d", today = "I dag: %d", start = "Klikk for å starte",
         done_work = "Arbeidet er ferdig", done_break = "Pausen er over",
         next_short = "Tid for en kort pause.", next_long = "Tid for en lang pause.", next_work = "Tilbake til arbeidet." },
  fr = { work = "Travail", short = "Pause", long = "Pause longue", paused = "en pause",
         round = "Tour %d sur %d", today = "Aujourd'hui : %d", start = "Cliquez pour commencer",
         done_work = "Travail terminé", done_break = "Fin de la pause",
         next_short = "C'est l'heure d'une pause courte.", next_long = "C'est l'heure d'une pause longue.",
         next_work = "Retour au travail." },
}
local w = words.en

local function quote(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function announce(title, body)
  if not notify then return end
  jantar.run("notify-send -a Pomodoro -i alarm " .. quote(title) .. " " .. quote(body) .. " 2>/dev/null", function() end)
end

-- Work parts done today; a new day starts from zero.
local function count_today()
  local d = os.date("%Y-%m-%d")
  if d ~= day then day, today = d, 0 end
end

local tick

local function run_timer()
  generation = generation + 1
  local mine = generation
  jantar.timer(1, function()
    if mine == generation then tick() end
  end)
end

local function start(next_phase, running)
  phase = next_phase
  if running then
    state, ends, left = "running", os.time() + length[phase], nil
    run_timer()
  else
    state, ends, left = "paused", nil, length[phase]
    generation = generation + 1
  end
end

-- The part ended: on to the next one.
local function finish()
  if phase == "work" then
    count_today()
    today = today + 1
    local long = round >= rounds
    announce(w.done_work, long and w.next_long or w.next_short)
    start(long and "long" or "short", auto)
  else
    round = phase == "long" and 1 or round + 1
    announce(w.done_break, w.next_work)
    start("work", auto)
  end
end

function tick()
  if state ~= "running" then return end
  if os.time() >= ends then
    finish()
  else
    run_timer()
  end
end

local function remaining()
  if state == "running" then return math.max(ends - os.time(), 0) end
  if state == "paused" then return left end
  return length.work
end

function p.init(cfg)
  local function minutes(v, default, top) return math.min(math.max(tonumber(v) or default, 1), top) * 60 end
  length = { work = minutes(cfg.work, 25, 120), short = minutes(cfg.short, 5, 60), long = minutes(cfg.long, 15, 60) }
  rounds = math.min(math.max(tonumber(cfg.rounds) or 4, 2), 10)
  auto = cfg.auto ~= false
  notify = cfg.notify ~= false
  w = words[jantar.lang()] or words.en
  count_today()
end

function p.click(button)
  if button == "middle" then
    state, phase, round, ends, left = "idle", "work", 1, nil, nil
    generation = generation + 1
  elseif button == "left" then
    if state == "idle" then
      start("work", true)
    elseif state == "running" then
      state, left, ends = "paused", remaining(), nil
      generation = generation + 1
    else
      state, ends, left = "running", os.time() + left, nil
      run_timer()
    end
  end
end

-- The clock jumped (sleep, time set): a part that ended meanwhile ends now.
function p.time_changed()
  tick()
end

local function clock(seconds)
  return string.format("%d:%02d", seconds // 60, seconds % 60)
end

function p.view(place)
  local rest = remaining()
  local idle = state == "idle"
  local share = idle and 0 or 1 - rest / length[phase]
  local name = w[phase] .. (state == "paused" and " (" .. w.paused .. ")" or "")
  local icon = state == "paused" and "media-playback-pause" or "alarm"
  if place == "desktop" then
    count_today()
    return {
      text = clock(rest),
      icon = icon,
      value = share,
      dim = state ~= "running",
      lines = {
        idle and w.start or name,
        string.format(w.round, round, rounds),
        string.format(w.today, today),
      },
    }
  end
  if idle then return { text = clock(rest), icon = icon, dim = true } end
  return { text = w[phase] .. " " .. clock(rest), icon = icon, value = share, dim = state ~= "running" }
end

return p
