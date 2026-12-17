#!/usr/bin/env bash
# If the Taiga API fails, export_tasks_html.sh must exit with an error and keep
# the previous report instead of replacing it with an empty one.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin"
cat > "$WORK/previous.html" <<'HTML'
<!DOCTYPE html><html><body><h1>PREVIOUS DATA</h1></body></html>
HTML

# Fake curl: the API is unreachable (curl exit code 7 = could not connect).
cat > "$WORK/bin/curl" <<'CURL'
#!/usr/bin/env bash
echo "curl: (7) Failed to connect to taiga.example.com" >&2
exit 7
CURL
chmod +x "$WORK/bin/curl"

OUT="$WORK/out.html"
cp "$WORK/previous.html" "$OUT"

PATH="$WORK/bin:$PATH" \
TAIGA_BASE_URL="https://taiga.example.com" \
TAIGA_PROJECT_ID="42" \
TAIGA_AUTH_TOKEN="faketoken" \
TZ="America/Bogota" \
  bash "$REPO/scripts/export_tasks_html.sh" "$OUT" >"$WORK/run.log" 2>&1
rc=$?

fail=0
if [[ $rc -eq 0 ]]; then
  echo "FAIL: the export should exit with an error when the API fails" >&2
  fail=1
fi
if ! grep -q "PREVIOUS DATA" "$OUT"; then
  echo "FAIL: the previous report was overwritten although the update failed" >&2
  fail=1
fi
if ls "$WORK"/out.html.tmp.* >/dev/null 2>&1; then
  echo "FAIL: temporary report file was left behind" >&2
  fail=1
fi

if [[ $fail -eq 0 ]]; then
  echo "OK: previous report kept and error reported (exit $rc)"
else
  cat "$WORK/run.log" >&2
fi
exit $fail
