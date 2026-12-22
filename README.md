# Jantar plugins

The plugin catalog of [Jantar](https://github.com/spidero/jantar), a lightweight
graphical shell for Wayland. Plugins add widgets to the panel and tiles to the desktop,
and columns, file views and details to amber, the file manager.

## Installing a plugin

In Jantar's settings, open **Plugins**. Or use a terminal:

```sh
jantar-shell plugin available       # what the catalog has
jantar-shell plugin install memory
jantar-shell plugin update          # every plugin from the catalog
jantar-shell plugin remove memory
```

Plugins go to `~/.local/share/jantar/plugins/<name>/`. Jantar checks every file against
the catalog's index, which is signed with the same key as Jantar's packages.

## The plugins

| Plugin | What it shows | Where |
|---|---|---|
| `cpu-temp` | the processor's temperature (hwmon or a thermal zone), a warning when hot, a chart | panel, desktop |
| `devices` | batteries of wireless mice, keyboards, headsets and controllers (sysfs, upower; Logitech devices through the kernel's hidpp driver; USB headsets through `headsetcontrol`, optional) | panel, desktop |
| `disk` | how full the disks are (`df`), a warning when one is almost full | panel, desktop |
| `exchange-rates` | average exchange rates in złoty from the National Bank of Poland (NBP, table A), with the change since the day before | panel, desktop |
| `gpu` | load of the graphics card, its memory and temperature, with a chart (AMD in sysfs, NVIDIA through `nvidia-smi`, Intel's clock); a sleeping card is not woken up | panel, desktop |
| `image-info` | columns for amber: a picture's dimensions and the date a photo was taken (EXIF), from the start of the file (PNG, JPEG, GIF, WebP, BMP); View > Columns in amber shows them (needs Jantar 0.14); in the sidebar's details also the camera, lens, exposure and GPS place (Jantar 0.14.1) | amber |
| `json` | JSON files in amber's viewer (F3), indented, keys in the file's order; Tab shows the file as it is (needs Jantar 0.14) | amber |
| `markdown` | Markdown files in amber's viewer (F3): headings, paragraphs, lists, quotes, code and tables (needs Jantar 0.14) | amber |
| `media` | the song or video playing (MPRIS, through `playerctl`), play/pause and next on a click | panel, desktop |
| `memory` | memory in use, in percent or gigabytes, with a chart | panel, desktop |
| `music-info` | details of a song in amber's sidebar: artist, title, album, year, genre, track, length, bitrate and sound, from the file's tags (MP3, FLAC, Ogg Vorbis, Opus, M4A; needs Jantar 0.14.1) | amber |
| `name-days` | whose name day it is today, tomorrow and the day after, from the Polish calendar (offline; names from [panpepson/imieniny](https://github.com/panpepson/imieniny), MIT) | panel, desktop |
| `net-speed` | download and upload speed of the connection in use (`/proc/net/dev`), with a chart | panel, desktop |
| `notes` | sticky notes: click one to write on it, its menu changes the color or adds another note; each note is a plain text file in `~/.local/share/jantar/plugin-data/notes/` (needs Jantar 0.13) | desktop |
| `pdf-info` | details of a PDF in amber's sidebar: title, author, subject, pages, page size, when and with what it was made, version, encryption (needs Jantar 0.14.1) | amber |
| `pomodoro` | a focus timer: work, short breaks, a long one every fourth round, a notification at the end of each part; a click starts and pauses it | panel, desktop |
| `sensors` | temperatures and fan speeds of every hwmon sensor (processor, chipset, disks, graphics card, motherboard), a warning when hot | panel, desktop |
| `updates` | how many package updates are waiting (apt, pacman with `checkupdates`, dnf, apk), security ones apart; a click opens the upgrade in a terminal | panel, desktop |
| `video-info` | details of a film in amber's sidebar: resolution, length, picture codec and frame rate, sound tracks, subtitles, bitrate (MP4, MOV, MKV, WebM, AVI; needs Jantar 0.14.1) | amber |
| `weather` | the weather now and tomorrow for a city, from [Open-Meteo](https://open-meteo.com) (no account; the city's name and its coordinates are sent there) | panel, desktop |

## Writing a plugin

How plugins work, and what the shell gives them, is described in
[Jantar's plugin guide](https://github.com/spidero/jantar/blob/main/docs/plugins.md).
A plugin here is a folder:

```
plugins/<name>/plugin.lua      the code
plugins/<name>/plugin.toml     its name, version, places, category and settings
plugins/<name>/screenshot.png  optional, shown in the settings
tests/<name>/test.lua          its tests, on recorded data
```

`tools/check.sh` runs what CI runs: `luac -p`, the catalog's checks of `plugin.toml`
(from Jantar's `tools/plugin-index.py`, in `../jantar` or `JANTAR_SRC`), and the tests,
through `tests/harness.lua`. The harness gives the plugin a fake `jantar` table that
answers from recorded files, command outputs and downloads, and keeps the plugin's data
files (`jantar.save`, `jantar.load`, `jantar.delete`) in `h.data`. It also loads the plugin with
only the libraries the shell allows. See `tests/memory/test.lua` for an example.

To add a plugin, send a pull request. Raise `version` in `plugin.toml` with every
change: Jantar updates a plugin only when its version changes. The catalog is rebuilt
from `main` when Jantar's site is published.

## Support

If Jantar is useful to you, you can support its development through
[GitHub Sponsors](https://github.com/sponsors/spidero) or [PayPal](https://paypal.me/spidero). Support is a voluntary
donation and does not buy features or priority.

## License

GPL-3.0-or-later, like Jantar.
