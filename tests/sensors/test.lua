local h = ...

local function chip(n, name, values)
  local dir = "/sys/class/hwmon/hwmon" .. n
  h.files[dir .. "/name"] = name .. "\n"
  local files = {}
  for file, value in pairs(values) do
    h.files[dir .. "/" .. file] = value .. "\n"
    files[#files + 1] = file
  end
  table.sort(files)
  h.dirs[dir] = files
end

-- Recorded on a laptop (i7-7500U): the AC adapter and battery (no temperatures),
-- the chipset and coretemp.
h.dirs["/sys/class/hwmon"] = { "hwmon0", "hwmon1", "hwmon2", "hwmon3" }
chip(0, "ADP0", {})
chip(1, "BAT0", { in0_input = 7690, power1_input = 7397000 })
chip(2, "pch_skylake", { temp1_input = 38000 })
chip(3, "coretemp", {
  temp1_input = 40000, temp1_label = "Package id 0",
  temp2_input = 39000, temp2_label = "Core 0",
  temp3_input = 39000, temp3_label = "Core 1",
  temp4_input = 37000, temp4_label = "Core 2",
  temp5_input = 38000, temp5_label = "Core 3",
})
local p = h.load()
h.eq(p.view("panel"), { text = "40°C", icon = "temperature-normal", dim = false }, "panel: the processor")
h.eq(p.view("desktop").lines, { "coretemp Package id 0  40°C", "pch_skylake temp1  38°C" },
  "tile: the hottest of each chip, the processor first")
p = h.load({ all = true })
h.eq(#p.view("desktop").lines, 6, "tile: every sensor")

-- A desktop: hwmon10 after hwmon2, two NVMe disks, motherboard fans (one header empty),
-- a sensor that is not wired, Fahrenheit, a chosen sensor.
h.dirs["/sys/class/hwmon"] = { "hwmon10", "hwmon2", "hwmon3", "hwmon4" }
chip(2, "nvme", { temp1_input = 41850, temp1_label = "Composite", temp2_input = 44850, temp2_label = "Sensor 1" })
chip(3, "nvme", { temp1_input = 35850, temp1_label = "Composite" })
chip(4, "k10temp", { temp1_input = 62250, temp1_label = "Tctl" })
chip(10, "nct6798", { temp1_input = 127000, fan1_input = 0, fan2_input = 1180, temp2_input = 33000, temp2_label = "SYSTIN", temp2_max = 115000 })
p = h.load()
h.eq(p.view("desktop").lines, {
  "k10temp Tctl  62°C",
  "nvme Sensor 1  45°C",
  "nvme Composite 2  36°C",
  "nct6798 SYSTIN  33°C",
  "nct6798 fan2  1180 RPM",
}, "tile: processor, disks, motherboard, fans; a second disk numbered, an empty fan header and an unwired sensor left out")
h.eq(p.view("panel").text, "62°C", "panel: the processor")
p = h.load({ sensor = "COMPOSITE 2", unit = "f" })
h.eq(p.view("panel").text, "97°F", "panel: a chosen sensor, Fahrenheit")
p = h.load({ sensor = "fan2" })
h.eq(p.view("panel"), { text = "1180 RPM", icon = "speedometer", dim = false }, "panel: a fan")

-- Too hot: faded, with "!".
h.files["/sys/class/hwmon/hwmon4/temp1_input"] = "91000\n"
h.tick()
local tile = p.view("desktop")
h.eq({ tile.text, tile.dim, tile.lines[1] }, { "1180 RPM !", true, "k10temp Tctl  91°C !" }, "too hot: a warning")
p = h.load({ warn = 95 })
h.eq(p.view("panel").dim, false, "a higher threshold")

-- Recorded on a desktop (Ryzen, Radeon, nct6795): the motherboard chip reports inputs that are
-- not wired (AUXTIN1/2 at 113-114 °C with no limit, SYSTIN at 127 °C, PCH_* at 0 °C, AUXTIN3
-- below zero). They are left out, so no false warning; the processor leads.
h.dirs["/sys/class/hwmon"] = { "hwmon0", "hwmon1", "hwmon2" }
chip(0, "amdgpu", { temp1_input = 56000, temp1_label = "edge", fan1_input = 1070 })
chip(1, "nct6795", {
  temp1_input = 127000, temp1_label = "SYSTIN", temp1_max = 0,
  temp2_input = 31000, temp2_label = "CPUTIN", temp2_max = 115000,
  temp3_input = 42000, temp3_label = "AUXTIN0", temp3_max = 115000,
  temp4_input = 113000, temp4_label = "AUXTIN1",
  temp5_input = 114000, temp5_label = "AUXTIN2",
  temp6_input = -3000, temp6_label = "AUXTIN3",
  temp7_input = 36000, temp7_label = "SMBUSMASTER 0",
  temp8_input = 0, temp8_label = "PCH_CHIP_CPU_MAX_TEMP",
  temp9_input = 0, temp9_label = "PCH_CHIP_TEMP",
  temp13_input = 36125, temp13_label = "TSI0_TEMP",
  fan1_input = 1133, fan2_input = 835, fan3_input = 0,
})
chip(2, "k10temp", { temp1_input = 36250, temp1_label = "Tctl", temp3_input = 43000, temp3_label = "Tccd1" })
p = h.load()
h.eq(p.view("panel"), { text = "43°C", icon = "temperature-normal", dim = false }, "unwired: the processor, no warning")
h.eq(p.view("desktop").lines, {
  "k10temp Tccd1  43°C",
  "amdgpu edge  56°C",
  "nct6795 AUXTIN0  42°C",
  "amdgpu fan1  1070 RPM",
  "nct6795 fan1  1133 RPM",
  "nct6795 fan2  835 RPM",
}, "unwired: left out of the tile")
p = h.load({ sensor = "AUXTIN2" })
h.eq(p.view("panel").text, "43°C", "unwired: cannot be chosen either")

-- No sensors (a virtual machine): hidden.
h.dirs["/sys/class/hwmon"] = {}
p = h.load()
h.eq(p.view("panel"), nil, "no sensors: hidden")

-- No sensors (a virtual machine): the tile says so, nothing on the panel.
h.dirs["/sys/class/hwmon"] = {}
p = h.load()
h.eq(p.view("panel"), nil, "no sensors: not on the panel")
h.eq(p.view("desktop").lines, { "No sensors found" }, "no sensors: a note on the tile")
