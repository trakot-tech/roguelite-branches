#!/bin/bash
set -u
# Recette à partir d'écrans X11 de test prêts, sans profil personnel.
# Usage : G10_HOTE_DISPLAY=:81 G10_INVITE_DISPLAY=:82 \
# tools/run_p04_g10_captures.sh host faucheuse mage /tmp/g10 true
cd "$(dirname "$0")/.." || exit 1
mode="${1:-solo}"; hosthero="${2:-sabreur}"; guesthero="${3:--}"; dest="${4:?dossier requis}"; large="${5:-false}"
case "$mode" in solo|host) ;; *) echo "Mode attendu : solo ou host." >&2; exit 2 ;; esac
for cmd in godot import identify python3; do command -v "$cmd" >/dev/null || exit 2; done
D=${G10_HOTE_DISPLAY:-${DISPLAY:-}}
other=${G10_INVITE_DISPLAY:-}
[[ -n "$D" ]] || { echo "Écran X11 hôte requis." >&2; exit 2; }
if [[ "$mode" == host ]]; then
 [[ -n "$other" && "$other" != "$D" ]] || { echo "Deux écrans X11 de test distincts requis." >&2; exit 2; }
fi
mkdir -p "$dest" || exit 1
out=$(mktemp -d "$dest/recette.XXXXXXXX") || exit 1
dest=$(realpath "$out")
mkdir "$dest/raw"
dst="$dest/raw"
ids=()
stop() { for p in "${ids[@]}"; do kill "$p" 2>/dev/null || true; done; }
trap stop EXIT
port="${G10_PORT:-28981}"
run_game() {
 local n=$1 r=$2 hero=$3 net=$4 datas="$dst/$2-data"
 local prefs="$datas/godot/app_userdata/Roguelite Branches (prototype)"
 mkdir -p "$prefs"
 printf '[affichage]\ngrand_texte=%s\n[jeu]\naide_au_demarrage=false\n[manette]\nnoms_boutons="xbox"\n' "$large" >"$prefs/reglages.cfg"
 local opt=()
 [[ "$large" == true ]] && opt+=(--g10-one)
 [[ "${G10_FIX:-0}" == 1 ]] && opt+=(--p04-g10-hud)
 DISPLAY="$n" XDG_DATA_HOME="$datas" XDG_CONFIG_HOME="$dst/$r-config" XDG_CACHE_HOME="$dst/cache" LP_NUM_THREADS=2 timeout 100 godot --path . --rendering-method gl_compatibility --audio-driver Dummy --resolution 640x360 --position 0,0 --max-fps 40 res://scenes/ui/main_menu.tscn -- "$net" --port="$port" --bind=127.0.0.1 --token=jeton-g10 --hero="$hero" --net-test="g10_$r" --shots="$dst" --no-guide --lag=40 "${opt[@]}" >"$dst/$r.log" 2>&1 &
 ids+=("$!")
}
if [[ "$mode" == solo ]]; then run_game "$D" solo "$hosthero" --solo; hp=${ids[-1]}; else
 run_game "$D" host "$hosthero" --host; hp=${ids[-1]}
 sleep 1
 run_game "$other" client "$guesthero" --join=127.0.0.1; cp=${ids[-1]}
fi
capture() {
 local role=$1 disp=$2 scale=$3 name=$(printf '%s_%s' "$1" "$3")
 for i in {1..360}; do
  [[ -s "$dst/$name.ready" ]] && break
  kill -0 "$hp" 2>/dev/null || return 1
  sleep .12
 done
 local payload
 payload=$(python3 - "$dst/$name.ready" <<'PY'
import json,sys
d=json.load(open(sys.argv[1])); print(hex(d['id']),d['hero'],*d['size'])
PY
 ) || return 1
 local id hero w h png
 read -r id hero w h <<<"$payload"
 png="$dest/${role}_${hero}_x${scale}.png"
 DISPLAY="$disp" import -silent -window "$id" -define png:compression-level=9 "$png" || return 1
 [[ $(identify -format '%wx%h' "$png") == "${w}x${h}" ]] || return 1
 touch "$dst/$name.done"
}
scales=(1 2 3); [[ "$large" == true ]] && scales=(1)
for scale in "${scales[@]}"; do
 if [[ "$mode" == solo ]]; then capture solo "$D" "$scale" || exit 1; else
  capture hote "$D" "$scale" || exit 1
  capture invite "$other" "$scale" || exit 1
 fi
done
wait "$hp" || exit 1
if [[ $mode == host ]]; then wait "$cp" || exit 1; fi
echo "G10 $mode $hosthero $guesthero OK in $dest"
