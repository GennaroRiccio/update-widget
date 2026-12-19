# Updater Widget

An Omarchy bar-widget that reviews pending updates before you run them. It
checks three sources at once and shows you what is about to be updated, then
runs the full Omarchy update flow only after you confirm.

![widget kind](https://img.shields.io/badge/kind-bar--widget-blue)

## Screenshots

![bar widget](./images/bar.png)

![update panel](./images/update.png)

![search installed apps](./images/search.png)

## Features

- Bar icon with a live badge showing how many updates are pending.
- Opens a panel in the top-right corner listing pending updates grouped by
  source:
  - **Omarchy** (`omarchy-update-available`)
  - **System** (`checkupdates`, falls back to `pacman -Qu`)
  - **AUR** (`yay -Qua`, only when foreign packages are installed)
- **Selective updates**: checkboxes to choose which category to update
  (Omarchy, System, AUR). Runs only the selected ones.
- **Download size estimates** in MB for System updates (shown in the hero detail).
- **Desktop notifications** (critical urgency) when updates are found.
- **Update now** button that launches
  `omarchy-launch-floating-terminal-with-presentation omarchy-update`, so you
  still get the confirmation step before anything is applied.
- **Search field** to look up any installed app (from `pacman -Q`) by name,
  with live filtering, keyboard navigation of the results, and version
  display.
- **Paginated lists** (15 items per page) for Omarchy, System, and AUR sections
  to handle large update lists smoothly.
- Full keyboard navigation (mouse or keyboard cursor), refresh button, and
  IPC control.
- Automatic background refresh (configurable interval, 15 minutes by default).
- Shows last refresh time and update count breakdown in the hero.
- Adopts Omarchy's active foreground, muted, urgent, background, and font values
  for bar and panel text. The widget also provides explicit contrast fallbacks,
  so its text remains legible when a theme preview or custom palette omits one
  of those values.
- Reads the installed version from `manifest.json` and displays it in the
  bar tooltip.

## Requirements

- Omarchy with a running shell (tested on `4.0.0.alpha`)
- `python3` (used by the collector script to build the JSON payload)
- `checkupdates` (from `pacman-contrib`) or `pacman`
- `yay` (for AUR updates)
- Omarchy shell theme values (`foreground`, `muted`, `urgent`, `background`, and
  font family); safe contrast fallbacks are built into the widget

## Installation

The plugin is developed in this directory and installed by copying it into
Omarchy's user plugin folder.

1. Copy the plugin files:

   ```sh
   mkdir -p ~/.config/omarchy/plugins/gennaro.updater
   cp manifest.json Updater.qml collect-updates.sh \
     ~/.config/omarchy/plugins/gennaro.updater/
   ```

2. (Optional) Validate the plugin:

   ```sh
   omarchy plugin validate ~/.config/omarchy/plugins/gennaro.updater
   ```

3. Enable it and place it on the right side of the bar (top-right corner):

   ```sh
   omarchy plugin enable gennaro.updater --section right
   ```

4. Reload the shell so the widget appears:

   ```sh
   omarchy-restart-shell
   ```

   > Note: `omarchy-refresh-shell` rewrites `shell.json` back to Omarchy
   > defaults and can drop your custom bar layout, plugins, and widgets. Prefer
   > `omarchy-restart-shell` (or the plugin rescan via IPC) after installing.

## Usage

- Left-click the bar icon: open/close the update panel.
- Right-click (or middle-click): force a refresh.
- **Selective updates**: toggle checkboxes to choose which sources to update
  (Omarchy, System, AUR). Only checked sources will be updated when you click
  "Update now".
- **Update now**: runs the update flow for selected categories; Omarchy's
  confirmation dialog still runs first.
- **Search installed apps**: click the search field (or press `Enter` on it
  with the keyboard cursor) and type a name. Results filter live, show the
  installed version, and can be navigated with `Down`/`Up`. `Esc` leaves the
  field and returns to panel navigation.
- **Notifications**: when new updates are found, a desktop notification appears
  with the count and total download size (if available).
- Keyboard: arrows to navigate, `Enter` to activate, `Esc` to close,
  `r` to refresh, `u` to update.

### IPC

The widget registers an `IpcHandler` under the target `gennaro.updater`:

```sh
omarchy shell gennaro.updater toggle     # open/close the panel
omarchy shell gennaro.updater refresh    # force a rescan
omarchy shell gennaro.updater update     # start the update flow
omarchy shell gennaro.updater query      # print the current state as JSON
```

## Configuration

The refresh interval can be set per-widget in the Omarchy settings under the
widget's entry:

- `refreshIntervalSec` — seconds between automatic rescans (default `900`,
  clamped to a minimum of `60`).

You can also edit the inline entry in `~/.config/omarchy/shell.json`:

```json
{
  "id": "gennaro.updater",
  "refreshIntervalSec": 1800
}
```

## Updating the widget

After changing the QML or the collector script, copy the files again and
restart the shell:

```sh
cp manifest.json Updater.qml collect-updates.sh \
  ~/.config/omarchy/plugins/gennaro.updater/
omarchy-restart-shell
```

## Uninstall

```sh
omarchy plugin disable gennaro.updater
rm -rf ~/.config/omarchy/plugins/gennaro.updater
omarchy-restart-shell
```

If you want the widget gone from the bar too, remove its entry from the
`right` array in `~/.config/omarchy/shell.json`.

## How it works

`collect-updates.sh` runs the three update checks plus `pacman -Q` for the
installed-app list and `pacman -Sp --print-format '%s'` to calculate download
sizes for System updates. It converts each output into a structured JSON
document (parsing `name oldver -> newver` lines into `{ name, old, new }` objects,
`name version` lines into `{ name, version }` objects, and summing package sizes
into `repoSizeMB`), and prints it to stdout. `Updater.qml` runs the script
through a `Process` + `StdioCollector`, parses the JSON, and drives the badge,
the panel sections, the search filter, the selective checkboxes, the size
display, desktop notifications, and the cursor model from it. "Omarchy is up to
date" lines are filtered out so the widget only reports real pending updates.
Search results are computed client-side (case-insensitive substring match on the
package name, first 50 matches shown) so typing is instant. Lists are paginated
at 15 items per page to keep the panel scrollable and responsive.

The widget follows the active Omarchy theme instead of guessing light/dark mode
from Qt: bar text uses the bar foreground, urgent and font values; panel text
uses Omarchy's global foreground and muted colors. Explicit foreground,
background, urgent, font, and contrast fallbacks keep text visible in themes or
previews that do not expose every token. The tooltip version is loaded
asynchronously from the adjacent `manifest.json`, not hardcoded in the panel.

## Troubleshooting

- The panel shows **up to date** even right after an install: the system is
  currently up to date; the widget still lists nothing until an update is
  actually pending.
- AUR section is empty although AUR packages exist: the collector only queries
  `yay` when `pacman -Qem` reports foreign packages, and skips it otherwise.
- The bar icon does not appear after enabling: run
  `omarchy plugin list` to confirm the plugin is `enabled`, then restart the
  shell.
- Text is hard to read after switching theme: restart the shell with
  `omarchy-restart-shell` so Omarchy rebuilds the bar and panel color values;
  the widget's built-in fallbacks remain active for missing theme tokens.
