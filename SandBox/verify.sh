#!/usr/bin/env bash
# Ew Brother Ew: one-shot check on the EC2 build machine.
#
#   bash SandBox/verify.sh            run every check and build the release APK
#   bash SandBox/verify.sh --clean    remove only the build output this script makes
#                                     (run it AFTER you have downloaded the APK)
#
# Run from anywhere; it finds the project from its own location. Needs the EC2 setup from
# SandBox/BUILD_ON_EC2.md (steps 2-7). It installs nothing, never touches tracked files,
# never deletes the signing key, and keeps going after a failure so you see every result.
# Paste the whole output (or just the SUMMARY) back into the chat.

set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOGS="$HOME/ew-verify-logs"
APK="$ROOT/build/app/outputs/flutter-apk/app-release.apk"

WANT_FLUTTER="3.47.9"
WANT_DART="3.13.7"
WANT_AGP="9.1.0"
WANT_KOTLIN="2.4.0"
WANT_JAVA="17"
BUILD_TOOLS="36.0.0"

# ------------------------------------------------------------------ cleanup mode
if [ "${1:-}" = "--clean" ]; then
  echo "Removing build output in $ROOT (source, keys and SDKs are kept):"
  # Explicit paths only. Never 'git clean': key.properties is git-ignored and would be deleted.
  for p in build .dart_tool android/.gradle android/.kotlin android/app/.cxx; do
    if [ -e "$ROOT/$p" ]; then rm -rf "${ROOT:?}/$p" && echo "  removed $p"; fi
  done
  if [ -d "$LOGS" ]; then rm -rf "$LOGS" && echo "  removed $LOGS"; fi
  echo "Done. Kept: android/key.properties, ~/ew-keys/, ~/flutter, ~/android-sdk."
  echo "To remove the SDKs as well, follow BUILD_ON_EC2.md step 10."
  exit 0
fi

# ------------------------------------------------------------------ helpers
PASS=0; FAIL=0; WARN=0; SKIP=0
RESULTS=()

if [ -t 1 ]; then G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; D=$'\e[2m'; N=$'\e[0m'; else G=; R=; Y=; D=; N=; fi

ok()   { PASS=$((PASS+1)); RESULTS+=("PASS  $1"); echo "${G}[PASS]${N} $1"; }
bad()  { FAIL=$((FAIL+1)); RESULTS+=("FAIL  $1"); echo "${R}[FAIL]${N} $1"; }
warn() { WARN=$((WARN+1)); RESULTS+=("WARN  $1"); echo "${Y}[WARN]${N} $1"; }
skip() { SKIP=$((SKIP+1)); RESULTS+=("SKIP  $1"); echo "${D}[SKIP]${N} $1"; }
step() { echo; echo "== $1"; }

# Run a command, log everything to $LOGS/<name>.log, show the last lines if it fails.
run() {
  local name="$1"; shift
  local log="$LOGS/$name.log"
  if "$@" >"$log" 2>&1; then return 0; fi
  echo "${D}--- last 40 lines of $log ---${N}"
  tail -n 40 "$log"
  echo "${D}--- end ---${N}"
  return 1
}

mkdir -p "$LOGS"
cd "$ROOT" || { echo "Project not found at $ROOT"; exit 1; }
[ -f "$HOME/ew-env.sh" ] && source "$HOME/ew-env.sh"

echo "Ew Brother Ew verify  $(date '+%Y-%m-%d %H:%M:%S')"
echo "Project: $ROOT"
echo "Commit:  $(git rev-parse --short HEAD 2>/dev/null || echo '?')  $(git log -1 --format=%s 2>/dev/null)"
echo "Logs:    $LOGS"

# ------------------------------------------------------------------ 1. tools
step "1. Tools and pinned versions"
if command -v flutter >/dev/null 2>&1; then
  FV="$(flutter --version 2>/dev/null | head -1)"
  DV="$(dart --version 2>&1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
  [[ "$FV" == *"Flutter $WANT_FLUTTER "* ]] && ok "Flutter $WANT_FLUTTER" || bad "Flutter is '$FV', want $WANT_FLUTTER"
  [ "$DV" = "$WANT_DART" ] && ok "Dart $WANT_DART" || bad "Dart is $DV, want $WANT_DART"
else
  bad "flutter not on PATH (run: source ~/ew-env.sh)"
fi
JV="$(java -version 2>&1 | head -1)"
[[ "$JV" == *"\"$WANT_JAVA."* || "$JV" == *" $WANT_JAVA."* ]] && ok "Java $WANT_JAVA" || bad "Java is '$JV', want $WANT_JAVA"
grep -q "com.android.application\") version \"$WANT_AGP\"" android/settings.gradle.kts \
  && ok "AGP $WANT_AGP pinned" || bad "AGP is not $WANT_AGP in android/settings.gradle.kts"
grep -q "org.jetbrains.kotlin.android\") version \"$WANT_KOTLIN\"" android/settings.gradle.kts \
  && ok "Kotlin $WANT_KOTLIN pinned" || bad "Kotlin is not $WANT_KOTLIN in android/settings.gradle.kts"
[ -n "${ANDROID_HOME:-}" ] && [ -x "$ANDROID_HOME/build-tools/$BUILD_TOOLS/apksigner" ] \
  && ok "Android build-tools $BUILD_TOOLS" || bad "Android build-tools $BUILD_TOOLS missing (ANDROID_HOME=${ANDROID_HOME:-unset})"

