#!/usr/bin/env bash
# TagCarry POSIX / Docker / Loopback API & CLI Wrapper
set -euo pipefail

BASE_URL="${TAGCARRY_API_URL:-http://127.0.0.1:8765}"
ALLOW_REMOTE="${TAGCARRY_ALLOW_REMOTE:-0}"

# --noproxy: a company proxy must never see the files
api() { curl -fsS --noproxy '127.0.0.1,localhost,::1' --retry 2 --retry-delay 1 "$@"; }

# In quotes, as curl and JSON need it
quoted() {
  local text="${1//\\/\\\\}"
  printf '"%s"' "${text//\"/\\\"}"
}

# Quotes, because curl reads a comma or semicolon in a file name as the start of an option
file_field() { printf '%s=@%s' "$1" "$(quoted "$2")"; }

check_loopback() {
  if [ "$ALLOW_REMOTE" = "1" ]; then
    return 0
  fi
  if [[ "$BASE_URL" =~ ^https?://(127\.0\.0\.1|localhost|\[::1\])(:[0-9]+)?(/.*)?$ ]]; then
    return 0
  fi
  echo "Refusing non-loopback TAGCARRY_API_URL=$BASE_URL (set TAGCARRY_ALLOW_REMOTE=1 to override)." >&2
  exit 1
}

usage() {
  cat <<'EOF'
TagCarry Shell Wrapper
Usage:
  tagcarry.sh health
  tagcarry.sh metrics
  tagcarry.sh audit <pdf> [true|false verapdf]
  tagcarry.sh diff <v1.pdf> <v2.pdf>
  tagcarry.sh repair <target.pdf> <out.pdf> [v1.pdf]
  tagcarry.sh batch-async <file1.pdf|archive.zip> ...
EOF
}

cmd="${1:-}"
[ -z "$cmd" ] && usage && exit 1
shift

case "$cmd" in
  health)
    check_loopback
    api "${BASE_URL%/}/api/v1/health"
    echo ;;
  metrics)
    check_loopback
    api "${BASE_URL%/}/api/v1/metrics"
    echo ;;
  audit)
    check_loopback
    pdf="${1:?Missing PDF path}"
    vera="${2:-true}"
    api -F "$(file_field file "$pdf")" -F "run_verapdf=${vera}" "${BASE_URL%/}/api/v1/audit"
    echo ;;
  diff)
    check_loopback
    v1="${1:?Missing v1 PDF}"
    v2="${2:?Missing v2 PDF}"
    api -F "$(file_field v1_file "$v1")" -F "$(file_field v2_file "$v2")" "${BASE_URL%/}/api/v1/diff"
    echo ;;
  repair)
    check_loopback
    target="${1:?Missing target PDF}"
    out_pdf="${2:?Missing output PDF path}"
    v1="${3:-}"
    form_args=(-F "$(file_field v2_file "$target")")
    [ -n "$v1" ] && form_args+=(-F "$(file_field v1_file "$v1")")
    # First into a .part file, so a failure does not destroy an older result
    if ! api "${form_args[@]}" -o "$out_pdf.part" "${BASE_URL%/}/api/v1/repair?download=true"; then
      rm -f "$out_pdf.part"
      exit 1
    fi
    mv -f "$out_pdf.part" "$out_pdf"
    echo "{\"repaired_pdf\":$(quoted "$out_pdf")}" ;;
  batch-async)
    check_loopback
    [ $# -eq 0 ] && echo "Provide at least one PDF or ZIP file." >&2 && exit 1
    if [ $# -gt 1 ] && printf '%s\n' "$@" | grep -qi '\.zip$'; then
      echo "Send either one ZIP file or PDF files." >&2
      exit 1
    fi
    form_args=()
    for f in "$@"; do
      case "$f" in
        *.[zZ][iI][pP]) form_args+=(-F "$(file_field zip_file "$f")") ;;
        *) form_args+=(-F "$(file_field files "$f")") ;;
      esac
    done
    api "${form_args[@]}" "${BASE_URL%/}/api/v1/batches/async"
    echo ;;
  *)
    usage
    exit 1 ;;
esac
