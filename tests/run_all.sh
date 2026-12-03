#!/usr/bin/env bash
# Usage : GODOT=/chemin/godot PYTHON=python3 tests/run_all.sh [--except-render-budgets]
set -uo pipefail
G="${GODOT:-godot}"
P="${PYTHON:-python3}"
# Historical suites exercise all retained cities. Edition tests select Angers explicitly.
export TRAMSIM_EDITION="${TRAMSIM_EDITION:-france}"
cd "$(dirname "$0")/.."
rc=0
import_log=$(mktemp)
if ! "$G" --headless --path . --import >"$import_log" 2>&1 || grep -Eq 'SCRIPT ERROR|Parse Error' "$import_log"; then
  cat "$import_log"
  rm -f "$import_log"
  exit 1
fi
rm -f "$import_log"
for t in test_pbr_materials test_ambiance_p4 test_p3_props test_facades test_city_packs test_pack_downloader test_quality_profiles test_render_budgets test_station_identities test_angers_maison_bleue test_angers_haras_frontage test_angers_foch_arcades test_foch_quays test_foch_ground test_city_preload test_arrival_transition test_cinematic_lod test_lod_shutdown test_app_close test_free_sfx run_tests test_map_surfaces test_free_starts test_adhesion test_world_geometry test_rolling_stock test_stock_catalog test_tram_parts test_roof_junction test_livery_catalogue test_family_fronts test_livery_ui test_stock_ui test_stock_hd test_angers test_angers_real test_traffic_free test_track_smoothness test_rails_visible test_track_hd test_turnback test_bidir test_audio test_audio_families test_save test_save_migrations test_scene test_scene_data test_geo test_input test_home test_mobile test_choice test_network_ui test_explore test_physical_networks test_operations test_power_routing test_platform_stops test_missions test_autopilot test_ai_trams test_all_networks test_game_edition test_angers_home_ui test_city_chunk_source test_city_streaming test_night_light_streaming test_line_streaming test_audio_listener test_passenger_touch test_passenger_mode test_performance_telemetry test_performance_disabled test_surface_readability test_angers_visual_materials test_city_async_preparation; do
  # The release workflow measures these views in its dedicated graphics matrix.
  if [[ ${1:-} == --except-render-budgets && $t == test_render_budgets ]]; then continue; fi
  if [ "$t" = "test_city_async_preparation" ] || [ "$t" = "test_angers_visual_materials" ] || [ "$t" = "test_surface_readability" ] || [ "$t" = "test_render_budgets" ] || [ "$t" = "test_cinematic_lod" ] || [ "$t" = "test_arrival_transition" ] || [ "$t" = "test_home" ] || [ "$t" = "test_family_fronts" ] || [ "$t" = "test_tram_parts" ] || [ "$t" = "test_livery_catalogue" ] || [ "$t" = "test_livery_ui" ] || [ "$t" = "test_stock_ui" ] || [ "$t" = "test_stock_hd" ] || [ "$t" = "test_input" ] || [ "$t" = "test_mobile" ] || [ "$t" = "test_choice" ] || [ "$t" = "test_network_ui" ] || [ "$t" = "test_explore" ]; then
    if command -v xvfb-run >/dev/null; then
      tmo=600; [ "$t" = "test_render_budgets" ] && tmo=3000
      out=$(timeout -k 10 $tmo xvfb-run -a -s "-screen 0 1280x720x24" "$G" --path . --audio-driver Dummy --rendering-driver opengl3 --rendering-method gl_compatibility --resolution 1280x720 -s "tests/$t.gd" 2>&1); c=$?
    elif [ -n "${DISPLAY:-}" ]; then
      out=$(timeout -k 10 600 "$G" --path . --audio-driver Dummy --rendering-driver opengl3 --rendering-method gl_compatibility --resolution 1280x720 -s "tests/$t.gd" 2>&1); c=$?
    else
      echo "SKIP $t (affichage OpenGL absent)"; continue
    fi
  else
    out=$(timeout -k 10 2400 "$G" --headless --path . -s "tests/$t.gd" 2>&1); c=$?
  fi
  if [ "$c" -ne 0 ] || grep -Eq '^ECHEC|SCRIPT ERROR|TOTAL_ECHECS\|[1-9]' <<< "$out"; then
    echo "FAIL $t ($c)"; printf '%s\n' "$out"; rc=1
  else echo "PASS $t ($(printf '%s\n' "$out" | grep -c '^ok' || true))"; fi
done
GODOT="$G" PYTHON="$P" bash tests/run_clearance.sh || rc=1
"$P" tools/qa/audit_ground.py .cache/ground-audit.json || rc=1
"$P" -W ignore -m unittest discover -s tests -p 'test_*.py' || rc=1
"$P" tools/import/validate_networks.py data/networks/*.json data/free/*.json tests/fixtures/schema_test.json > /tmp/validate.log || { cat /tmp/validate.log; rc=1; }
grep -c ' 0 erreur' /tmp/validate.log | xargs echo 'réseaux valides :'
exit "$rc"
