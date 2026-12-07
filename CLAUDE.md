# Study Timer: notes for Claude Code

This repo is a small macOS app: an always-on-top Pomodoro widget with shiny Pokemon sprites, plus a menu bar countdown. Objective-C (`main.m`) hosts a web page (`index.html` for the look, `timer.js` for the logic and Pokemon). `setup.sh` does the whole install. The README has the details; this file is how to help the person in front of you.

## "Set this up for me"

1. Ask them in chat: **"Do you want Study Timer to open automatically when you log in?"** Your shell has no keyboard, so never let `setup.sh` prompt.
2. Run `./setup.sh --login yes` or `./setup.sh --login no`.
3. If it stops:
   - **Command Line Tools missing:** run `xcode-select --install`. Tell them to click Install in the window that opens and that it takes 5 to 10 minutes. When they say it's done, run setup again.
   - **macOS older than 13:** it can't run there. Say so plainly.
   - **Some sprites failed to download:** usually a network hiccup. Run setup again; it only fetches what is missing.
   - **"already exists with bundle id":** another copy is installed there. Ask before using `--force`: replacing it hides that copy's saved history.
   - **"needs approval" for Open at Login:** System Settings > General > Login Items just opened; they switch Study Timer on there.
4. Confirm it works: `"$(./build.sh --print-app)/Contents/MacOS/StudyTimer" --config` prints the app path, log path and login state, and `pgrep -x StudyTimer` shows it running. Then ask them to look:
   - the widget at the bottom right of the screen
   - a flame with a countdown in the menu bar (a full menu bar can hide it), and a tips bubble beside the widget the first time (Show Tips in the menu brings it back)
   - how to use it: drag the dots at the widget's top left to move it, and its bottom-right corner to resize it; right-clicking the widget or clicking the menu bar countdown opens the menu with the rest (sets, size, session length, Calm Scenery)
5. Do not use `sudo`, and do not install Homebrew, Xcode, Swift or anything else. The Command Line Tools are the only requirement.

## Customizing (they ask, you edit)

- **Add a Pokemon:**
  1. Find its Showdown name, the file name at `https://play.pokemonshowdown.com/sprites/ani-shiny/<name>.gif` (check it exists with `curl -sI`).
  2. Add a `MON` entry in `timer.js` in the same style as its neighbors: `src`, the colors taken from the shiny sprite, and two short lines.
  3. Add its display name to one pool in `POOLS`: `start` (fire types), `mid` (fun mix), `end` (Megas and G-Max) or `rest` (breaks).
  4. Run `./setup.sh` with no `--login` flag. It downloads the new sprite, rebuilds and restarts, and leaves Open at Login as it is.
  5. Run the self-test.
- **Change the odds:** `FAV_CHANCE` and each pool's `fav`; `MATCH_CHANCE`; `WEEKLY_SIZE`.
- **Size:** menu bar > Size (Mini 60%, Small 80%, Medium, Large) or drag the widget's corner. Mini is the default on a laptop screen, Medium with a monitor; each setup keeps its own size.
- **Change the focus length:** the widget's minus and plus buttons (15 to 120 min). The new-install default is `focusMin` in the state defaults in `timer.js`.
- **Their own sets, or Pokemon with their own art:** put them in `custom.js` (example in the README). It is never committed, so `git pull` stays clean.
- **Where the study log goes:** `STUDY_TIMER_LOG_DIR=...` (a full path) in `local.conf`, then rerun setup. Avoid Documents, Desktop and iCloud folders: macOS asks for permission there, again after every rebuild. If writing ever fails, the menu says so and the lines are kept until it works again.

## Rebuild and test fast

- Rebuild and restart: `./setup.sh` (no `--login` flag: Open at Login stays as it is), or `./build.sh` and then quit and reopen the app.
- Self-test, which must end with `CHECK_DONE 0` and print no `ERROR` lines:
  `STUDY_TIMER_INVISIBLE=1 STUDY_TIMER_SPEED=60 STUDY_TIMER_CHECK_EXIT=1 STUDY_TIMER_TEST_CMDS="1:reset,3:check,20:quit" "$(./build.sh --print-app)/Contents/MacOS/StudyTimer"`
  Test runs keep their own saved state, size and position, so they never disturb the real widget. Keep `STUDY_TIMER_INVISIBLE=1` on every test run: the person is usually using the Mac, and a test widget or menu bar item in their corner gets in the way. Leave it off only for a screenshot they asked for.
- See a specific Pokemon: add `mon=NAME` to the test commands. Capture only the widget with `screencapture -l<WINDOW_ID>` (the run prints `WINDOW_ID`).
- Text contrast:
  - small text needs 4.5:1 on its background
  - at least 2.5:1 at a swirl's brightest moment
  - every "Name: line" must fit the label

  The self-test measures all three; fix the colors or shorten the line until it passes.

## Rules

- Never commit `sprites/`, `sprites-custom/`, `study-log.jsonl` or other `*.jsonl` files, `local.conf` or `custom.js` (all are gitignored). The sprites are for personal use and are downloaded on each Mac.
- Keep it stdlib and Objective-C: no Swift, no package managers, no new dependencies.
- Keep the widget calm while focusing: new motion belongs in breaks, slow and small.
- Plain text in docs, no em dashes.
