#!/bin/zsh
# One-step setup for Study Timer: checks this Mac, downloads the Pokemon sprites, builds and installs the app,
# sets Open at Login if asked, and launches it. Safe to run again: it skips what is already done.
#
#   ./setup.sh                  install to ~/Applications/Study Timer.app (a terminal asks about Open at Login)
#   ./setup.sh --login yes      also open it at login   (--login no turns that off)
#   ./setup.sh --no-launch      build and install, don't launch
# For a second copy or a test install: --app-dir DIR  --app-name NAME  --bundle-id ID  --log-dir DIR  --force
set -u
cd "$(dirname "$0")"
LOGIN="" LAUNCH=1
while (( $# )); do
  case "$1" in
    --login) LOGIN="${2:-}"; [[ -n "$LOGIN" ]] || { print -u2 "setup.sh: --login takes yes or no"; exit 2; }; shift ;;
    --no-launch) LAUNCH=0 ;;
    --app-dir) export STUDY_TIMER_APP_DIR="${2:?}"; shift ;;
    --app-name) export STUDY_TIMER_APP_NAME="${2:?}"; shift ;;
    --bundle-id) export STUDY_TIMER_BUNDLE_ID="${2:?}"; shift ;;
    --log-dir) export STUDY_TIMER_LOG_DIR="${2:?}"; shift ;;
    --force) export STUDY_TIMER_FORCE=1 ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) print -u2 "setup.sh: unknown option $1 (try ./setup.sh --help)"; exit 2 ;;
  esac
  shift
done
case "$LOGIN" in ""|yes|no) ;; *) print -u2 "setup.sh: --login takes yes or no"; exit 2 ;; esac
say() { print -r -- "==> $*"; }
fail() { print -ru2 -- "setup.sh: $*"; exit 1; }

# 1. A Mac with macOS 13 or later (Open at Login needs it).
[[ "$(uname -s)" == Darwin ]] || fail "Study Timer is a macOS app, and this computer isn't a Mac."
(( $(sw_vers -productVersion | cut -d. -f1) >= 13 )) || fail "Study Timer needs macOS 13 (Ventura) or later; this Mac has $(sw_vers -productVersion)."

# 2. The Xcode Command Line Tools (for clang). Checked with xcode-select only: calling clang without them pops an installer.
if ! dev_dir=$(xcode-select -p 2>/dev/null) || [[ ! -d "$dev_dir" ]]; then
  fail "the Xcode Command Line Tools are missing. Run:
    xcode-select --install
  click Install in the window that opens (it takes about 5 to 10 minutes), then run ./setup.sh again."
fi
say "macOS $(sw_vers -productVersion) and the Command Line Tools: OK"

# 3. Sprites: every src: "name" in timer.js, from Pokemon Showdown's shiny animated set. Existing files are kept.
mkdir -p sprites
names=(${(u)${(f)"$(grep -o 'src: "[a-z0-9-]*"' timer.js | sed 's/^src: "//; s/"$//')"}})
need=(); for n in $names; do [[ -s "sprites/$n.gif" ]] || need+=("$n"); done
if (( ${#need} == 0 )); then
  say "Sprites: all ${#names} are here"
else
  say "Downloading ${#need} of ${#names} Pokemon sprites from Pokemon Showdown (for personal use; they stay on this Mac)"
  failed=()
  for n in $need; do
    part="sprites/.$n.gif.part"
    if curl -sSfL --connect-timeout 10 --max-time 60 --retry 2 -o "$part" "https://play.pokemonshowdown.com/sprites/ani-shiny/$n.gif" 2>/dev/null \
       && [[ "$(head -c 4 "$part")" == GIF8 ]]; then mv -f "$part" "sprites/$n.gif"
    else rm -f "$part"; failed+=("$n"); fi
  done
  if (( ${#failed} )); then say "Couldn't download: ${failed[*]}. The app still runs; run ./setup.sh again later to retry."
  else say "Sprites: done"; fi
fi

# 4. Where the app goes (same settings as build.sh), and a running copy of exactly that app.
APP=$(./build.sh --print-app) || fail "couldn't read the build settings"
EXE="$APP/Contents/MacOS/StudyTimer"
ours() {   # PIDs of StudyTimer processes running from this exact app (other copies are never touched)
  local want p c; want=$(realpath "$EXE" 2>/dev/null) || return 0
  for p in $(pgrep -U "$UID" -x StudyTimer); do c=$(ps -o comm= -p $p 2>/dev/null); [[ -n "$c" && "$(realpath "$c" 2>/dev/null)" == "$want" ]] && print $p; done
}
was_running=0; pids=($(ours))
if (( ${#pids} )); then
  was_running=1
  say "Quitting the running Study Timer first (it saves the current stretch to the log)"
  kill -TERM $pids
  for i in {1..50}; do [[ -z "$(ours)" ]] && break; sleep 0.1; done
  [[ -z "$(ours)" ]] || fail "Study Timer didn't quit within 5 seconds. Quit it from its menu (right-click the widget), then run ./setup.sh again."
fi

# 5. Build and install. If the build fails, the copy that was running is reopened (build.sh compiles before it changes
#    anything, so a failed compile leaves that copy as it was).
if ! ./build.sh; then
  (( was_running )) && [[ -x "$EXE" ]] && open "$APP"
  fail "the build failed (see the messages above)"
fi

# 6. Open at Login: only when asked (a rerun with no flag leaves it as it is).
login_status() { "$EXE" --login status 2>/dev/null | sed 's/^open_at_login: //'; }
if [[ -z "$LOGIN" && -t 0 && -t 1 && "$(login_status)" != on ]]; then
  read -r "answer?Open Study Timer automatically when you log in? [y/N] "
  [[ "$answer" == [yY]* ]] && LOGIN=yes || LOGIN=no
fi
case "$LOGIN" in
  yes) "$EXE" --login on >/dev/null 2>&1; s=$(login_status)
       [[ "$s" == on ]] && say "Open at Login: on" || say "Open at Login: $s (System Settings just opened; switch Study Timer on there)" ;;
  no)  "$EXE" --login off >/dev/null 2>&1; say "Open at Login: off" ;;
  *)   say "Open at Login: $(login_status). Change it any time from its menu (right-click the widget) > Open at Login." ;;
esac

# 7. Launch, and say where to look.
if (( LAUNCH )); then
  open "$APP" || fail "couldn't open $APP"
  for i in {1..50}; do [[ -n "$(ours)" ]] && break; sleep 0.1; done
  if [[ -n "$(ours)" ]]; then
    say "Study Timer is running. The widget is at the bottom right of the screen (drag its top-left dots to move it, its"
    say "bottom-right corner to resize it). Right-click it, or click its countdown in the menu bar, for the menu."
  else
    say "Study Timer didn't show up yet. Open it with Spotlight: $(basename "$APP" .app)"
  fi
fi
"$EXE" --config | sed 's/^/    /'
