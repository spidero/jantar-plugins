local h = ...
local UPOWER = "upower -d 2>/dev/null"
local HEADSETCONTROL = "headsetcontrol -b -o json 2>/dev/null || headsetcontrol -c -b 2>/dev/null"

-- A Logitech mouse in sysfs (the laptop's own battery is not a device); upower not there.
h.dirs["/sys/class/power_supply"] = { "AC", "BAT0", "hidpp_battery_0" }
h.files["/sys/class/power_supply/AC/scope"] = nil
h.files["/sys/class/power_supply/BAT0/scope"] = "System\n"
h.files["/sys/class/power_supply/BAT0/capacity"] = "71\n"
h.files["/sys/class/power_supply/hidpp_battery_0/scope"] = "Device\n"
h.files["/sys/class/power_supply/hidpp_battery_0/capacity"] = "55\n"
h.files["/sys/class/power_supply/hidpp_battery_0/model_name"] = "MX Master 3\n"
h.files["/sys/class/power_supply/hidpp_battery_0/status"] = "Discharging\n"
h.commands[UPOWER] = { "", 127 }
local p = h.load()
h.eq(p.view("panel"), { text = "55%", icon = "input-mouse", dim = false }, "panel: the mouse")
h.tick()
h.eq(p.view("desktop").lines, { "MX Master 3: 55%" }, "tile: one device")
h.eq(p.view("desktop").value, 0.55, "tile: its bar")

-- With upower: a Bluetooth headset and a keyboard that reports only a level are added,
-- the mouse is not doubled, the laptop's battery and the AC are left out.
h.files_from("upower-d", "upower-d")
h.commands[UPOWER] = { h.files["upower-d"], 0 }
p = h.load()
h.tick()
local tile = p.view("desktop")
h.eq(tile.lines, { "WH-1000XM4: 40%", "MX Master 3: 55%", "K380 Multi-Device Keyboard: 80%" },
  "tile: every device once, lowest first")
h.eq(tile.icon, "audio-headset", "tile: the lowest one's icon")
h.eq(tile.value, nil, "tile: three devices, no bar (room for the list)")

-- A USB headset through headsetcontrol, low: a warning.
h.files_from("hc", "headsetcontrol.json")
h.commands[HEADSETCONTROL] = { h.files.hc, 0 }
p = h.load({ headsetcontrol = true })
h.tick()
h.eq(p.view("panel"), { text = "10% !", icon = "audio-headset", dim = true }, "panel: a low headset")
h.eq(p.view("desktop").lines[1], "Arctis Nova 7: 10%", "tile: its name")

-- headsetcontrol 2.x: a bare number, the name from the language; charging is not a warning.
h.lang = "pl"
h.commands[HEADSETCONTROL] = { "5\n", 0 }
h.commands[UPOWER] = { "", 1 }
h.files["/sys/class/power_supply/hidpp_battery_0/status"] = "Charging\n"
h.files["/sys/class/power_supply/hidpp_battery_0/capacity"] = "3\n"
p = h.load({ headsetcontrol = true })
h.tick()
h.eq(p.view("panel"), { text = "3% +", icon = "input-mouse", dim = false }, "charging: no warning")
h.eq(p.view("desktop").lines[2], "Słuchawki: 5%", "an unnamed headset")
h.lang = "en"

-- A device with capacity_level only.
h.files["/sys/class/power_supply/hidpp_battery_0/capacity"] = nil
h.files["/sys/class/power_supply/hidpp_battery_0/capacity_level"] = "Low\n"
p = h.load()
h.tick()
h.eq(p.view("panel").text, "20% +", "capacity_level as a percent")

-- Nothing: hidden.
h.dirs["/sys/class/power_supply"] = { "BAT0" }
p = h.load()
h.tick()
h.eq(p.view("panel"), nil, "hidden without devices")
h.eq(p.view("desktop").lines, { "No wireless devices with a battery" }, "the tile says why it is empty")
