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
h.eq(p.view("panel"), { text = "40°C", icon = "temperature", dim = false }, "panel: the hottest")
h.eq(p.view("desktop").lines, { "pch_skylake temp1  38°C", "coretemp Package id 0  40°C" },
  "tile: the hottest of each chip")
p = h.load({ all = true })
h.eq(#p.view("desktop").lines, 6, "tile: every sensor")

-- A desktop: hwmon10 after hwmon2, two NVMe disks, motherboard fans (one header empty),
-- a sensor that is not wired, Fahrenheit, a chosen sensor.
h.dirs["/sys/class/hwmon"] = { "hwmon10", "hwmon2", "hwmon3", "hwmon4" }
chip(2, "nvme", { temp1_input = 41850, temp1_label = "Composite", temp2_input = 44850, temp2_label = "Sensor 1" })
chip(3, "nvme", { temp1_input = 35850, temp1_label = "Composite" })
chip(4, "k10temp", { temp1_input = 62250, temp1_label = "Tctl" })
chip(10, "nct6798", { temp1_input = 127000, fan1_input = 0, fan2_input = 1180, temp2_input = 33000, temp2_label = "SYSTIN" })
p = h.load()
h.eq(p.view("desktop").lines, {
  "nvme Sensor 1  45°C",
  "nvme Composite 2  36°C",
  "k10temp Tctl  62°C",
  "nct6798 fan2  1180 RPM",
  "nct6798 SYSTIN  33°C",
}, "tile: in hwmon order, a second disk numbered, an empty fan header and an unwired sensor left out")
h.eq(p.view("panel").text, "62°C", "panel: the hottest of all")
p = h.load({ sensor = "COMPOSITE 2", unit = "f" })
h.eq(p.view("panel").text, "97°F", "panel: a chosen sensor, Fahrenheit")
p = h.load({ sensor = "fan2" })
h.eq(p.view("panel"), { text = "1180 RPM", icon = "fan", dim = false }, "panel: a fan")

-- Too hot: faded, with "!".
h.files["/sys/class/hwmon/hwmon4/temp1_input"] = "91000\n"
h.tick()
local tile = p.view("desktop")
h.eq({ tile.text, tile.dim, tile.lines[3] }, { "1180 RPM !", true, "k10temp Tctl  91°C !" }, "too hot: a warning")
p = h.load({ warn = 95 })
h.eq(p.view("panel").dim, false, "a higher threshold")

-- No sensors (a virtual machine): hidden.
h.dirs["/sys/class/hwmon"] = {}
p = h.load()
h.eq(p.view("panel"), nil, "no sensors: hidden")
