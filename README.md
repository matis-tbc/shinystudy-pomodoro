# ShinyStudy Pomodoro

A tiny always-on-top Pomodoro widget for macOS (the app is called Study Timer), with a shiny Pokemon that changes as your session goes. Focus (15 to 120 min, 60 by default), then a 5 or 10 minute break, repeating. It shows on every desktop, even over full-screen apps, keeps a countdown in the menu bar, tracks your real focus time, and resizes.

<p align="center"><img src="docs/demo.gif" width="320" alt="The widget counting down a focus session while its shiny Pokemon changes, then a break with a night scene"></p>
<p align="center"><sub>A 25 minute focus at 20x speed: the Pokemon changes as the session goes, then the break.</sub></p>

## Quick start

You need a Mac on macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`; git needs them too). Nothing else: no Xcode, Homebrew or Swift.

```sh
git clone https://github.com/matis-tbc/shinystudy-pomodoro.git
cd shinystudy-pomodoro
./setup.sh
```

The widget appears at the bottom right, with a countdown in the menu bar, and a tips bubble beside it shows you the basics.

With [Claude Code](https://claude.com/claude-code) you can skip the commands: run `claude` in the folder and say **"set up the study timer"**. It runs the setup, fixes anything missing and checks that the widget shows up. Later you can ask it to add a Pokemon, change the lengths or move the study log.

> **About the sprites:** the Pokemon sprites come from [Pokemon Showdown](https://play.pokemonshowdown.com) and are for personal use. The setup script downloads them onto your own Mac; they are not shipped with this repo (only the demo GIF above shows a few). Pokemon is (c) Nintendo, Game Freak and The Pokemon Company. This is an unofficial fan project, not affiliated with them.

## Setup options

```sh
./setup.sh               # asks whether to open it at login
./setup.sh --login yes   # or answer up front (--login no turns it off)
```

The script checks macOS and the Command Line Tools, downloads any missing sprites, builds `~/Applications/Study Timer.app`, sets Open at Login if asked, and launches it. Run it again any time (for example after `git pull`): it skips what is done and restarts the app cleanly.

## Using it

- **Widget:** bottom right at first. Drag the dots at its top left to move it. Resize it from the menu bar (Size: Mini, Small, Medium, Large) or by dragging its bottom-right corner (60 to 140%). It starts at Mini on a laptop screen and at Medium with a monitor, remembers a size for each, and switches when you plug a monitor in or out. Below 80% (Mini) it hides the label and the focus-length row (Session Length in the menu bar sets them). It comes back where you left it (at the bottom right if that display is gone), and it is pulled back fully on screen when it opens, changes size or a display changes. The x hides it, and **Control-Option-Command-H** shows it again from any app (or hides it). Quit is at the bottom of the menu.
- **Menu:** click the countdown in the menu bar (a flame, a moon on breaks, a pause icon when paused, a walking figure when you're away), or right-click the widget: a full menu bar can hide the countdown, and the right-click menu is the same. The first time it opens, a bubble beside the widget shows the basics (Show Tips in the menu brings it back). The menu has today's total, Pause/Resume, Skip, Keep Going on a break, then the settings (Pokemon Set, Size, Session Length, Pause When Away, Calm Scenery, Open at Login), Show Tips, Open Study Log, and at the bottom Hide Widget and Quit.
- **Rotation:** a focus session has five equal slices: a fire type to start, three from the fun mix, then a finale (a Mega or a Gigantamax form). Breaks bring a sleepy one. Each part takes turns: everyone comes up once, in random order, before anyone comes up twice, and nobody shows up two sessions in a row. The favourites (Magmortar to start, Rampardos on breaks) get an extra 10% chance.
- **Sets** (menu bar > Pokemon):
  - **Weekly Mix** (the default) brings a new cast every Monday and cycles through everyone over a few weeks; **Shuffle This Week** rerolls it.
  - **Everyone**, **Classic** (the original 22) and **New Arrivals** are fixed sets.
- **Scenery:** break skies follow the time of day (morning, day, evening, night) and the season (snow, petals, fireflies, leaves). Focus stays calm on purpose. **Calm Scenery** in the menu, or macOS Reduce Motion, turns the extras off.
- **Pause When Away** (menu, 15 minutes by default, or Never): if the Mac gets no keyboard, mouse or trackpad input for that long during focus, the timer pauses where you left and stops counting. A playing video or a call counts as being there. Touch the Mac and it carries on by itself; a "still studying? count 23m" button (and a menu item) adds the time if you were working on paper. Leave it, and the time away isn't counted.
- **Time tracking:** counts real focused time (focus plus extra focus after Keep Going) per study day, 4am to 4am. Click today's total for the last 7 days. Gaps over 5 minutes (the Mac slept) are not counted, and a session that ended while the Mac slept or the app was closed starts over instead of counting as done.
- **Study log:** one JSON line per stretch of focus (pieces of at most 15 minutes) in `~/Library/Application Support/StudyTimer/study-log.jsonl`. Menu bar > Open Study Log shows it. If it can't be written, the menu says so, and the lines wait in `~/Library/Application Support/StudyTimer` until they can go in.

## Customize

- **Add a Pokemon:** find its name in [Showdown's shiny animated sprites](https://play.pokemonshowdown.com/sprites/ani-shiny/) (the file name without `.gif`). Add an entry to `MON` in `timer.js` (sprite name, colors, two short lines) and put its display name in a pool in `POOLS`. Then run `./setup.sh`, which downloads the sprite and rebuilds, and run the self-test below.
- **Odds:** `FAV_CHANCE` (and each pool's `fav`), `MATCH_CHANCE` and `WEEKLY_SIZE` at the top of `timer.js`.
- **Focus length:** the widget's minus and plus buttons; the default for new installs is `focusMin` in `timer.js`.
- **Private additions:** `custom.js` is loaded if it exists and is never committed, so `git pull` never conflicts. Use it for your own sets or for Pokemon with your own art. A set should name at least 3 in each part (start, mid, end, rest); a part with fewer uses everyone, and the self-test notes it.
  ```js
  window.CUSTOM = {
    sets: { "Starters and Naps": ["Charizard", "Infernape", "Blaziken", "Pikachu", "Eevee", "Mew", "G-Max Charizard",
            "G-Max Pikachu", "Mega Gengar", "Snorlax", "Wooper", "Chansey"] },
    mon: { "My Pokemon": { file: "sprites-custom/mine.png", accent: "#ff8a2b", accent2: "#ffe9cf", bg1: "#6b5e5e", bg2: "#1c1416",
           sw1: "rgba(247,128,17,.5)", sw2: "rgba(255,90,70,.35)", ink: "#2a1205", lines: ["line one", "line two"] } },
    pools: { end: ["My Pokemon"] },
  };
  ```
- **This Mac's settings:** an optional `local.conf` (never committed) with `STUDY_TIMER_APP_DIR`, `STUDY_TIMER_APP_NAME`, `STUDY_TIMER_BUNDLE_ID` or `STUDY_TIMER_LOG_DIR` lines (full paths), for example `STUDY_TIMER_LOG_DIR=~/study`. A log folder in Documents, Desktop or iCloud makes macOS ask for permission, again after every rebuild.

## Develop

- **Source:** `index.html` (the look), `timer.js` (logic, Pokemon, themes, scenery, self-test), `main.m` (window, menu bar, log file, login item, resizing), `build.sh`, `setup.sh`. Objective-C, not Swift, so it builds with only the Command Line Tools.
- **Rebuild and restart:** `./setup.sh` (or `./build.sh`, then quit from the menu and reopen).
- **Command line:** `"$HOME/Applications/Study Timer.app/Contents/MacOS/StudyTimer" --config` shows the app, bundle id, log path and login state; `--login on|off|status` sets Open at Login.
- **Fast test:** a minute lasts a second; test runs keep their own saved state (and start at 100% in the default spot) and log to `$TMPDIR/study-timer-test-log.jsonl`. Add `STUDY_TIMER_INVISIBLE=1` to keep the widget and menu bar item off screen while you work.
  ```sh
  STUDY_TIMER_SPEED=60 STUDY_TIMER_TEST_CMDS="2:mon=Pikachu,6:break,7:scene=night,12:quit" \
    "$HOME/Applications/Study Timer.app/Contents/MacOS/StudyTimer"
  ```
  `STUDY_TIMER_TEST_CMDS` runs commands at those seconds:
  - controls: `play`, `skip`, `keep`, `newfocus`, `break`, `hist`, `done`, `flush`, `hide`, `show`, `quit`
  - choices: `set=NAME`, `shuffle`, `calm`, `scale=0.7`, `focus=45`, `breakmin=5`, `away=15` (0 is Never)
  - away: `idle=SECONDS` (pretend the Mac has had no input that long; test runs ignore the real idle time), `countaway`, `idlecheck` (prints the real idle time)
  - test only: `mon=NAME` (pin a Pokemon), `scene=morning|day|evening|night`, `season=winter|spring|summer|fall`, `reset` (fresh test state), `check`, `tips` and `closetips` (the tips bubble), `rightclick` (prints the menu)

  The output prints `WINDOW_ID`, so `screencapture -l<WINDOW_ID> shot.png` captures only the widget.
- **Self-test:** `STUDY_TIMER_INVISIBLE=1 STUDY_TIMER_SPEED=60 STUDY_TIMER_CHECK_EXIT=1 STUDY_TIMER_TEST_CMDS="1:reset,3:check,30:quit" "<app>/Contents/MacOS/StudyTimer"`. It checks sprites, names, sets, text contrast on every theme and sky, and labels that would get cut off. It prints `CHECK` lines and exits 0 only when nothing is wrong; a run that never finishes exits 1. Script errors print as `ERROR` lines.

## Contributing

Issues and pull requests are welcome. Before opening one, run the self-test above and make sure it prints `CHECK_DONE 0`, and keep the project buildable with only the Command Line Tools (no package managers, no Xcode project). Never commit sprites: `setup.sh` downloads them on each Mac.

## License

MIT for the code (see `LICENSE`). It does not cover the Pokemon sprites or names.
