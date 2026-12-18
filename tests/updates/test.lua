local h = ...
local DETECT = "for m in apt-get pacman dnf apk; do command -v $m >/dev/null 2>&1 && { echo $m; break; }; done"
local APT = "apt-get -s -o Debug::NoLocking=1 dist-upgrade 2>/dev/null | grep '^Inst '"
local PACMAN = "if command -v checkupdates >/dev/null 2>&1; then checkupdates; else pacman -Qu; fi 2>/dev/null"
local DNF = "dnf -q -C check-update 2>/dev/null"
local APK = "apk list -u 2>/dev/null"

-- Debian: three updates, one from the security archive.
h.commands[DETECT] = { "apt-get\n", 0 }
h.commands[APT] = { table.concat({
  "Inst libssl3t64 [3.5.1-1] (3.5.1-1+deb13u1 Debian-Security:13/stable-security [amd64])",
  "Inst firefox-esr [140.3.0esr-1~deb13u1] (140.4.0esr-1~deb13u1 Debian:13.2/stable [amd64])",
  "Inst tzdata [2025b-4] (2025b-4+deb13u1 Debian:13.2/stable-updates [all])",
}, "\n") .. "\n", 0 }
local p = h.load()
h.eq(p.view("panel"), nil, "hidden until checked")
h.tick(2)
h.eq(p.view("panel"), { text = "3", icon = "software-update-urgent", dim = false }, "apt: a count, urgent with security")
h.eq(p.view("desktop").lines, { "Security: 1", "libssl3t64", "firefox-esr", "tzdata" }, "apt: security and names")

-- Up to date: hidden on the panel (or shown faded), "up to date" on a tile.
h.commands[APT] = { "", 1 }
p = h.load()
h.tick(2)
h.eq(p.view("panel"), nil, "up to date: hidden on the panel")
h.eq(p.view("desktop"), { text = "0", icon = "software-update-available", dim = false, lines = { "Up to date" } },
  "up to date: a tile")
p = h.load({ hide_zero = false })
h.tick(2)
h.eq(p.view("panel"), { text = "0", icon = "software-update-available", dim = true }, "up to date: shown faded")

-- Many updates: seven lines of names at most, then "and N more".
local many = {}
for i = 1, 12 do many[i] = "Inst pkg" .. i .. " [1] (2 Debian:13.2/stable [amd64])" end
h.commands[APT] = { table.concat(many, "\n"), 0 }
p = h.load()
h.tick(2)
local lines = p.view("desktop").lines
h.eq(#lines, 8, "many: eight lines")
h.eq(lines[8], "and 5 more", "many: the rest counted")

-- Arch with checkupdates: exit 2 means none, 1 a failure (the last result stays, faded).
h.commands[DETECT] = { "pacman\n", 0 }
h.commands[PACMAN] = { "linux 6.17.1.arch1-1 -> 6.17.2.arch1-1\nmesa 1:25.2.4-1 -> 1:25.2.5-1\n", 0 }
p = h.load()
h.tick(2)
h.eq(p.view("desktop").lines, { "linux", "mesa" }, "pacman: names")
h.commands[PACMAN] = { "==> ERROR: Cannot fetch updates\n", 1 }
p.click("middle")
h.tick()
local tile = p.view("desktop")
h.eq({ tile.text, tile.dim, tile.lines[3] }, { "2", true, "The check failed" }, "pacman: a failure keeps the last count")
h.commands[PACMAN] = { "", 2 }
p.click("middle")
h.tick()
h.eq(p.view("desktop").lines, { "Up to date" }, "pacman: exit 2 means none")
-- pacman -Qu (no pacman-contrib) exits 1 with nothing to say.
h.commands[PACMAN] = { "", 1 }
p.click("middle")
h.tick()
h.eq(p.view("desktop").dim, false, "pacman -Qu: exit 1 without output means none")

-- Fedora: exit 100 with a list; obsoleted packages are not counted twice.
h.commands[DETECT] = { "dnf\n", 0 }
h.commands[DNF] = { table.concat({
  "",
  "kernel.x86_64                       6.17.2-300.fc43                updates",
  "python3.11.x86_64                   3.11.14-1.fc43                 updates",
  "",
  "Obsoleting packages",
  "grub2-tools.x86_64                  1:2.12-30.fc43                 updates",
}, "\n"), 100 }
p = h.load()
h.tick(2)
h.eq(p.view("desktop").lines, { "kernel", "python3.11" }, "dnf: names, obsoleting list left out")

-- Alpine.
h.commands[DETECT] = { "apk\n", 0 }
h.commands[APK] = { "busybox-1.37.0-r20 x86_64 {busybox} (GPL-2.0-only) [upgradable from: busybox-1.37.0-r19]\n"
  .. "musl-1.2.5-r10 x86_64 {musl} (MIT) [upgradable from: musl-1.2.5-r9]\n", 0 }
p = h.load()
h.tick(2)
h.eq(p.view("desktop").lines, { "busybox", "musl" }, "apk: names")

-- No package manager known: never shown.
h.commands[DETECT] = { "", 0 }
p = h.load()
h.tick(2)
h.eq({ p.view("panel"), p.view("desktop") }, {}, "no package manager: nothing")

-- A left click opens the upgrade in Jantar's terminal, then checks again.
h.commands[DETECT] = { "apt-get\n", 0 }
h.commands[APT] = { "Inst tzdata [1] (2 Debian:13.2/stable-updates [all])\n", 0 }
p = h.load({ command = "sudo apt full-upgrade -y" })
h.tick(2)
h.spawned = {}
p.click("left")
h.eq(h.spawned, { "jantar-term -e sh -c 'sudo apt full-upgrade -y; echo; printf '\\''%s '\\'' '\\''Press Enter to close'\\''; read -r _'" },
  "left click: the upgrade in a terminal")
h.commands[APT] = { "", 1 }
h.tick(2)
h.eq(p.view("desktop").lines, { "Up to date" }, "left click: checked again afterwards")

-- apt's own upgrade by default, the prompt in the interface's language.
h.lang = "pl"
p = h.load()
h.tick(2)
h.spawned = {}
p.click("left")
h.ok(h.spawned[1] and h.spawned[1]:find("sudo apt full-upgrade; echo", 1, true), "left click: apt's own upgrade by default")
h.ok(h.spawned[1] and h.spawned[1]:find("Naciśnij Enter", 1, true), "left click: the prompt in Polish")

-- Before the package manager is known, a click does nothing.
h.commands[DETECT] = { "", 0 }
p = h.load()
h.spawned = {}
p.click("left")
h.eq(h.spawned, {}, "left click: nothing without a package manager")