# ------------------------------------------------------------------ 2. secrets
step "2. Signing secrets are not in git"
TRACKED="$(git ls-files | grep -E '(^|/)key\.properties$|\.jks$|\.keystore$' || true)"
[ -z "$TRACKED" ] && ok "No key.properties / .jks / .keystore tracked" || bad "Tracked secret files: $TRACKED"
HIST="$(git log --all --format=%h -- '*key.properties' '*.jks' '*.keystore' 2>/dev/null | tr '\n' ' ')"
[ -z "$HIST" ] && ok "No secret file in git history" \
  || warn "A secret file is in older commits ($HIST). Keep the GitHub repo private."
[ -f android/key.properties ] && ok "android/key.properties present on this machine" \
  || bad "android/key.properties missing: release build will stop (BUILD_ON_EC2.md step 7)"

# ------------------------------------------------------------------ 3. dart
step "3. Dart packages, analyze, unit tests"
if run pub_get flutter pub get; then ok "flutter pub get"; else bad "flutter pub get"; fi

run analyze flutter analyze --no-fatal-infos
AN=$?
ANLINE="$(grep -E 'issues? found|No issues found' "$LOGS/analyze.log" | tail -1)"
if [ $AN -eq 0 ]; then ok "flutter analyze: ${ANLINE:-clean}"; else bad "flutter analyze: ${ANLINE:-failed}"; fi
grep -E '^\s*(error|warning) ' "$LOGS/analyze.log" | head -20

run test flutter test --reporter expanded
TS=$?
TLINE="$(grep -E '[0-9]+:[0-9]+ \+[0-9]+' "$LOGS/test.log" | tail -1 | sed -E 's/^[0-9:]+ //')"
if [ $TS -eq 0 ]; then ok "flutter test: ${TLINE:-all passed}"; else bad "flutter test: ${TLINE:-failed}"; fi

# ------------------------------------------------------------------ 4. release build
step "4. Release APK (also compiles all Kotlin)"
touch "$LOGS/.build-start"
if run build flutter build apk --release --target-platform android-arm64 && [ "$APK" -nt "$LOGS/.build-start" ]; then
  ok "Release APK built ($(du -h "$APK" | cut -f1))"
else
  bad "Release build failed"
fi

# ------------------------------------------------------------------ 5. kotlin unit tests
step "5. Kotlin unit tests (android/app/src/test)"
if [ -d android/app/src/test ]; then
  if [ -x android/gradlew ]; then
    if run kotlin_test bash -c "cd android && ./gradlew --no-daemon -q :app:testDebugUnitTest"; then
      ok "Kotlin unit tests"
    else
      bad "Kotlin unit tests (see $LOGS/kotlin_test.log)"
    fi
  else
    skip "Kotlin unit tests: android/gradlew not generated (release build failed?)"
  fi
else
  skip "Kotlin unit tests: none in this version"
fi

# ------------------------------------------------------------------ 6. apk checks
step "6. APK signature, package and permissions"
BT="${ANDROID_HOME:-/nonexistent}/build-tools/$BUILD_TOOLS"
if [ -f "$APK" ] && [ -x "$BT/apksigner" ]; then
  CERT="$("$BT/apksigner" verify --print-certs "$APK" 2>&1)"
  if echo "$CERT" | grep -q "CN=Ew Brother Ew"; then
    ok "Signed with the Ew Brother release key"
  else
    bad "Not signed with the release key: $(echo "$CERT" | head -1)"
  fi
  SHA="$(echo "$CERT" | grep -m1 'SHA-256 digest' | sed 's/.*: //')"
  echo "    Certificate SHA-256: $SHA"
  echo "    (Same value as last build = installs as an update and keeps your data.)"
  if [ -n "${EXPECTED_SHA256:-}" ]; then
    [ "$SHA" = "$EXPECTED_SHA256" ] && ok "Certificate matches EXPECTED_SHA256" || bad "Certificate differs from EXPECTED_SHA256"
  fi

  BADGING="$("$BT/aapt2" dump badging "$APK" 2>/dev/null | head -1)"
  [[ "$BADGING" == *"name='com.ewbrother.app'"* ]] && ok "Package com.ewbrother.app" || bad "Unexpected package: $BADGING"
  echo "    $(echo "$BADGING" | grep -oE "versionCode='[^']*' versionName='[^']*'")"

  PERMS="$("$BT/aapt2" dump permissions "$APK" 2>/dev/null)"
  echo "$PERMS" | grep -q "android.permission.INTERNET" && bad "APK asks for INTERNET" || ok "No INTERNET permission"
else
  skip "APK checks: no APK or no build-tools"
fi

# ------------------------------------------------------------------ 7. tree unchanged
step "7. Build left the source untouched"
CHANGED="$(git status --porcelain --untracked-files=no)"
[ -z "$CHANGED" ] && ok "No tracked file changed" || warn "Tracked files changed: $(echo "$CHANGED" | tr '\n' ' ')"

# ------------------------------------------------------------------ summary
echo
echo "================ SUMMARY ================"
printf '%s\n' "${RESULTS[@]}"
echo "-----------------------------------------"
echo "PASS $PASS   FAIL $FAIL   WARN $WARN   SKIP $SKIP"
if [ $FAIL -eq 0 ]; then
  echo "${G}All checks passed.${N} APK: $APK"
  echo "Download it (PowerShell on your PC):"
  echo "  scp -i C:\\path\\to\\key.pem ubuntu@EC2_IP:$APK \"\$env:USERPROFILE\\Desktop\\EwBrotherEw.apk\""
  echo "Then, here: bash SandBox/verify.sh --clean"
else
  echo "${R}$FAIL check(s) failed.${N} Full logs are in $LOGS"
fi
echo
echo "Not checked here (needs the phone): the entry screen and live counting."
echo "On the phone: Settings > Detection check > Live log > Copy."
[ $FAIL -eq 0 ]
