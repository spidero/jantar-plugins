local h = ...

-- AMD (k10temp): Tctl is the package; nct6795 is a motherboard chip, not taken.
h.dirs["/sys/class/hwmon"] = { "hwmon0", "hwmon1", "hwmon2" }
h.files["/sys/class/hwmon/hwmon0/name"] = "amdgpu\n"
h.dirs["/sys/class/hwmon/hwmon0"] = { "name", "temp1_input", "temp1_label" }
h.files["/sys/class/hwmon/hwmon0/temp1_input"] = "48000\n"
h.files["/sys/class/hwmon/hwmon0/temp1_label"] = "edge\n"
h.files["/sys/class/hwmon/hwmon1/name"] = "nct6795\n"
h.dirs["/sys/class/hwmon/hwmon1"] = { "name", "temp1_input" }
h.files["/sys/class/hwmon/hwmon1/temp1_input"] = "30000\n"
h.files["/sys/class/hwmon/hwmon2/name"] = "k10temp\n"
h.dirs["/sys/class/hwmon/hwmon2"] = { "name", "temp1_input", "temp1_label", "temp3_input", "temp3_label" }
h.files["/sys/class/hwmon/hwmon2/temp1_input"] = "54375\n"
h.files["/sys/class/hwmon/hwmon2/temp1_label"] = "Tctl\n"
h.files["/sys/class/hwmon/hwmon2/temp3_input"] = "51000\n"
h.files["/sys/class/hwmon/hwmon2/temp3_label"] = "Tccd1\n"
local p = h.load()
h.eq(p.view("panel"), { text = "CPU 54°C", dim = false }, "panel: k10temp Tctl")
local tile = p.view("desktop")
h.eq(tile.lines, { "k10temp Tctl", "Highest: 54°C" }, "tile: the sensor and the highest")
h.eq(tile.value, (54.375 - 20) / 80, "tile: a bar from 20 to 100 °C")

-- Hotter, then cooler: the highest stays; above `warn` faded with "!".
h.files["/sys/class/hwmon/hwmon2/temp1_input"] = "91000\n"
h.tick()
h.eq(p.view("panel"), { text = "CPU 91°C !", dim = true }, "hot: a warning")
h.files["/sys/class/hwmon/hwmon2/temp1_input"] = "60000\n"
h.tick()
h.eq(p.view("desktop").lines[2], "Highest: 91°C", "the highest is kept")
h.eq(#p.view("desktop").graph, 3, "a point on every tick")

-- Fahrenheit, a chart on the panel, Polish.
h.lang = "pl"
p = h.load({ unit = "f", graph = true })
local v = p.view("panel")
h.eq(v.text, "CPU 140°F", "Fahrenheit")
h.ok(v.graph, "a chart on the panel")
h.eq(p.view("desktop").lines[2], "Najwyżej: 140°F", "in Polish")
h.lang = "en"

-- Intel (coretemp): the package input, not the first core.
h.dirs["/sys/class/hwmon"] = { "hwmon3" }
h.files["/sys/class/hwmon/hwmon3/name"] = "coretemp\n"
h.dirs["/sys/class/hwmon/hwmon3"] = { "name", "temp1_input", "temp1_label", "temp2_input", "temp2_label" }
h.files["/sys/class/hwmon/hwmon3/temp1_input"] = "47000\n"
h.files["/sys/class/hwmon/hwmon3/temp1_label"] = "Core 0\n"
h.files["/sys/class/hwmon/hwmon3/temp2_input"] = "52000\n"
h.files["/sys/class/hwmon/hwmon3/temp2_label"] = "Package id 0\n"
p = h.load()
h.eq(p.view("panel").text, "CPU 52°C", "coretemp: the package")

-- No hwmon driver of a processor (an ARM board): the cpu thermal zone.
h.dirs["/sys/class/hwmon"] = {}
h.dirs["/sys/class/thermal"] = { "cooling_device0", "thermal_zone0", "thermal_zone1" }
h.files["/sys/class/thermal/thermal_zone0/type"] = "gpu-thermal\n"
h.files["/sys/class/thermal/thermal_zone0/temp"] = "40000\n"
h.files["/sys/class/thermal/thermal_zone1/type"] = "cpu-thermal\n"
h.files["/sys/class/thermal/thermal_zone1/temp"] = "45600\n"
p = h.load()
h.eq(p.view("panel").text, "CPU 46°C", "a thermal zone")
h.eq(p.view("desktop").lines[1], "cpu-thermal", "the zone's name")

-- The sensor goes away: hidden, and found again later.
h.files["/sys/class/thermal/thermal_zone1/temp"] = nil
h.tick()
h.eq(p.view("panel"), nil, "hidden while the sensor is gone")
h.files["/sys/class/thermal/thermal_zone1/temp"] = "44000\n"
h.tick()
h.eq(p.view("panel").text, "CPU 44°C", "found again")

-- No sensor at all: hidden.
h.dirs["/sys/class/thermal"] = nil
p = h.load()
h.eq(p.view("panel"), nil, "hidden without a sensor")
