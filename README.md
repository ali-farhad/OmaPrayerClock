# OmaPrayerClock

An Omarchy bar plugin for Islamic prayer times: a small mosque icon in the bar opens a native Quickshell panel. It answers the question people open it for first — which prayer is next, at what time, and how long remains — then shows today's prayer tiles (Fajr, Sunrise, Dhuhr, Asr, Maghrib, Isha), the calculation method and a 30-day timetable.

![OmaPrayerClock panel](preview.png)

The defaults reproduce the Rawalpindi example: Rawalpindi, Pakistan on 25 December 2026 with Shia Ithna-Ashari (Leva), Hanafi Asr and 12-hour times.

| | Google card | OmaPrayerClock |
|---|---|---|
| Fajr | 5:51 am | 5:51 am |
| Sunrise | 7:10 am | 7:10 am |
| Dhuhr | 12:07 pm | 12:08 pm |
| Asr | 3:28 pm | 3:28 pm |
| Maghrib | 5:23 pm | 5:23 pm |
| Isha | 6:15 pm | 6:15 pm |

Times come from the AlAdhan API rather than scraping Google, so a minute of rounding difference is possible and the footer always notes "Times may vary".

## Requirements and dependencies

- **Omarchy Quattro 4.6 or newer** with `omarchy-shell` (Quickshell). The plugin uses `KeyboardPanel`, `Translations`, `BorderSurface` and the plugin manifest schema from that shell.
- **`curl`** on `PATH`, used through `Quickshell.Io.Process` for the two fixed HTTPS endpoints.
- **GNU coreutils `date`** with `TZ` support, already present on Omarchy, for the city's UTC offsets.
- Network access to `api.aladhan.com` and `geocoding-api.open-meteo.com`. No API key or account is required.
- No Python, Node, Rust or other language runtime is needed, and no executable is bundled.

## Install

Install from the public GitHub repository:

```bash
omarchy plugin add https://github.com/ali-farhad/OmaPrayerClock.git --enable
omarchy bar move io.github.ali-farhad.omaprayerclock --section center --after omarchy.clock
```

Or install from a local clone of this repository:

```bash
cp -a . ~/.config/omarchy/plugins/io.github.ali-farhad.omaprayerclock
omarchy-shell shell rescanPlugins
omarchy plugin enable io.github.ali-farhad.omaprayerclock
omarchy bar move io.github.ali-farhad.omaprayerclock --section center --after omarchy.clock
```

If the panel was already loaded from an older copy of the files, run `omarchy restart shell` once so Quickshell replaces its cached QML component.

## Update

```bash
omarchy plugin update io.github.ali-farhad.omaprayerclock
omarchy restart shell
```

`omarchy plugin update` installs the repository's current upstream branch.

## Remove

```bash
omarchy plugin remove io.github.ali-farhad.omaprayerclock
```

This removes the plugin folder, its bar placement and its inline settings entry. Run `omarchy restart shell` if the bar still shows the old slot.

## Use

- **Left click** the mosque icon to open or close the panel.
- **Right click** the icon to open Prayer settings directly.
- **Middle click** the icon to refresh.
- **Refresh** fetches the current and next month for the saved coordinates and calculation settings.

The panel opens on **Today**:

- The header has the small bordered mosque brand tile, the **OmaPrayerClock** title and icon-only **Refresh** and **Prayer settings** buttons.
- One large bordered card holds the main view. Its top row shows the city, the current time there ("It's 7:00 pm in Rawalpindi") and a round pin button for location search.
- Below the countdown, both calendars sit together on their own full-width date strip, away from the location header: the Gregorian date with a small calendar glyph on the left, and the Hijri date in its own star-and-crescent accent plaque on the right. The Hijri date stands out as a distinctive detail without competing with the remaining time.
- The countdown comes first: an accented **Next prayer · Fajr** label with a slowly breathing dot, then the remaining time as the largest readout on the panel (`10:50:18 remaining`), followed by **at 5:51 am · Tomorrow**. After Isha, the next prayer is tomorrow's Fajr.
- Beside the countdown is a circular prayer-window ring. Its centre names the next prayer and its time, and its accent arc fills as the window moves from the previous prayer to the next, with a soft glow and an end marker. The arc eases forward as the countdown ticks.
- **Today** and **30 days** are compact bordered chips. **Today** shows one tile per prayer; the current prayer window is an inverted solid tile (for example, Isha at 7:00 pm), while Sunrise stays dimmed and muted.
- **30 days** replaces the tiles with a table of the next 30 days, including across a month boundary. Today's row uses the selected fill and the current prayer column is accented. Scroll inside the panel for the remaining rows.
- The footer inside the card shows the full calculation method and Asr school, the city's IANA timezone and GMT offset, the last refresh time, and data attribution.
- Loading data for a new city or method, switching between Today and 30 days, moving between panel pages and the arrival of a new next prayer each get a short fade-and-rise entrance. All durations go through `Style.duration()`, so with animations turned off or reduced motion enabled these settle instantly.

