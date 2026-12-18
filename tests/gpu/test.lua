local h = ...
local SMI = "nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu"
  .. " --format=csv,noheader,nounits 2>/dev/null"

local function intel_card(dir)
  -- Recorded on a laptop with Intel HD Graphics 620 (i915), idle.
  h.files[dir .. "device/vendor"] = "0x8086\n"
  h.files[dir .. "device/power/runtime_status"] = "active\n"
  h.files[dir .. "gt_act_freq_mhz"] = "300\n"
  h.files[dir .. "gt_max_freq_mhz"] = "1100\n"
  h.files[dir .. "gt_RP0_freq_mhz"] = "1100\n"
end

-- An Intel laptop: no load in sysfs, so the clock is shown.
h.dirs["/sys/class/drm"] = { "card1", "card1-eDP-1", "card1-HDMI-A-1", "renderD128", "version" }
intel_card("/sys/class/drm/card1/")
local p = h.load()
h.eq(p.view("panel"), { text = "GPU 300 MHz", value = 300 / 1100, dim = nil }, "Intel: the clock")
h.eq(p.view("desktop").lines, { "Clock: 300 of 1100 MHz" }, "Intel: clock of the highest")
h.eq(p.view("desktop").title, "Intel", "Intel: title")

-- An AMD card next to it wins: it reports its load.
h.dirs["/sys/class/drm"] = { "card0", "card0-DP-1", "card1", "renderD128" }
local amd = "/sys/class/drm/card0/"
h.files[amd .. "device/vendor"] = "0x1002\n"
h.files[amd .. "device/power/runtime_status"] = "active\n"
h.files[amd .. "device/gpu_busy_percent"] = "37\n"
h.files[amd .. "device/mem_info_vram_used"] = "2147483648\n"
h.files[amd .. "device/mem_info_vram_total"] = "8573157376\n"
h.dirs[amd .. "device/hwmon"] = { "hwmon5" }
h.files[amd .. "device/hwmon/hwmon5/temp1_input"] = "54000\n"
p = h.load()
h.eq(p.view("panel"), { text = "GPU 37%", value = 0.37, dim = nil }, "AMD: load")
h.eq(p.view("desktop"), {
  title = "AMD", text = "37%", value = 0.37, graph = { 0.37 },
  lines = { "Memory: 2.0 GB of 8.0 GB", "Temperature: 54°C" },
}, "AMD: memory and temperature")
h.files[amd .. "device/gpu_busy_percent"] = "90\n"
h.tick()
h.eq(p.view("desktop").graph, { 0.37, 0.9 }, "AMD: the chart grows")

-- A chosen card.
p = h.load({ card = "card1" })
h.eq(p.view("panel").text, "GPU 300 MHz", "a chosen card")

-- An NVIDIA card with NVIDIA's driver, in Polish, with a chart on the panel.
h.lang = "pl"
h.dirs["/sys/class/drm"] = { "card0", "card1" }
local nv = "/sys/class/drm/card0/"
h.files[nv .. "device/vendor"] = "0x10de\n"
h.files[nv .. "device/power/runtime_status"] = "active\n"
h.files[nv .. "device/gpu_busy_percent"] = nil
h.commands[SMI] = { "NVIDIA GeForce RTX 4060 Laptop GPU, 12, 1024, 8188, 47\n", 0 }
p = h.load({ graph = true })
h.tick()
local v = p.view("panel")
h.eq({ v.text, #v.graph }, { "GPU 12%", 1 }, "NVIDIA: load and a chart")
h.eq(p.view("desktop").lines, { "Pamięć: 1.0 GB z 8.0 GB", "Temperatura: 47°C" }, "NVIDIA: in Polish")
h.eq(p.view("desktop").title, "NVIDIA GeForce RTX 4060 Laptop GPU", "NVIDIA: its name")

-- Asleep (a laptop's NVIDIA card with runtime power management): not woken up.
h.files[nv .. "device/power/runtime_status"] = "suspended\n"
h.commands[SMI] = nil -- a call would fail the test
h.tick(2)
v = p.view("desktop")
h.eq({ v.text, v.dim, v.title }, { "Uśpiona", true, "NVIDIA GeForce RTX 4060 Laptop GPU" }, "asleep: shown, not woken")
h.files[nv .. "device/power/runtime_status"] = "active\n"

-- nouveau (no nvidia-smi): the Intel card next to it is used instead.
h.lang = "en"
h.commands[SMI] = { "", 127 }
p = h.load()
h.tick()
h.eq(p.view("panel").text, "GPU 300 MHz", "no nvidia-smi: the next card")

-- Intel xe driver.
h.dirs["/sys/class/drm"] = { "card0" }
local xe = "/sys/class/drm/card0/"
h.files[xe .. "device/vendor"] = "0x8086\n"
h.files[xe .. "gt_act_freq_mhz"] = nil
h.files[xe .. "device/tile0/gt0/freq0/act_freq"] = "1450\n"
h.files[xe .. "device/tile0/gt0/freq0/rp0_freq"] = "2900\n"
p = h.load()
h.eq(p.view("panel"), { text = "GPU 1450 MHz", value = 0.5, dim = nil }, "Intel xe: the clock")

-- No graphics card at all (a virtual machine with a basic display): hidden.
h.dirs["/sys/class/drm"] = { "card0" }
h.files[xe .. "device/vendor"] = "0x1234\n"
p = h.load()
h.eq(p.view("panel"), nil, "an unknown card: hidden")
h.dirs["/sys/class/drm"] = nil
p = h.load()
h.eq(p.view("panel"), nil, "no /sys/class/drm: hidden")
