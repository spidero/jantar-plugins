local h = ...
local DF = "df -Pk 2>/dev/null"

-- Recorded on a laptop: / and /dysk, an encrypted home on / (ecryptfs), snaps, tmpfs.
h.files_from("df", "df")
h.commands[DF] = { h.files.df, 0 }
local p = h.load()
h.eq(p.view("panel"), nil, "hidden until df answers")
h.tick()
h.eq(p.view("panel"), { text = "/ 74%", value = 77184424 / (77184424 + 28050124), dim = false }, "panel: / first")
local tile = p.view("desktop")
h.eq(tile.text, "74%", "tile: the first disk")
h.eq(tile.lines, { "/  74%, 27 GB free", "/dysk  34%, 581 GB free" },
  "tile: real disks only, the encrypted home once, no snaps or tmpfs")

-- More kinds of mounts: /boot/efi left out, a ZFS dataset and a USB stick with a space kept.
h.commands[DF] = { h.files.df
  .. "/dev/nvme0n1p1   523248     6360    516888       2% /boot/efi\n"
  .. "tank/data   2147483648 1073741824 1073741824      50% /data\n"
  .. "/dev/sdc1     15000000 14900000    100000      100% /media/user/USB DRIVE\n", 1 }
p = h.load()
h.tick()
tile = p.view("desktop")
h.eq(tile.lines, {
  "/  74%, 27 GB free",
  "/data  50%, 1.0 TB free",
  "/dysk  34%, 581 GB free",
  "/media/user/USB DRIVE  100%, 0.1 GB free !",
}, "tile: ZFS and a mount point with a space; df's exit code 1 ignored")
h.ok(tile.dim, "an almost full disk: faded")
h.eq(p.view("panel").text, "/ 74% !", "panel: a warning about any disk")

-- A list of mount points, in its order; unknown ones left out.
p = h.load({ mounts = " /dysk, /nowhere ,/ " })
h.tick()
h.eq(p.view("panel").text, "/dysk 34%", "chosen: the first one on the panel; the full USB stick not chosen")
h.eq(#p.view("desktop").lines, 2, "chosen: two known mount points")

-- A higher threshold, Polish.
h.lang = "pl"
p = h.load({ warn = 99, mounts = "/" })
h.tick()
h.eq(p.view("desktop").lines, { "/  74%, 27 GB wolne" }, "in Polish")
h.eq(p.view("panel").dim, false, "below the threshold: not faded")

-- Refreshed every interval, and on a left click.
h.lang = "en"
h.commands[DF] = { h.files.df, 0 }
p = h.load({ interval = 10 })
h.tick()
h.commands[DF] = { h.files.df:gsub("77184424  28050124      74%%", "100000000  5234548      96%%"), 0 }
h.tick(2)
h.eq(p.view("panel").text, "/ 96% !", "refreshed on time")
h.commands[DF] = { h.files.df, 0 }
p.click("left")
h.tick()
h.eq(p.view("panel").text, "/ 74%", "refreshed by a click")

-- df gives nothing (a broken system): hidden.
h.commands[DF] = { "", 1 }
p = h.load()
h.tick()
h.eq(p.view("panel"), nil, "hidden without df's output")
