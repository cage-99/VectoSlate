#!/usr/bin/env bash
set -euo pipefail

JSON=false
for arg in "$@"; do
  case "$arg" in
    --json) JSON=true ;;
    -h|--help)
      echo "Usage: display-check.sh [--json]"
      echo "Verifies display-capture prerequisites for InkWand graphics-display mode."
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

have_grim=false
have_ffmpeg=false
have_hyprctl=false
if command -v grim >/dev/null 2>&1; then have_grim=true; fi
if command -v ffmpeg >/dev/null 2>&1; then have_ffmpeg=true; fi
if command -v hyprctl >/dev/null 2>&1; then have_hyprctl=true; fi

if ! $have_grim && ! $have_ffmpeg; then
  if $JSON; then
    printf '{"ok":false,"error":"neither grim nor ffmpeg found"}\n'
  else
    echo "ERROR: neither 'grim' nor 'ffmpeg' is installed. Install grim (Wayland/Hyprland) or ffmpeg (X11) for graphics-display capture." >&2
  fi
  exit 1
fi

grim_version=""
ffmpeg_version=""
if $have_grim; then
  # Prefer `grim --version` (per project check), fall back to `grim -h`/presence.
  grim_version=$(grim --version 2>&1 | head -n 1 || true)
  if [ -z "$grim_version" ] || printf '%s' "$grim_version" | grep -qi "invalid option"; then
    grim_version=$(grim -h 2>&1 | head -n 1 || true)
  fi
  if [ -z "$grim_version" ] || printf '%s' "$grim_version" | grep -qi "invalid option"; then
    grim_version="grim (installed)"
  fi
fi
if $have_ffmpeg; then
  ffmpeg_version=$(ffmpeg -version 2>&1 | head -n 1 || true)
fi

# Find Krita window geometry via hyprctl clients -j.
krita_x="" krita_y="" krita_w="" krita_h="" krita_title="" krita_addr=""
if $have_hyprctl; then
  clients_json=$(hyprctl clients -j 2>/dev/null || true)
  if [ -n "$clients_json" ]; then
    # Prefer jq; fall back to python3.
    if command -v jq >/dev/null 2>&1; then
      read -r krita_x krita_y krita_w krita_h krita_title krita_addr < <(printf '%s' "$clients_json" | jq -r '
        [ .[] | select((.class // "" | test("krita"; "i")) or (.initialClass // "" | test("krita"; "i")) or (.title // "" | test("krita"; "i"))) ]
        | first // {}
        | [(.at[0] // ""), (.at[1] // ""), (.size[0] // ""), (.size[1] // ""), (.title // ""), (.address // "")]
        | @tsv
      ' 2>/dev/null || echo "")
    elif command -v python3 >/dev/null 2>&1; then
      read -r krita_x krita_y krita_w krita_h krita_title krita_addr < <(printf '%s' "$clients_json" | python3 -c '
import json, sys
clients = json.load(sys.stdin)
match = None
for c in clients:
    hay = " ".join(str(c.get(k, "")) for k in ("class","initialClass","title"))
    if "krita" in hay.lower():
        match = c
        break
if not match:
    print("\t\t\t\t\t")
    raise SystemExit
at = match.get("at") or ["",""]
size = match.get("size") or ["",""]
print("\t".join(str(x) for x in [at[0], at[1], size[0], size[1], match.get("title",""), match.get("address","")]))
' 2>/dev/null || echo "")
    fi
  fi
fi

region=""
if [ -n "$krita_x" ] && [ -n "$krita_w" ] && [ "$krita_w" != "" ] && [ "$krita_w" != "null" ]; then
  region="${krita_x},${krita_y} ${krita_w}x${krita_h}"
fi

capture_ok=false
capture_bytes=0
capture_ms=0
capture_file=""
capture_error=""
if $have_grim; then
  capture_file=$(mktemp /tmp/inkwand-display-check-XXXXXX.jpg)
  # Capture the Krita region if known, else a small 1x1-ish full-output fallback is noisy;
  # prefer a 100x100 region at 0,0 when Krita not found but still verify grim works.
  target_geometry="$region"
  if [ -z "$target_geometry" ]; then
    target_geometry="0,0 100x100"
  fi
  start_ns=$(date +%s%N)
  if grim -g "$target_geometry" -t jpeg -q 80 "$capture_file" 2>/tmp/inkwand-grim-err.txt; then
    end_ns=$(date +%s%N)
    capture_ms=$(( (end_ns - start_ns) / 1000000 ))
    capture_bytes=$(wc -c < "$capture_file" | tr -d ' ')
    capture_ok=true
  else
    end_ns=$(date +%s%N)
    capture_ms=$(( (end_ns - start_ns) / 1000000 ))
    capture_error=$(cat /tmp/inkwand-grim-err.txt 2>/dev/null || true)
  fi
fi

overall_ok=true
if ! $have_grim && ! $have_ffmpeg; then overall_ok=false; fi
if $have_grim && ! $capture_ok; then overall_ok=false; fi

if $JSON; then
  # escape strings for JSON
  esc() { printf '%s' "$1" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))'; }
  printf '{'
  printf '"ok":%s,' "$($overall_ok && echo true || echo false)"
  printf '"grim":%s,' "$($have_grim && echo true || echo false)"
  printf '"ffmpeg":%s,' "$($have_ffmpeg && echo true || echo false)"
  printf '"hyprctl":%s,' "$($have_hyprctl && echo true || echo false)"
  printf '"grimVersion":%s,' "$(esc "$grim_version")"
  printf '"ffmpegVersion":%s,' "$(esc "$ffmpeg_version")"
  printf '"kritaFound":%s,' "$([ -n "$region" ] && echo true || echo false)"
  printf '"kritaTitle":%s,' "$(esc "$krita_title")"
  printf '"kritaRegion":%s,' "$(esc "$region")"
  printf '"captureOk":%s,' "$($capture_ok && echo true || echo false)"
  printf '"captureBytes":%s,' "$capture_bytes"
  printf '"captureMs":%s,' "$capture_ms"
  printf '"captureFile":%s,' "$(esc "$capture_file")"
  printf '"captureError":%s' "$(esc "$capture_error")"
  printf '}\n'
else
  echo "InkWand display-check"
  echo "  grim:    $($have_grim && echo "yes ($grim_version)" || echo "no")"
  echo "  ffmpeg:  $($have_ffmpeg && echo "yes ($ffmpeg_version)" || echo "no")"
  echo "  hyprctl: $($have_hyprctl && echo "yes" || echo "no")"
  if [ -n "$region" ]; then
    echo "  Krita window: ${krita_title:-krita}"
    echo "  Region (x,y wxh): $region"
  else
    echo "  Krita window: not found via hyprctl (is Krita running on Hyprland?)"
  fi
  if $have_grim; then
    if $capture_ok; then
      echo "  Capture: OK (${capture_bytes} bytes, ${capture_ms} ms)"
      echo "  Sample file: $capture_file"
      if [ -n "$region" ]; then
        echo "  Ready-to-use grim geometry: $region"
      else
        echo "  Ready-to-use grim geometry: 0,0 100x100 (fallback; Krita region not detected)"
      fi
    else
      echo "  Capture: FAILED (${capture_ms} ms)"
      echo "  Error: $capture_error"
    fi
  fi
  if $overall_ok; then
    echo "RESULT: ready for graphics-display capture (grim path)."
  else
    echo "RESULT: NOT ready."
  fi
fi

$overall_ok
