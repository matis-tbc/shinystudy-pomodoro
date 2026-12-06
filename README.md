# Study Timer

A tiny always-on-top Pomodoro widget for macOS, with a shiny Pokemon that changes as your session goes. Focus (15 to 120 min, 60 by default), then a 5 or 10 minute break, repeating. It shows on every desktop, even over full-screen apps, keeps a countdown in the menu bar, tracks your real focus time, and resizes.

## Quick start

You need a Mac on macOS 13 or later, the Xcode Command Line Tools (`xcode-select --install`; git needs them too) and [Claude Code](https://claude.com/claude-code).

```sh
git clone https://github.com/matis-tbc/study-timer.git
cd study-timer
claude
```

Then tell Claude: **"set up the study timer"**. It runs the setup script, fixes anything missing, launches the app and checks that the widget shows up.

> **About the sprites:** the Pokemon sprites come from [Pokemon Showdown](https://play.pokemonshowdown.com) and are for personal use. The setup script downloads them onto your own Mac; they are never stored in or shipped with this repo. Pokemon is (c) Nintendo, Game Freak and The Pokemon Company. This is an unofficial fan project, not affiliated with them.

## Manual setup

```sh
./setup.sh               # asks whether to open it at login
./setup.sh --login yes   # or answer up front (--login no turns it off)
```

The script checks macOS and the Command Line Tools, downloads any missing sprites, builds `~/Applications/Study Timer.app`, sets Open at Login if asked, and launches it. Run it again any time (for example after `git pull`): it skips what is done and restarts the app cleanly.

## Using it

- **Widget:** bottom right at first. Drag the dots at its top left to move it, and drag its bottom-right corner to resize it (60 to 140%). Below 80% it hides the label and the focus-length row. The x only hides it; quit from the menu bar.
- **Menu bar:** a flame and the countdown (a moon on breaks, a pause icon when paused). The menu has today's total, pause/resume, skip, keep going on a break, Pokemon sets, Size, Calm Scenery, show/hide, Open at Login, Open Study Log and Quit.
- **Rotation:** a focus session has five equal slices: a fire type to start (Magmortar 30% of the time), three from the fun mix, then a finale (a Mega or a Gigantamax form). Breaks bring a sleepy one (Rampardos 30%).
- **Sets** (menu bar > Pokemon):
  - **Weekly Mix** (the default) brings a new cast every Monday and cycles through everyone over a few weeks; **Shuffle This Week** rerolls it.
  - **Everyone**, **Classic** (the original 22) and **New Arrivals** are fixed sets.
- **Scenery:** break skies follow the time of day (morning, day, evening, night) and the season (snow, petals, fireflies, leaves). Focus stays calm on purpose. **Calm Scenery** in the menu, or macOS Reduce Motion, turns the extras off.
- **Time tracking:** counts real focused time (focus plus "keep going" overtime) per study day, 4am to 4am. Click today's total for the last 7 days. Gaps over 5 minutes (the Mac slept) are not counted.
- **Study log:** one JSON line per stretch of focus (pieces of at most 15 minutes) in `~/Library/Application Support/StudyTimer/study-log.jsonl`. Menu bar > Open Study Log shows it.

## Customize

- **Add a Pokemon:** find its name in [Showdown's shiny animated sprites](https://play.pokemonshowdown.com/sprites/ani-shiny/) (the file name without `.gif`). Add an entry to `MON` in `timer.js` (sprite name, colors, two short lines) and put its display name in a pool in `POOLS`. Then run `./setup.sh`, which downloads the sprite and rebuilds, and run the self-test below.
- **Odds:** `FAV_CHANCE` (and each pool's `fav`), `MATCH_CHANCE` and `WEEKLY_SIZE` at the top of `timer.js`.
- **Focus length:** the widget's minus and plus buttons; the default for new installs is `focusMin` in `timer.js`.
- **Private additions:** `custom.js` is loaded if it exists and is never committed, so `git pull` never conflicts. Use it for your own sets or for Pokemon with your own art:
  ```js
  window.CUSTOM = {
    sets: { "Fire Only": ["Magmortar", "Charizard", "Infernape"] },
    mon: { "My Pokemon": { file: "sprites-custom/mine.png", accent: "#ff8a2b", accent2: "#ffe9cf", bg1: "#6b5e5e", bg2: "#1c1416",
           sw1: "rgba(247,128,17,.5)", sw2: "rgba(255,90,70,.35)", ink: "#2a1205", lines: ["line one", "line two"] } },
    pools: { end: ["My Pokemon"] },
  };
  ```
- **This Mac's settings:** an optional `local.conf` (never committed) with `STUDY_TIMER_APP_DIR`, `STUDY_TIMER_APP_NAME`, `STUDY_TIMER_BUNDLE_ID` or `STUDY_TIMER_LOG_DIR` lines, for example `STUDY_TIMER_LOG_DIR=~/Documents/study`.

## Develop

- **Source:** `index.html` (the look), `timer.js` (logic, Pokemon, themes, scenery, self-test), `main.m` (window, menu bar, log file, login item, resizing), `build.sh`, `setup.sh`. Objective-C, not Swift, so it builds with only the Command Line Tools.
- **Rebuild and restart:** `./setup.sh` (or `./build.sh`, then quit from the menu and reopen).
- **Command line:** `"$HOME/Applications/Study Timer.app/Contents/MacOS/StudyTimer" --config` shows the app, bundle id, log path and login state; `--login on|off|status` sets Open at Login.
- **Fast test:** a minute lasts a second; test runs keep their own saved state and log to `$TMPDIR/study-timer-test-log.jsonl`.
  ```sh
  STUDY_TIMER_SPEED=60 STUDY_TIMER_TEST_CMDS="2:mon=Pikachu,6:break,7:scene=night,12:quit" \
    "$HOME/Applications/Study Timer.app/Contents/MacOS/StudyTimer"
  ```
  `STUDY_TIMER_TEST_CMDS` runs commands at those seconds:
  - controls: `play`, `skip`, `keep`, `newfocus`, `break`, `hist`, `done`, `flush`, `hide`, `show`, `quit`
  - choices: `set=NAME`, `shuffle`, `calm`, `scale=0.7`
  - test only: `mon=NAME` (pin a Pokemon), `scene=morning|day|evening|night`, `season=winter|spring|summer|fall`, `reset` (fresh test state), `check`

  The output prints `WINDOW_ID`, so `screencapture -l<WINDOW_ID> shot.png` captures only the widget.
- **Self-test:** `STUDY_TIMER_SPEED=60 STUDY_TIMER_CHECK_EXIT=1 STUDY_TIMER_TEST_CMDS="1:reset,3:check" "<app>/Contents/MacOS/StudyTimer"`. It checks sprites, names, sets, text contrast on every theme and sky, and labels that would get cut off. It prints `CHECK` lines and exits 0 only when nothing is wrong. Script errors print as `ERROR` lines.

## License

MIT for the code (see `LICENSE`). It does not cover the Pokemon sprites or names.