### Location search

Click the round pin button beside the city name, or the Location row in settings, to search for a city. Type at least two letters, wait for the matches and click one — or press **Enter** to take the first match. The plugin saves the display name, country, region, coordinates and IANA timezone into its entry in `~/.config/omarchy/shell.json`, then reloads the timings for that place. **Esc** or the clear button beside the field goes back.

### Settings

Open the cog in the panel header (or right-click the bar icon, or press `s`), then use the check button at the top right or **Esc** / Back to leave. Settings are grouped into **Location**, **Calculation**, **Display** and **About** sections:

| Setting | What it changes |
|---|---|
| Location | Opens city search |
| Calculation method | 22 AlAdhan conventions, from Shia Ithna-Ashari (Leva) and Karachi to Umm Al-Qura, Kemenag and JAKIM |
| Asr school | Standard (earlier Asr: Shafi, Maliki, Hanbali) or Hanafi (later Asr) |
| Time format | 12-hour (`5:51 am`) or 24-hour (`05:51`) for the local clock, next-prayer readout, tiles and table |
| Show Sunrise | Shows or hides the Sunrise tile and the Sunrise column |

Settings are written immediately through the shell's inline entry update, so `omarchy bar set` and the panel always agree. Every option is also declared in `manifest.json` under `barWidget.schema` and can be changed from a terminal:

```bash
omarchy bar set io.github.ali-farhad.omaprayerclock method '"Karachi"' --json
omarchy bar set io.github.ali-farhad.omaprayerclock school '"Standard"' --json
omarchy bar set io.github.ali-farhad.omaprayerclock timeFormat '"24-hour"' --json
omarchy bar set io.github.ali-farhad.omaprayerclock showSunrise false --json
```

### Keyboard

With the panel open:

| Key | Does |
|---|---|
| `r` | Refresh timings |
| `t` | Today view |
| `m` or `3` | 30-day view |
| `/` or `c` | Location search |
| `s` or `,` | Settings |
| `Esc` | Close search or a sub-page, then close the panel |
| `Tab` / `Shift+Tab` | Switch to the next/previous bar popup |

### IPC

The plugin answers on its own shell target, useful for keybindings:

```bash
omarchy-shell io.github.ali-farhad.omaprayerclock toggle
omarchy-shell io.github.ali-farhad.omaprayerclock open
omarchy-shell io.github.ali-farhad.omaprayerclock close
omarchy-shell io.github.ali-farhad.omaprayerclock refresh
omarchy-shell io.github.ali-farhad.omaprayerclock settings
omarchy-shell io.github.ali-farhad.omaprayerclock view today
omarchy-shell io.github.ali-farhad.omaprayerclock view month
omarchy-shell io.github.ali-farhad.omaprayerclock page settings
omarchy-shell io.github.ali-farhad.omaprayerclock page location
omarchy-shell io.github.ali-farhad.omaprayerclock page method
omarchy-shell io.github.ali-farhad.omaprayerclock status
```

## Design and motion

The panel is built around a few deliberate choices:

