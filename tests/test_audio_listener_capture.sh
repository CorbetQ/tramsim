#!/usr/bin/env bash
# Opt-in real Master capture using Audio Studio's reviewed ALSA clock helper.
set -euo pipefail
cd "$(dirname "$0")/.."
exec 9>/tmp/tramsim-audio-capture.lock
flock -n 9 || { echo 'Another Audio Studio capture is active' >&2; exit 2; }
capture_work=$(mktemp -d)
had_override=0
if [[ -f override.cfg ]]; then cp override.cfg "$capture_work/override.cfg"; had_override=1; fi
cleanup() {
  if [[ "$had_override" == 1 ]]; then cp "$capture_work/override.cfg" override.cfg; else rm -f override.cfg; fi
  rm -rf "$capture_work"
}
trap cleanup EXIT
cat > "$capture_work/asound.conf" <<'CONFIG'
pcm.!default { type null }
ctl.!default { type null }
CONFIG
printf '[audio]\ndriver/mix_rate=48000\n' >> override.cfg
gcc -shared -fPIC -o "$capture_work/clock.so" tools/audio/alsa_null_clock.c -ldl
export LD_PRELOAD="$capture_work/clock.so${LD_PRELOAD:+:$LD_PRELOAD}"
export ALSA_CONFIG_PATH="$capture_work/asound.conf"
godot --display-driver headless --audio-driver ALSA --path . \
  --script tests/test_audio_listener_capture.gd -- "$@"
