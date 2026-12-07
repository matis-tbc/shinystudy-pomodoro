#!/bin/zsh
# Builds "Study Timer.app" from main.m, index.html and timer.js.
# Settings, highest priority first: environment variables, then local.conf (optional, never committed), then defaults.
#   STUDY_TIMER_APP_DIR    where the app goes            (default ~/Applications)
#   STUDY_TIMER_APP_NAME   the app's name                (default Study Timer)
#   STUDY_TIMER_BUNDLE_ID  macOS bundle id; the timer's saved state and login item belong to it (default local.studytimer)
#   STUDY_TIMER_LOG_DIR    folder for study-log.jsonl    (default ~/Library/Application Support/StudyTimer)
#   STUDY_TIMER_FORCE=1    replace an existing app even if its bundle id differs
# ./build.sh --print-app prints where the app goes and exits.
set -euo pipefail
cd "$(dirname "$0")"

setopt extendedglob
typeset -A conf
if [[ -f local.conf ]]; then   # KEY=VALUE lines; spaces around either side, quotes, "# comments" and Windows line ends are fine
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"; line="${line##[[:space:]]#}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" != *=* ]]; then echo "build.sh: local.conf: ignoring a line without '=': $line" >&2; continue; fi
    k="${line%%=*}"; v="${line#*=}"
    k="${k%%[[:space:]]#}"; v="${v##[[:space:]]#}"
    if [[ "$v" == \"*\"* || "$v" == \'*\'* ]]; then q="${v[1]}"; v="${v[2,-1]}"; v="${v%%$q*}"   # quoted: what's inside, # included
    else v="${v%%[[:space:]]##\#*}"; v="${v%%[[:space:]]#}"; fi
    if [[ "$v" == [\"\']* || "$v" == *[\"\'] ]]; then echo "build.sh: local.conf: unmatched quote in $k" >&2; exit 1; fi
    case "$k" in
      STUDY_TIMER_APP_DIR|STUDY_TIMER_APP_NAME|STUDY_TIMER_BUNDLE_ID|STUDY_TIMER_LOG_DIR) conf[$k]="$v" ;;
      *) echo "build.sh: local.conf: unknown setting $k (ignored)" >&2 ;;
    esac
  done < local.conf
fi
setting() {   # setting NAME DEFAULT
  local env_value="${(P)1:-}"
  if [[ -n "$env_value" ]]; then print -r -- "$env_value"
  elif [[ -n "${conf[$1]:-}" ]]; then print -r -- "${conf[$1]}"
  else print -r -- "$2"; fi
}
APP_DIR=$(setting STUDY_TIMER_APP_DIR "$HOME/Applications")
APP_NAME=$(setting STUDY_TIMER_APP_NAME "Study Timer")
BUNDLE_ID=$(setting STUDY_TIMER_BUNDLE_ID "local.studytimer")
LOG_DIR=$(setting STUDY_TIMER_LOG_DIR "~/Library/Application Support/StudyTimer")
APP_DIR="${APP_DIR/#\~/$HOME}"; APP_DIR="${APP_DIR/#\$HOME/$HOME}"
LOG_DIR="${LOG_DIR/#\$HOME/~}"   # kept with ~ (the app expands it), so the same build works for any user name
if [[ "$APP_DIR" != /* ]]; then echo "build.sh: STUDY_TIMER_APP_DIR must be a full path (starting with / or ~): $APP_DIR" >&2; exit 1; fi
if [[ "$LOG_DIR" != [/~]* ]]; then echo "build.sh: STUDY_TIMER_LOG_DIR must be a full path (starting with / or ~): $LOG_DIR" >&2; exit 1; fi
if [[ ! "$BUNDLE_ID" =~ '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$' ]]; then
  echo "build.sh: the bundle id must be dot-separated parts of letters, digits and dashes, like local.studytimer: $BUNDLE_ID" >&2; exit 1
fi

APP="$APP_DIR/$APP_NAME.app"
RES="$APP/Contents/Resources"
# Never silently replace a different install: its saved history belongs to its own bundle id.
if [[ -f "$APP/Contents/Info.plist" ]]; then
  existing=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist" 2>/dev/null || true)
  if [[ -n "$existing" && "$existing" != "$BUNDLE_ID" && "${STUDY_TIMER_FORCE:-}" != "1" ]]; then
    echo "build.sh: $APP already exists with bundle id $existing, not $BUNDLE_ID." >&2
    echo "  Replacing it would make its saved history look gone. Use a different STUDY_TIMER_APP_DIR or STUDY_TIMER_APP_NAME," >&2
    echo "  set STUDY_TIMER_BUNDLE_ID=$existing (for example in local.conf), or rerun with STUDY_TIMER_FORCE=1." >&2
    exit 1
  fi
  old_log=$(/usr/libexec/PlistBuddy -c "Print :StudyTimerLogDir" "$APP/Contents/Info.plist" 2>/dev/null || true)
  if [[ "${1:-}" != "--print-app" && -n "$old_log" && "$old_log" != "$LOG_DIR" ]]; then
    echo "build.sh: note: the study log moves from $old_log to $LOG_DIR (the old file stays where it is)" >&2
  fi
fi
if [[ "${1:-}" == "--print-app" ]]; then print -r -- "$APP"; exit 0; fi   # setup.sh asks where the app goes
mkdir -p "$APP/Contents/MacOS" "$RES"
BIN="$APP/Contents/MacOS/StudyTimer"   # compiled next to the old one first: a failed compile leaves the app as it was
trap 'rm -f "$BIN.new"' EXIT
clang -fobjc-arc -O2 -mmacosx-version-min=13.0 -o "$BIN.new" main.m \
  -framework Cocoa -framework WebKit -framework ServiceManagement -framework IOKit -framework Carbon
cp index.html timer.js "$RES/"
rm -f "$RES/custom.js"; [[ -f custom.js ]] && cp custom.js "$RES/"
rm -rf "$RES/sprites" "$RES/sprites-custom"
mkdir -p "$RES/sprites"
if [[ -d sprites ]] && [[ -n "$(ls sprites 2>/dev/null)" ]]; then cp -R sprites/ "$RES/sprites/"
else echo "build.sh: warning: sprites/ is empty, run ./setup.sh to download them" >&2; fi
[[ -d sprites-custom ]] && cp -R sprites-custom "$RES/sprites-custom"

PLIST="$APP/Contents/Info.plist.new"   # finished in full, then moved into place, so the app never has a half-written one
cat > "$PLIST" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Study Timer</string>
  <key>CFBundleIdentifier</key><string>local.studytimer</string>
  <key>CFBundleExecutable</key><string>StudyTimer</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>3.0</string>
  <key>CFBundleVersion</key><string>3.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>StudyTimerLogDir</key><string></string>
</dict></plist>
PLIST
plutil -replace CFBundleName -string "$APP_NAME" "$PLIST"
plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$PLIST"
plutil -replace StudyTimerLogDir -string "$LOG_DIR" "$PLIST"
mv -f "$PLIST" "$APP/Contents/Info.plist"
mv -f "$BIN.new" "$BIN"
codesign --force -s - "$APP" >/dev/null 2>&1 || echo "build.sh: warning: ad-hoc codesign failed (the app still runs)" >&2
echo "built: $APP"