- **Next prayer first.** The city, its local time and the next prayer's remaining time are the first things on the card. The five daily prayers and Sunrise sit below them.
- **Remaining time is the hero.** The countdown uses the largest type on the panel, with a quiet "remaining" unit label and a plain-language line underneath: `at 5:51 am · Tomorrow`.
- **A window, not just a number.** The circular ring beside the countdown shows how far the current window has progressed from the previous prayer to the next. Its accent arc, soft halo and end marker give the panel life without flashing numbers or competing with the text.
- **Dates on their own strip.** Below the countdown, the Gregorian and Hijri dates share a full-width row separate from the city and pin button. The Islamic date is not left inside the muted caption: it gets a compact accent-tinted, star-and-crescent plaque beside the Gregorian date, so it is noticed immediately while staying secondary to the remaining time.
- **One calm accent.** Accent colour is reserved for the Hijri date plaque, the next-prayer label and dot, the ring progress, and the current column in the 30-day table. Selected chips and cards use restrained fills; the current prayer tile uses a solid inverted fill so it reads at a glance.
- **Quiet motion.** A new next prayer rises and fades in; switching between Today and 30 days or moving between panel pages gives the incoming content a short rise-and-fade (190–300 ms, `Easing.OutCubic`). The ring's progress eases on each tick, and the next-prayer dot breathes slowly. Every duration goes through `Style.duration()`, and the pulse stops when reduced motion is enabled.
- **Theme-following colours.** Colours come from `Commons.Color.popups.text`, `.accent`, `.popups.background` and `.urgent`; secondary text uses translucent foreground (`Util.alpha(foreground, 0.62 / 0.58 / 0.45)`) rather than a darker shade; surfaces use `BorderSurface`, `Style.cornerRadius` and the shared fill/border tokens.

All layout, styling and animation live in `Panel.qml`; no separate theme file is needed.

## Data and network

OmaPrayerClock has no account, API key, telemetry or bundled executable. It uses `curl` from the Omarchy desktop through `Quickshell.Io.Process` with fixed HTTPS origins, 12-second timeouts and a 256 KiB response cap:

| Purpose | Endpoint |
|---|---|
| Prayer timings | `https://api.aladhan.com/v1/calendar/YYYY/M?latitude=…&longitude=…&method=…&school=…&timezonestring=…` |
| City search | `https://geocoding-api.open-meteo.com/v1/search?name=…&count=6&language=en&format=json` |

Both calendars (current month and next month) are fetched together. The response is cached only in memory. A fetch happens when the plugin starts, when the saved location or calculation settings change, when the panel opens and the last fetch is older than `refreshMinutes` (default 30), when the calendar day changes while the panel is open, or when you press Refresh. Closing the panel stops the countdown timer; there is no background polling while it is closed. No location is detected automatically — the default is Rawalpindi until you pick another city.

All displayed strings from the remote APIs are rendered with `Text.PlainText`; lengths and counts are bounded, coordinates and times are validated in `Model.js`, and tooltip text is stripped of markup. City queries are URL-encoded and passed to `curl` as a single argv item, never through a shell.

AlAdhan returns the Gregorian date, Hijri date, timezone and full method name used in the panel. The next-prayer countdown is calculated locally from the fetched wall-clock times and the city's UTC offset, so it stays correct if you look at a city in another timezone. Offset lookups use the system's `date` with `TZ` set to the saved IANA timezone.

## Limitations

- Requires an internet connection for timings and city search; the last successful result stays visible in memory if a later refresh fails, with an "Update failed — showing earlier times" note.
- One saved location per bar widget. The widget is marked `allowMultiple: false`, so placing it twice would share one configuration.
- Timings follow the chosen calculation method and Asr school; local mosques may use a different convention or a manual adjustment. "Times may vary."
- City search labels are returned by Open-Meteo in English.
- The plugin is built for the Quattro Omarchy Shell API (it uses `KeyboardPanel`, `Translations`, `updateEntryInline` and the plugin manifest schema of Omarchy 4.6).

## Development

```bash
node --test tests/model.test.mjs          # pure model tests, offline
omarchy plugin validate .
omarchy agent look plugin . --out /tmp/omaprayerclock-bar.png
```

`Model.js` contains the offline-testable parts: settings normalization, URL construction, AlAdhan/geocoder parsing and bounds, time formatting, timezone offsets, next-prayer selection, current-prayer selection, prayer-window progress and month merging. `Panel.qml` owns the panel, processes, settings flow, animation state and IPC-facing actions; `BarWidget.qml` owns the icon, tooltip and bar integration. `i18n/en.json` holds all plugin-owned strings and is read through `qs.Commons.Translations`.

Prayer data by [AlAdhan](https://aladhan.com/prayer-times-api); city search by [Open-Meteo](https://open-meteo.com/en/docs/geocoding-api).

## License

MIT. See [LICENSE](LICENSE).
