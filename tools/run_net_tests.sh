#!/usr/bin/env bash
# Tests coop à DEUX (et trois) VRAIES INSTANCES Godot, en boucle locale (127.0.0.1).
# Usage : bash tools/run_net_tests.sh (NET_GROUP=all|a|b, GODOT, OUT).
# --list et --check-groups n'exécutent aucun scénario.
# --smoke-progression [11|12|43] : les trois cas ou un seul, diagnostic local seulement.
# --smoke-prediction [0|50|100] : scénario 8 AVEC prédiction et 2 % de perte, diagnostic local.
# Chaque instance est un processus séparé lancé depuis le menu principal ; elles communiquent
# uniquement par ENet. Temps réel (pas de --fixed-fps). Code de sortie 0 si tout passe.

group=${NET_GROUP:-all}
mode=${1:-run}
case "$group" in all|a|b) ;; *) echo "NET_GROUP invalide : $group" >&2; exit 2 ;; esac
case "$mode" in
	--check-groups)
		set -e
		all=$(NET_GROUP=all bash "$0" --list)
		a=$(NET_GROUP=a bash "$0" --list)
		b=$(NET_GROUP=b bash "$0" --list)
		titles=$(sed -nE 's/^echo "== Scénarios? ([0-9]+[bc]?)(–([0-9]+))?[ (:].*/\1 \3/p' "$0")
		test -n "$a" && test -n "$b" || exit 1
		diff -u <(printf '%s\n' "$all" | sort) <(printf '%s\n' "$a" "$b" | sort)
		diff -u <(printf '%s\n' "$all" | sort) <(printf '%s\n' "$titles" | tr ' ' '\n' | sed '/^$/d' | sort)
		test -z "$(printf '%s\n' "$all" | sort | uniq -d)"
		printf 'Couverture réseau : %s = %s + %s scénarios\n' \
			"$(wc -l <<< "$all")" "$(wc -l <<< "$a")" "$(wc -l <<< "$b")"
		exit 0
		;;
	run|--list|--smoke-progression|--smoke-prediction) ;;
	*) echo "Argument inconnu : $mode" >&2; exit 2 ;;
esac

net_group() {
	case "$mode" in --smoke-progression|--smoke-prediction) return 1 ;; esac
	local selected=$1
	shift
	[[ "$group" == all || "$group" == "$selected" ]] || return 1
	if [[ "$mode" == --list ]]; then
		printf '%s\n' "$@"
		return 1
	fi
}

# Le smoke garde les mêmes arguments, fonctions et contrôles que la suite complète.
if [[ "$mode" == --smoke-progression ]]; then
	if [[ "$group" != all || $# -gt 2 ]]; then
		echo "Usage : NET_GROUP=all bash tools/run_net_tests.sh --smoke-progression [11|12|43]" >&2; exit 2
	fi
	case "${2-all}" in all|11|12|43) ;; *) echo "Scénario de progression inconnu : $2" >&2; exit 2 ;; esac
fi
if [[ "$mode" == --smoke-prediction ]]; then
	if [[ "$group" != all || $# -gt 2 ]]; then
		echo "Usage : NET_GROUP=all bash tools/run_net_tests.sh --smoke-prediction [0|50|100]" >&2; exit 2
	fi
	case "${2-100}" in 0|50|100) ;; *) echo "Latence de prédiction inconnue : $2" >&2; exit 2 ;; esac
fi
if [[ "$mode" != --list ]]; then
# Binaire : variable GODOT, sinon « godot » du PATH.
GODOT=${GODOT:-godot}
# Petite machine : en cas de manque de mémoire, le noyau tue d'abord les instances de test, pas le reste.
NICE_OOM=""; command -v choom >/dev/null 2>&1 && choom -n 1000 -- true >/dev/null 2>&1 && NICE_OOM="choom -n 1000 --"
cd "$(dirname "$0")/.." || exit 1
OUT=${OUT:-"${TEMP:-/tmp}/rb_net"}
mkdir -p "$OUT"
FAIL=0

# Interruption ou fin anormale : aucune instance Godot orpheline ne garde ses ports.
cleanup() { pkill -TERM -P $$ 2>/dev/null; sleep 0.5; pkill -KILL -P $$ 2>/dev/null; }
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM
fi

# Les scénarios historiques gardent leurs propres cartes et conditions de départ.
# L’argument est limité au pilote réseau. Les scénarios avec --coop-biomes-trial gardent la priorité.
COOP_FLOW_ARGS=(--net-test-legacy-coop)
run() { timeout -k 5 ${RUN_TIMEOUT:-120} $NICE_OOM "$GODOT" --headless --path . res://scenes/ui/main_menu.tscn -- "${COOP_FLOW_ARGS[@]}" "$@"; }
verdict() { # nom, code attendu 0
	if [ "$2" -ne 0 ]; then echo "  ECHEC $1 (code $2)"; FAIL=1; else echo "  ok    $1"; fi
}

if net_group a {1..4}; then
echo "== Scénario 1 : coop complète (hôte + invité)"
run --host --bind=127.0.0.1 --port=24571 --hero=sabreur --encounter=training --net-test=core > "$OUT/1_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24571 --hero=mage --token=jetonA-coop1 --net-test=client > "$OUT/1_invite.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/1_hote.log"
verdict "processus hôte" $HC; verdict "processus invité" $CC

echo "== Scénario 2 : déconnexion, refus d'un intrus, reconnexion (3 instances invitées successives)"
run --host --bind=127.0.0.1 --port=24572 --hero=sabreur --encounter=training --net-test=disconnect > "$OUT/2_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24572 --hero=mage --token=jetonB-coop2 --net-test=client > "$OUT/2_invite1.log" 2>&1
C1=$?
sleep 1
run --join=127.0.0.1 --port=24572 --hero=sabreur --token=intrus-0000 --net-test=client_refused > "$OUT/2_intrus.log" 2>&1
C3=$?
sleep 1
run --join=127.0.0.1 --port=24572 --hero=mage --token=jetonB-coop2 --net-test=client > "$OUT/2_invite2.log" 2>&1
C2=$?
wait $H; HC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/2_hote.log"
grep -E "NET refus" "$OUT/2_intrus.log"
verdict "processus hôte" $HC; verdict "invité n°1 (part)" $C1; verdict "intrus refusé" $C3; verdict "invité n°2 (revient)" $C2

echo "== Scénario 3 : perte brutale de l'hôte"
run --host --bind=127.0.0.1 --port=24573 --hero=sabreur --encounter=training --net-test=host_quit > "$OUT/3_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24573 --hero=mage --token=jetonC-coop3 --stay --net-test=expect_host_loss > "$OUT/3_invite.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|perte de l'hote" "$OUT/3_hote.log" "$OUT/3_invite.log" | sed 's|.*/||'
verdict "processus hôte" $HC; verdict "invité (perte de l'hôte gérée)" $CC

echo "== Scénario 4 : plantage brutal de l'invité (processus tué) puis reprise immédiate"
run --host --bind=127.0.0.1 --port=24576 --hero=sabreur --encounter=training --net-test=crash > "$OUT/4_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24576 --hero=mage --token=jetonD-coop4 --net-test=client > "$OUT/4_invite_plante.log" 2>&1
echo "  (instance invitée tuée, code $? — attendu non nul)"
run --join=127.0.0.1 --port=24576 --hero=mage --token=jetonD-coop4 --net-test=client > "$OUT/4_invite_relance.log" 2>&1
C2=$?
wait $H; HC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/4_hote.log"
verdict "processus hôte" $HC; verdict "invité relancé" $C2

fi

run_pair() { # nom, port, scénario hôte, options supplémentaires (communes aux deux instances)
	local name=$1 port=$2 scen=$3; shift 3
	local client_scen=relay_client
	local -a host_profile=() guest_profile=()
	if [ "$scen" = coop_biomes ]; then client_scen=coop_biomes_client; fi
	if [[ -n ${PAIR_XP_DISK:-} ]]; then
		local profiles
		profiles=$(mktemp -d "$OUT/${name}_profils.XXXXXX") || { verdict "création des profils de test séparés" 1; return 0; }
		mkdir -p "$profiles/invite" || { verdict "création du profil invité de test" 1; return 0; }
		host_profile=(--cb16-ledger --cb28-ledger)
		if [[ $PAIR_XP_DISK == both ]]; then
			mkdir -p "$profiles/hote" || { verdict "création du profil hôte de test" 1; return 0; }
			host_profile+=(--save-dir="$profiles/hote")
		fi
		guest_profile=(--save-dir="$profiles/invite" --cb16-ledger --cb28-ledger)
	fi
	run --host --bind=127.0.0.1 --port=$port --hero="${PAIR_HOST_HERO:-sabreur}" --net-test=$scen "${host_profile[@]}" "$@" > "$OUT/${name}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run --join=127.0.0.1 --port=$port --hero="${PAIR_GUEST_HERO:-mage}" --token=jeton-$name --net-test="$client_scen" "${guest_profile[@]}" "$@" > "$OUT/${name}_invite.log" 2>&1 & local c=$!
	wait $h; local hc=$?; wait $c; local cc=$?
	grep -E "^NET (ok|ECHEC|mesure)|NETRESULT" "$OUT/${name}_hote.log"
	verdict "processus hôte" $hc; verdict "processus invité" $cc
	if [[ -n ${PAIR_XP_DISK:-} ]]; then
		local checkpoint="$OUT/${name}_profil_attendu.json"
		sed -n 's/^CB28_PROFILE //p' "$OUT/${name}_hote.log" > "$checkpoint"
		if [[ ! -s "$checkpoint" ]]; then
			verdict "preuve du profil avant relance du lecteur" 1
			return 0
		fi
		# Nouveau processus natif, lecture seule et même dossier invité. Aucune reconnexion ENet ici.
		timeout -k 5 45 "$GODOT" --headless --path . --script res://tests/cb28_reopen_profile.gd -- \
			"$profiles/invite/profil.sav" "$checkpoint" > "$OUT/${name}_profil_reouvert.log" 2>&1
		local prc=$?
		grep -E "^NET (ok|ECHEC)" "$OUT/${name}_profil_reouvert.log"
		verdict "relecture du profil invité dans un nouveau processus" $prc
	fi
}

# Définitions uniques : le diagnostic ne dérive pas de la recette complète.
net_progression_11() { PAIR_XP_DISK=both RUN_TIMEOUT=330 run_pair 11_chefs 24650 chiefs; }
net_progression_12() { PAIR_XP_DISK=both RUN_TIMEOUT=330 run_pair 12_chefs_lag 24651 chiefs --lag=100 --loss=0.03; }
# Le scénario bestiaire attend la route B de référence (graine 0, hôte sans disque).
# Seul l'invité prend un profil durable : ne pas randomiser la population de cette fixture.
net_progression_43() { PAIR_XP_DISK=guest RUN_TIMEOUT=360 run_pair 43_bestiaire_b 24745 route_b --bestiaire; }

if [[ "$mode" == --smoke-progression ]]; then
	selection=${2-all}
	echo "DIAGNOSTIC PARTIEL progression ($selection), pas une recette complète"
	case "$selection" in all|11) net_progression_11 ;; esac
	case "$selection" in all|12) net_progression_12 ;; esac
	case "$selection" in all|43) net_progression_43 ;; esac
	echo "DIAGNOSTIC PROGRESSION : code $FAIL"
	exit "$FAIL"
fi

net_prediction_8() {
	local lag=$1
	run_pair 8_latence_${lag}_pred $((24620 + lag / 10)) latency --lag="$lag" --loss=0.02
}

if [[ "$mode" == --smoke-prediction ]]; then
	echo "DIAGNOSTIC PARTIEL prédiction (8, ${2-100} ms), pas une recette complète"
	net_prediction_8 "${2-100}"
	echo "DIAGNOSTIC PRÉDICTION : code $FAIL"
	exit "$FAIL"
fi

if net_group a {5..12} 12b 12c {13..36}; then
echo "== Scénario 5 (J3) : expédition complète route A à deux instances (refuge → A → carrefour → repaire → refuge)"
RUN_TIMEOUT=150 run_pair 5_route_a 24580 route_a --route-limit=120

echo "== Scénario 6 (J3) : route B avec latence SIMULÉE 60 ms par sens et 2 % de pertes (≠ vrai test Internet)"
RUN_TIMEOUT=150 run_pair 6_route_b_lag 24581 route_b --route-limit=120 --lag=60 --loss=0.02

echo "== Scénario 7 (J3) : joueurs devant deux sorties différentes, puis regroupement"
run_pair 7_divergence 24582 divergence

echo "== Scénario 8 (J3/J4) : latence ressentie par l'invité, 2 % de pertes, AVANT (sans prédiction) / APRÈS (prédiction)"
for LAG in 0 50 100; do
	echo "-- latence simulée $LAG ms par sens, 2 % de pertes, SANS prédiction (référence J3)"
	run_pair 8_latence_${LAG}_sans $((24590 + LAG / 10)) latency --lag=$LAG --loss=0.02 --no-predict
	echo "-- latence simulée $LAG ms par sens, 2 % de pertes, AVEC prédiction (J4)"
	net_prediction_8 "$LAG"
done


echo "== Scénario 9 (J4) : conflit des communautés à deux instances (engagement de l'invité, camp d'équipe, retraite)"
run_pair 9_conflit 24640 conflict

echo "== Scénario 10 (J4) : conflit avec mauvaise connexion simulée (100 ms par sens, 5 % de pertes)"
run_pair 10_conflit_lag 24641 conflict --lag=100 --loss=0.05

echo "== Scénario 11 (J5-a) : combats des chefs et victoire sur le Geôlier au repaire à deux instances"
net_progression_11

echo "== Scénario 12 (J5-a) : chefs avec mauvaise connexion simulée (100 ms par sens, 3 % de pertes)"
net_progression_12

echo "== Scénario 12b (V4) : le Geôlier à deux instances (salle de test, mode développeur)"
RUN_TIMEOUT=330 run_pair 12b_geolier 24652 geolier --dev

echo "== Scénario 12c (V4) : le Geôlier avec mauvaise connexion simulée (100 ms par sens, 3 % de pertes)"
RUN_TIMEOUT=330 run_pair 12c_geolier_lag 24653 geolier --dev --lag=100 --loss=0.03

echo "== Scénario 13 (J5-b/c) : butin individuel pris par l'invité, synergie Mage (invité) -> Sabreur (hôte)"
run_pair 13_progression 24670 progression

echo "== Scénario 14 (J5-b/c) : idem avec 100 ms par sens et 2 % de pertes"
run_pair 14_progression_lag 24671 progression --lag=100 --loss=0.02

echo "== Scénario 15 (J6) : première manifestation surnaturelle à deux instances (réplication, prédiction sur l'empreinte, effets secondaires)"
run_pair 15_surnaturel 24680 supernatural

echo "== Scénario 16 (J6) : idem avec 100 ms par sens et 2 % de pertes"
run_pair 16_surnaturel_lag 24681 supernatural --lag=100 --loss=0.02

echo "== Scénario 17 (J6) : PANNE DE L'HÔTE (processus tué) puis reprise au début du dernier secteur, invité qui revient, intrus refusé"
SAVE17="$OUT/save17"; rm -rf "$SAVE17"; mkdir -p "$SAVE17"
SAVE17_GD=$(cygpath -m "$SAVE17" 2>/dev/null || echo "$SAVE17")
run --host --bind=127.0.0.1 --port=24690 --hero=sabreur --save-dir="$SAVE17_GD" --net-test=host_crash_1 > "$OUT/17_hote_avant.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24690 --hero=mage --token=jeton-panne17 --stay --net-test=expect_host_loss > "$OUT/17_invite_avant.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT|PLANTAGE" "$OUT/17_hote_avant.log"
if grep -q "PLANTAGE SIMULE" "$OUT/17_hote_avant.log" && ! grep -q "NETRESULT.*[1-9] echec" "$OUT/17_hote_avant.log" && [ -f "$SAVE17/reprise.sav" ]; then echo "  ok    hôte tué en pleine expédition (code $HC ; point de reprise laissé sur le disque)"; else echo "  ECHEC panne de l hôte non reproduite"; FAIL=1; fi
if grep -q "NET ECHEC" "$OUT/17_hote_avant.log"; then FAIL=1; fi
verdict "invité : perte de l'hôte gérée" $CC
run --host --bind=127.0.0.1 --port=24690 --hero=sabreur --save-dir="$SAVE17_GD" --resume --net-test=host_crash_2 > "$OUT/17_hote_reprise.log" 2>&1 & H=$!
sleep 2
run --join=127.0.0.1 --port=24690 --hero=sabreur --token=intrus-1717 --net-test=client_refused > "$OUT/17_intrus.log" 2>&1
IC=$?
sleep 1
run --join=127.0.0.1 --port=24690 --hero=sabreur --token=jeton-panne17 --net-test=relay_client > "$OUT/17_invite_retour.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/17_hote_reprise.log"
grep -E "NET refus" "$OUT/17_intrus.log"
verdict "processus hôte (reprise)" $HC; verdict "intrus refusé (place réservée)" $IC; verdict "invité revenu" $CC
echo "== Scénario 18 (J7) : soin rare et trouvaille pris par l'invité, entraide des ennemis affichée chez lui"
run_pair 18_j7 24700 j7

echo "== Scénario 19 (J7) : idem avec 100 ms par sens et 2 % de pertes"
run_pair 19_j7_lag 24701 j7 --lag=100 --loss=0.02
echo "== Scénario 20 (T-06) : attaques quasi simultanées de camps opposés, une par processus (arbitrage de l'hôte, un seul camp, un seul chef des deux côtés)"
run_pair 20_arbitrage 24710 arbitration

echo "== Scénario 21 (T-15) : combo élémentaire + attaques simultanées à deux processus (PV exacts identiques, la chaîne s'arrête)"
run_pair 21_combo_simultane 24711 combo_sim

echo "== Scénario 22 (T-16) : l'invité équipé perd seul sa connexion, la session continue, il revient avec son jeton (identité et inventaire identiques)"
MARK22="$OUT/22_marqueur"; rm -f "$MARK22"
run --host --bind=127.0.0.1 --port=24712 --hero=sabreur --encounter=training --net-test=reconnect_equipped --marker="$MARK22" > "$OUT/22_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24712 --hero=mage --token=jeton-equipe22 --net-test=client > "$OUT/22_invite1.log" 2>&1
C1=$?
# L'invité ne revient qu'une fois que l'hôte a constaté qu'il poursuit seul (marqueur posé par l'hôte).
for _ in $(seq 1 300); do [ -f "$MARK22" ] && break; sleep 0.2; done
[ -f "$MARK22" ] || { echo "  ECHEC marqueur de l'hôte absent"; FAIL=1; }
run --join=127.0.0.1 --port=24712 --hero=mage --token=jeton-equipe22 --net-test=client > "$OUT/22_invite2.log" 2>&1
C2=$?
wait $H; HC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/22_hote.log"
verdict "processus hôte" $HC; verdict "invité n°1 (part)" $C1; verdict "invité n°2 (revient)" $C2
echo "== Scénario 23 (J8-b u5) : route A en carte J8 du réservoir, reconstruction normale (même identité, mêmes surfaces et placements des deux côtés)"
run_pair 23_j8_a_normal 24720 j8map --generated --route=A --mode=normal

echo "== Scénario 24 (J8-b u5) : route B en carte J8, reconstruction normale"
run_pair 24_j8_b_normal 24721 j8map --generated --route=B --mode=normal

echo "== Scénario 25 (J8-b u5) : divergence FORCÉE route A (l'invité refuse sa carte, attend en chargement sans terrain J7, reçoit la grille de l'hôte)"
run_pair 25_j8_a_diverge 24722 j8map --generated --route=A --mode=diverge --diverge --grid-delay=2500

echo "== Scénario 26 (J8-b u5) : réponse TARDIVE : l'hôte change de visite du même secteur (route B) pendant l'attente et n'envoie pas la réponse périmée ; l'invité converge sur la nouvelle visite"
run_pair 26_j8_b_tardive 24723 j8map --generated --route=B --mode=late --diverge --grid-delay=2500

echo "== Scénario 27 (J8-b u5) : réponse d'une AUTRE IDENTITÉ (falsifiée une fois) ignorée, la suivante acceptée (route A)"
run_pair 27_j8_a_identite 24724 j8map --generated --route=A --mode=tamper --diverge --grid-tamper

echo "== Scénario 28 (J8-b u5) : PANNE de l'hôte en J8 (route B) puis reprise : même carte, l'invité revient et valide la grille de l'hôte"
SAVE28="$OUT/save28"; rm -rf "$SAVE28"; mkdir -p "$SAVE28"
SAVE28_GD=$(cygpath -m "$SAVE28" 2>/dev/null || echo "$SAVE28")
MARK28="$OUT/28_marqueur"; rm -f "$MARK28"
run --host --bind=127.0.0.1 --port=24725 --hero=sabreur --save-dir="$SAVE28_GD" --generated --route=B --marker="$MARK28" --net-test=j8_resume_1 > "$OUT/28_hote_avant.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24725 --hero=mage --token=jeton-panne28 --stay --net-test=expect_host_loss > "$OUT/28_invite_avant.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT|PLANTAGE" "$OUT/28_hote_avant.log"
if grep -q "PLANTAGE SIMULE" "$OUT/28_hote_avant.log" && ! grep -q "NET ECHEC" "$OUT/28_hote_avant.log" && [ -f "$SAVE28/reprise.sav" ] && [ -f "$MARK28" ]; then echo "  ok    hôte tué en J8 (point de reprise et marqueur laissés)"; else echo "  ECHEC panne de l hôte J8 non reproduite"; FAIL=1; fi
verdict "invité : perte de l'hôte gérée" $CC
run --host --bind=127.0.0.1 --port=24725 --hero=sabreur --save-dir="$SAVE28_GD" --resume --marker="$MARK28" --grid-delay=500 --net-test=j8_resume_2 > "$OUT/28_hote_reprise.log" 2>&1 & H=$!
sleep 2
run --join=127.0.0.1 --port=24725 --hero=sabreur --token=jeton-panne28 --diverge --net-test=relay_client > "$OUT/28_invite_retour.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/28_hote_reprise.log"
verdict "processus hôte (reprise J8)" $HC; verdict "invité revenu" $CC
echo "== Scénario 29 (J8-b u5) : réponse périmée reçue AVANT le 1er instantané de la nouvelle visite (route A), ignorée car la visite est annoncée en fiable"
run_pair 29_j8_avant_instantane 24726 j8map --generated --route=A --mode=prefirst --diverge --grid-delay=2000 --stale-reply

echo "== Scénario 30 (J8-b u5) : commandes de l'invité neutralisées pendant le chargement (côté invité, puis côté hôte avec une fuite forcée)"
run_pair 30_j8_commandes 24727 j8map --generated --route=A --mode=gate --diverge --grid-delay=3000
run_pair 30b_j8_commandes_fuite 24728 j8map --generated --route=B --mode=gate --diverge --grid-delay=3000 --leak-input

echo "== Scénario 31 (J8-b u5) : délai d'attente dépassé (3 s simulés) : erreur claire, puis « Réessayer » aboutit (route B)"
run_pair 31_j8_delai 24729 j8map --generated --route=B --mode=timeout --diverge --grid-delay=60000 --load-timeout=3

echo "== Scénario 33 (J8-b u8-10) : sites fixes creusés (refuge, carrefour) : l'invité reconstruit la même grille, mêmes surfaces et placements, aucune grille demandée"
run_pair 33_j8_sites 24731 j8site --generated --mode=normal

echo "== Scénario 34 (J8-b u8-10) : invité d'une autre version des sites : refus clair, aucun terrain jouable, héros figé"
run_pair 34_j8_sites_version 24732 j8site --generated --mode=shift --site-shift

echo "== Scénario 35 (PNJ) : l'invité voit les PNJ du refuge (mêmes places, mêmes répliques) et leur parle dans SA boîte, héros immobile"
run_pair 35_pnj 24733 pnj

echo "== Scénario 36 (PNJ) : idem au refuge creusé (J8)"
run_pair 36_pnj_j8 24734 pnj --generated

echo "== Scénario 32 (J8-b u5) : invité d'un autre protocole refusé proprement"
run --host --bind=127.0.0.1 --port=24730 --hero=sabreur --net-test=j8_version > "$OUT/32_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24730 --hero=mage --token=jeton-version32 --net-test=client_version > "$OUT/32_invite.log" 2>&1 & C=$!
wait $H; HC=$?; wait $C; CC=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/32_hote.log"; grep -E "NET refus" "$OUT/32_invite.log"
verdict "processus hôte" $HC; verdict "invité (version refusée)" $CC
fi

# Attendre un signal du pilote, avec une limite et un arrêt anticipé si l'hôte sort.
wait_net_signal() {
	local pid=$1 log=$2 signal=$3 deadline=$((SECONDS + 75))
	until grep -Fq -- "$signal" "$log"; do
		if ! kill -0 "$pid" 2>/dev/null || (( SECONDS >= deadline )); then
			return 1
		fi
		sleep 0.2
	done
}

if net_group b 37 38; then
echo "== Scénario 37 : l'hôte protocole 10 refuse les protocoles 3, 4 et 9"
RUN_TIMEOUT=360 run --host --bind=127.0.0.1 --port=24735 --hero=sabreur --net-test=j8_previous > "$OUT/37_hote.log" 2>&1 & H=$!
if wait_net_signal "$H" "$OUT/37_hote.log" "NET info : hote pret"; then
	for protocol in 3 4 9; do
		RUN_TIMEOUT=100 run --join=127.0.0.1 --port=24735 --hero=mage --token=jeton-version37 --net-test=client_version --protocol="$protocol" --stay > "$OUT/37_invite${protocol}.log" 2>&1
		verdict "invité protocole $protocol (refusé)" $?
		grep -E "^NET (refus|ECHEC)" "$OUT/37_invite${protocol}.log"
	done
else
	verdict "hôte du scénario 37 prêt" 1
fi
wait "$H"; verdict "processus hôte" $?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/37_hote.log"

echo "== Scénario 38 : victoire et profil invité après reconnexion"
PROFILE38=$(mktemp -d "$OUT/38_profil.XXXXXX") || exit 1
MARK38="$PROFILE38/reconnexion"
RUN_TIMEOUT=360 run --host --bind=127.0.0.1 --port=24736 --hero=sabreur --encounter=training --net-test=host_guest_profile --marker="$MARK38" > "$OUT/38_hote.log" 2>&1 & H=$!
if wait_net_signal "$H" "$OUT/38_hote.log" "NET info : hote pret"; then
	RUN_TIMEOUT=100 run --join=127.0.0.1 --port=24736 --hero=mage --token=jeton-profil38 --net-test=client_guest_profile --stay --save-dir="$PROFILE38/invite" > "$OUT/38_invite1.log" 2>&1
	verdict "invité après victoire" $?
	if wait_net_signal "$H" "$OUT/38_hote.log" "NET info : marqueur pose (profil_reconnexion)" && [ -f "$MARK38" ]; then
		RUN_TIMEOUT=100 run --join=127.0.0.1 --port=24736 --hero=mage --token=jeton-profil38 --net-test=client_guest_profile_reconnect --stay --save-dir="$PROFILE38/invite" > "$OUT/38_invite2.log" 2>&1
		verdict "invité après reconnexion" $?
	else
		verdict "marqueur de reconnexion" 1
	fi
else
	verdict "hôte du scénario 38 prêt" 1
fi
wait "$H"; verdict "processus hôte" $?
grep -hE "^NET (ok|ECHEC)|NETRESULT" "$OUT"/38_*.log

# Aide : paire hôte + invité avec COUPURE de l'invité en pleine expédition puis reprise (nouvelle instance, même jeton).
fi

run_pair_cut() { # nom, port, scénario hôte, options communes
	local name=$1 port=$2 scen=$3; shift 3
	local mark="$OUT/${name}_marqueur"; rm -f "$mark"
	local host_save=() guest_save=()
	if [ -n "${PAIR_SAVE_ROOT:-}" ]; then
		host_save=("--save-dir=$PAIR_SAVE_ROOT/hote")
		guest_save=("--save-dir=$PAIR_SAVE_ROOT/invite")
	fi
	RUN_TIMEOUT=400 run --host --bind=127.0.0.1 --port=$port --hero="${PAIR_HOST_HERO:-sabreur}" --net-test=$scen --marker="$mark" "${host_save[@]}" "$@" > "$OUT/${name}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	RUN_TIMEOUT=400 run --join=127.0.0.1 --port=$port --hero=mage --token=jeton-$name --net-test=relay_client "${guest_save[@]}" "$@" > "$OUT/${name}_invite1.log" 2>&1
	local c1=$?
	for _ in $(seq 1 600); do [ -f "$mark" ] && break; sleep 0.2; done
	[ -f "$mark" ] || { echo "  ECHEC marqueur de coupure absent"; FAIL=1; }
	RUN_TIMEOUT=400 run --join=127.0.0.1 --port=$port --hero=mage --token=jeton-$name --net-test=relay_client "${guest_save[@]}" "$@" > "$OUT/${name}_invite2.log" 2>&1 & local c=$!
	wait $h; local hc=$?; wait $c; local cc=$?
	grep -E "^NET (ok|ECHEC|mesure)|NETRESULT" "$OUT/${name}_hote.log"
	verdict "processus hôte" $hc; verdict "invité (part)" $c1; verdict "invité (revient)" $cc
}

if net_group a {39..45}; then
echo "== Scénario 39 (preuves) : Internet simulé, réactivité de l'invité à 80 ms par sens et 2 % de pertes, puis 150 ms et 5 %"
run_pair 39_latence_80 24740 latency --lag=80 --loss=0.02
run_pair 39_latence_150 24741 latency --lag=150 --loss=0.05

echo "== Scénario 40 (preuves) : expédition complète route A, 80 ms par sens, 2 % de pertes, coupure de l'invité puis reprise"
run_pair_cut 40_coupure_a_80 24742 route_a_cut --lag=80 --loss=0.02

echo "== Scénario 41 (preuves) : expédition complète route A, 150 ms par sens, 5 % de pertes, coupure de l'invité puis reprise"
run_pair_cut 41_coupure_a_150 24743 route_a_cut --lag=150 --loss=0.05

echo "== Scénario 42 (preuves) : expédition complète route B, 80 ms par sens, 2 % de pertes, coupure de l'invité puis reprise"
run_pair_cut 42_coupure_b_80 24744 route_b_cut --lag=80 --loss=0.02

echo "== Scénario 43 (V2.8) : expédition complète route B avec le bestiaire (monstres, récompenses de l'invité)"
net_progression_43

echo "== Scénario 44 (corruption) : route classique, méta et cible sous 150 ms par sens et 5 % de pertes simulées, avec reconnexion"
run_pair_cut 44_corruption_duo 24746 corruption_duo --lag=150 --loss=0.05

echo "== Scénario 45 : ultimes distincts au Refuge, passage et reconnexion sous 150 ms par sens et 5 % de pertes simulées"
run_pair_cut 45_ultimes_duo 24747 ultimes_duo --lag=150 --loss=0.05

fi

if net_group b {46..59}; then
echo "== Scénario 46 : identités coop V4 des trois biomes, 80 ms par sens et 2 % de pertes"
run_pair 46_puits 24748 coop_biomes --coop-biomes-trial --biome-exit=exit_a --lag=80 --loss=0.02
run_pair 46_cretes 24749 coop_biomes --coop-biomes-trial --biome-exit=exit_b --lag=80 --loss=0.02
run_pair 46_foret 24750 coop_biomes --coop-biomes-trial --biome-exit=exit_c --lag=80 --loss=0.02

echo "== Scénario 47 : blocages et repli coop V4, 150 ms par sens et 5 % de pertes"
run_pair 47_grille 24751 coop_biomes --coop-biomes-trial --lag=150 --loss=0.05 --mode=grid --diverge --grid-delay=3000 --leak-input
run_pair 47_plan 24752 coop_biomes --coop-biomes-trial --lag=150 --loss=0.05 --mode=plan --coop-plan-difference --leak-input
run_pair 47_tardive 24753 coop_biomes --coop-biomes-trial --lag=150 --loss=0.05 --mode=late --diverge --grid-delay=1700 --stale-reply
run --host --bind=127.0.0.1 --port=24754 --hero=sabreur --net-test=coop_biomes --coop-biomes-trial --mode=capability --lag=150 --loss=0.05 > "$OUT/47_capacite_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24754 --hero=mage --token=jeton-47-capacite --net-test=coop_biomes_client --coop-biomes-trial --lag=150 --loss=0.05 > "$OUT/47_capacite_invite.log" 2>&1
CC=$?
run --join=127.0.0.1 --port=24754 --hero=mage --token=jeton-47-capacite --net-test=coop_biomes_ancien --coop-biomes-trial --lag=150 --loss=0.05 > "$OUT/47_capacite_ancien.log" 2>&1
CA=$?
wait $H; HC=$?
grep -E "^NET (ok|ECHEC|refus)|NETRESULT" "$OUT/47_capacite_hote.log" "$OUT/47_capacite_ancien.log"
verdict "coop V4 capacité, hôte" $HC
verdict "coop V4 capacité, invité compatible" $CC
verdict "coop V4 capacité, invité sans capacité" $CA

echo "== Scénario 48 : aller-retour par la galerie de la Forêt, 80 ms par sens et 2 % de pertes"
run_pair 48_galerie 24755 coop_biomes_lot2 --coop-biomes-trial --lag=80 --loss=0.02

echo "== Scénario 49 : portes séparées, attente et réanimation, 150 ms par sens et 5 % de pertes"
run_pair 49_portes 24756 coop_biomes_lot2 --coop-biomes-trial --lag=150 --loss=0.05 --portes-critiques

echo "== Scénario 50 : cartes, cave secrète et trajet après le Souverain, 80 ms par sens et 2 % de pertes"
run_pair 50_secret 24757 coop_biomes_lot3 --coop-biomes-trial --travel-case=secret --lag=80 --loss=0.02

echo "== Scénario 51 : voyages rapides aller-retour, 80 ms par sens et 2 % de pertes"
run_pair 51_puits 24758 coop_biomes_lot3 --coop-biomes-trial --travel-case=puits --lag=80 --loss=0.02
run_pair 51_foret 24759 coop_biomes_lot3 --coop-biomes-trial --travel-case=foret --lag=80 --loss=0.02

echo "== Scénario 52 : arbitrage, refus et déconnexion, 150 ms par sens et 5 % de pertes"
run_pair 52_voyages 24760 coop_biomes_lot3 --coop-biomes-trial --travel-case=critical --lag=150 --loss=0.05
run_pair 52_combat 24761 coop_biomes_lot3 --coop-biomes-trial --travel-case=foret_combat --lag=150 --loss=0.05

echo "== Scénario 53 : or et achats par place, 150 ms par sens et 5 % de pertes"
run_pair 53_or 24762 coop_biomes_lot4 --coop-biomes-trial --bestiaire --lag=150 --loss=0.05
run_pair 53_sans_cible 24763 coop_biomes_lot4 --coop-biomes-trial --bestiaire --lag=150 --loss=0.05 --sans-cible

run_lot5() {
	local name=$1 port=$2 lag=$3 loss=$4 cut=$5
	local profiles
	profiles=$(mktemp -d "$OUT/lot5.XXXXXX") || { verdict "$name dossiers de profil" 1; return; }
	profiles=$(cd "$profiles" && pwd)
	local shared=(--coop-biomes-trial --bestiaire "--port=$port" --hero=faucheuse "--lag=$lag" "--loss=$loss")
	local guest=(--join=127.0.0.1 "--token=jeton-$name" --net-test=coop_biomes_lot5_client "--save-dir=$profiles/invite")
	local cut_host=()
	if [ "$cut" = yes ]; then cut_host=(--coupure-recu); fi
	run --host --bind=127.0.0.1 --net-test=coop_biomes_lot5 "--save-dir=$profiles/hote" \
		"${shared[@]}" "${cut_host[@]}" > "$OUT/${name}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	local cc
	if [ "$cut" = yes ]; then
		run "${guest[@]}" "${shared[@]}" --couper-recu > "$OUT/${name}_invite_coupe.log" 2>&1
		cc=$?
		if [ "$cc" -ne 137 ] || ! grep -q '^NET lot 5 : profil écrit' "$OUT/${name}_invite_coupe.log"; then
			if [ "$cc" -eq 0 ]; then cc=1; fi
			verdict "premier invité coupé avant confirmation" "$cc"
		elif ! wait_net_signal "$h" "$OUT/${name}_hote.log" "NET ok    Gains V4 : coupure avant confirmation observée"; then
			verdict "coupure de l’invité détectée par l’hôte" 1
			cc=1
		else
			cc=0
		fi
		if [ "$cc" -ne 0 ]; then
			wait "$h"
			grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${name}_hote.log"
			return
		fi
	fi
	run "${guest[@]}" "${shared[@]}" > "$OUT/${name}_invite.log" 2>&1 & local c=$!
	wait "$h"; local hc=$?; wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${name}_hote.log"
	verdict "processus hôte $name" "$hc"
	verdict "processus invité $name" "$cc"
}

echo "== Scénario 54 : âmes et participation, 80 ms par sens et 2 % de pertes"
run_lot5 54_ames_xp 24764 80 0.02 no
echo "== Scénario 55 : renvoi après coupure avant confirmation, 150 ms par sens et 5 % de pertes"
run_lot5 55_recus 24765 150 0.05 yes
echo "== Scénario 56 : route A historique, 80 ms par sens et 2 % de pertes"
RUN_TIMEOUT=150 run_pair 56_route_a_historique 24766 route_a --route-limit=120 --lag=80 --loss=0.02

run_lot6() {
	local name=$1 port=$2 lag=$3 loss=$4 phase=$5
	local dir
	dir=$(mktemp -d "$OUT/lot6.XXXXXX") || { verdict "$name dossiers de reprise" 1; return; }
	dir=$(cd "$dir" && pwd)
	local shared=(--coop-biomes-trial --bestiaire "--port=$port" "--lag=$lag" "--loss=$loss")
	local host=(--host --bind=127.0.0.1 --hero=sabreur "--save-dir=$dir/hote")
	local guest=(--join=127.0.0.1 --hero=mage --stay "--save-dir=$dir/invite")
	local h c hc cc
	if [ "$phase" = coupure ]; then
		run "${shared[@]}" "${host[@]}" --net-test=coop_biomes_lot6_coupure "--marker=$dir/pret" \
			> "$OUT/${name}_hote.log" 2>&1 & h=$!
		sleep 1.5
		run "${shared[@]}" "${guest[@]}" --net-test=relay_client --couper-au-seuil \
			> "$OUT/${name}_invite1.log" 2>&1
		cc=$?
		if [ "$cc" -ne 137 ] || ! grep -q '^NET lot 6 : invité coupé au seuil' "$OUT/${name}_invite1.log"; then
			verdict "$name coupure au seuil" 1
		fi
		for _ in $(seq 1 100); do
			[ -s "$dir/pret" ] && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if [ ! -s "$dir/pret" ]; then
			verdict "$name combat en l’absence de l’invité" 1
			wait "$h"
			grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${name}_hote.log"
			return
		fi
	else
		run "${shared[@]}" "${host[@]}" --net-test=coop_biomes_lot6_panne \
			> "$OUT/${name}_hote1.log" 2>&1 & h=$!
		sleep 1.5
		run "${shared[@]}" "${guest[@]}" --net-test=expect_host_loss \
			> "$OUT/${name}_invite1.log" 2>&1 & c=$!
		wait "$h"; hc=$?
		wait "$c"; cc=$?
		grep -E "^NET (ok|ECHEC|lot 6)|NETRESULT" "$OUT/${name}_hote1.log"
		verdict "$name perte de l’hôte détectée" "$cc"
		if [ "$hc" -ne 137 ] || ! grep -q '^NET lot 6 : crédit 3/2 écrit' "$OUT/${name}_hote1.log"; then
			verdict "$name panne après écriture du crédit" 1
			return
		fi
		local resume_args=()
		if [ "$phase" = secours ]; then
			printf '%s\n' '{}' > "$dir/hote/reprise.sav"
			resume_args=(--secours)
		fi
		run "${shared[@]}" "${host[@]}" --net-test=coop_biomes_lot6_reprise --resume "${resume_args[@]}" \
			> "$OUT/${name}_hote.log" 2>&1 & h=$!
		sleep 1.5
	fi
	run "${shared[@]}" "${guest[@]}" --net-test=relay_client > "$OUT/${name}_invite.log" 2>&1 & c=$!
	wait "$h"; hc=$?
	wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${name}_hote.log"
	verdict "$name hôte" "$hc"
	verdict "$name invité relancé avec son jeton" "$cc"
}

echo "== Scénario 57 : invité coupé au seuil, 80 ms par sens et 2 % de pertes"
run_lot6 57_reconnexion 24767 80 0.02 coupure
echo "== Scénarios 58–59 : panne après le crédit 3/2, avec et sans corruption du principal"
run_lot6 58_reprise 24768 150 0.05 panne
run_lot6 59_secours 24769 150 0.05 secours

fi

# Exercices du lot 7 sur le lancement public, sans argument d’essai.
COOP_FLOW_ARGS=()
if net_group a {60..62}; then
echo "== Scénario 60 : les trois départs publics à deux, combat et retour au Refuge"
RUN_TIMEOUT=310 run_pair 60_puits 24770 coop_biomes_lot7 --bestiaire --biome-exit=exit_a --lag=80 --loss=0.02
PAIR_HOST_HERO=mage PAIR_GUEST_HERO=sabreur RUN_TIMEOUT=310 run_pair 60_cretes 24771 coop_biomes_lot7 --bestiaire --biome-exit=exit_b --lag=80 --loss=0.02
RUN_TIMEOUT=310 run_pair 60_foret 24772 coop_biomes_lot7 --bestiaire --biome-exit=exit_c --lag=80 --loss=0.02

run_lot7_reconnect() {
	local dir h hc cc
	dir=$(mktemp -d "$OUT/lot7_detour.XXXXXX") || { verdict "lot 7 dossier détour" 1; return; }
	local shared=(--port=24773 --bestiaire --biome-exit=exit_c --lot7-detour --lag=150 --loss=0.05)
	local guest=(--join=127.0.0.1 --hero=mage --token=jeton-lot7-detour --net-test=relay_client)
	RUN_TIMEOUT=310 run "${shared[@]}" --host --bind=127.0.0.1 --hero=sabreur --net-test=coop_biomes_lot7 "--marker=$dir/pret" \
		> "$OUT/61_hote.log" 2>&1 & h=$!
	sleep 1.5
	run "${shared[@]}" "${guest[@]}" > "$OUT/61_invite1.log" 2>&1
	cc=$?
	verdict "détour : première connexion" "$cc"
	for _ in $(seq 1 300); do
		[ -s "$dir/pret" ] && break
		kill -0 "$h" 2>/dev/null || break
		sleep 0.2
	done
	if [ -s "$dir/pret" ]; then
		run "${shared[@]}" "${guest[@]}" > "$OUT/61_invite2.log" 2>&1
		cc=$?
		verdict "détour : invité reconnecté" "$cc"
	else
		verdict "détour : combat pendant la coupure" 1
	fi
	wait "$h"; hc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/61_hote.log"
	verdict "détour et voyage rapide : hôte" "$hc"
}

run_lot7_legacy() {
	local dir h c hc cc
	dir=$(mktemp -d "$OUT/lot7_legacy.XXXXXX") || { verdict "lot 7 dossier historique" 1; return; }
	local shared=(--port=24774 --lag=80 --loss=0.02)
	local host=(--host --bind=127.0.0.1 --hero=sabreur "--save-dir=$dir")
	local guest=(--join=127.0.0.1 --hero=mage --token=jeton-lot7-historique --net-test=relay_client)
	run "${shared[@]}" "${host[@]}" --net-test=lot7_legacy_record --net-test-legacy-coop > "$OUT/62_hote1.log" 2>&1 & h=$!
	sleep 1.5
	run "${shared[@]}" "${guest[@]}" > "$OUT/62_invite1.log" 2>&1 & c=$!
	wait "$h"; hc=$?
	wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/62_hote1.log"
	verdict "seuil historique : hôte" "$hc"
	verdict "seuil historique : invité" "$cc"
	if [ "$hc" -ne 0 ] || [ "$cc" -ne 0 ]; then return; fi
	RUN_TIMEOUT=235 run "${shared[@]}" "${host[@]}" --net-test=lot7_legacy_resume --resume --route-limit=200 > "$OUT/62_hote2.log" 2>&1 & h=$!
	sleep 1.5
	RUN_TIMEOUT=235 run "${shared[@]}" "${guest[@]}" > "$OUT/62_invite2.log" 2>&1 & c=$!
	wait "$h"; hc=$?
	wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/62_hote2.log"
	verdict "ancienne reprise : hôte public" "$hc"
	verdict "ancienne reprise : place et retour de l’invité" "$cc"
}

echo "== Scénario 61 : détour et voyage rapide après reconnexion, 150 ms par sens et 5 % de pertes"
run_lot7_reconnect
echo "== Scénario 62 : reprise de B au format historique depuis le lancement public"
run_lot7_legacy

fi

if net_group b {63..75}; then
echo "== Scénario 63 : Veilleur en duo, coupure pendant l’annonce, relève et sortie à deux"
PROFILE63=$(mktemp -d "$OUT/63_profils.XXXXXX") || exit 1
PAIR_SAVE_ROOT="$PROFILE63" run_pair_cut 63_final_lot5 24775 final_lot5 --coop-biomes-trial --lag=80 --loss=0.02

echo "== Scénario 64 (P04, essai) : Mage de l'invité, C C C puis T, avec et sans voie, 150 ms par sens et 5 % de pertes"
run_pair 64_mage_f4 24776 mage_f4 --lag=150 --loss=0.05

echo "== Scénario 65 (P04, G06) : invité coupé en pleine conversation au refuge, puis retour, 150 ms par sens et 5 % de pertes"
run_pair_cut 65_pnj_coupure 24777 pnj_cut --lag=150 --loss=0.05

echo "== Scénario 66 : Organica, du Veilleur à la première salle avec la carte confirmée des deux côtés"
organica_save=$(mktemp -d "$OUT/66_organica.XXXXXX") || exit 1
PAIR_SAVE_ROOT="$organica_save" run_pair_cut 66_organica 24778 organica_coop --dev --organica-trial --coop-biomes-trial --lag=80 --loss=0.02
run --host --bind=127.0.0.1 --port=24779 --hero=sabreur --net-test=organica_coop_resume --dev --organica-trial --coop-biomes-trial --resume --save-dir="$organica_save/hote" > "$OUT/66_reprise_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24779 --hero=mage --token=jeton-66_organica --net-test=relay_client --coop-biomes-trial --save-dir="$organica_save/invite" > "$OUT/66_reprise_invite.log" 2>&1 & C=$!
wait "$H"; HC=$?; wait "$C"; CC=$?
verdict "Organica reprise hôte" "$HC"; verdict "Organica reprise invité" "$CC"
# Le dernier seuil du processus précédent est celui écrit au hall après la prise.
run --host --bind=127.0.0.1 --port=24780 --hero=sabreur --net-test=organica_coop_consumed_resume --dev --organica-trial --coop-biomes-trial --resume --save-dir="$organica_save/hote" > "$OUT/66_prise_reprise_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24780 --hero=mage --token=jeton-66_organica --net-test=relay_client --coop-biomes-trial --save-dir="$organica_save/invite" > "$OUT/66_prise_reprise_invite.log" 2>&1 & C=$!
wait "$H"; HP=$?; wait "$C"; CP=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT"/66_{reprise,prise_reprise}_hote.log
verdict "Organica reprise après prise, hôte" "$HP"; verdict "Organica reprise après prise, invité" "$CP"

# Chaque cas repart du même seuil, jamais de la sauvegarde du cas précédent.
for split_case in reconnect secours menu mort mirror mirror_grid mirror_legacy mirror_death mirror_retry mirror_retry_host mirror_retry_guest mirror_retry_menu ordinary_quit ordinary_death terminal_depart; do
	mkdir -p "$organica_save/$split_case"
	cp -a "$organica_save/hote_organica" "$organica_save/invite" "$organica_save/$split_case/" || exit 1
done

echo "== Scénario 67 : Organica, passage séparé et retour de l’hôte au seuil commun"
run --host --bind=127.0.0.1 --port=24781 --hero=sabreur --net-test=organica_split_one --dev --organica-trial --organica-split-trial --coop-biomes-trial --resume --save-dir="$organica_save/hote" > "$OUT/67_split_hote.log" 2>&1 & H=$!
sleep 1.5
run --join=127.0.0.1 --port=24781 --hero=mage --token=jeton-66_organica --net-test=relay_client --organica-split-trial --coop-biomes-trial --save-dir="$organica_save/invite" > "$OUT/67_split_invite.log" 2>&1 & C=$!
wait "$H"; HS=$?; wait "$C"; CS=$?
grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT"/67_split_hote.log
verdict "Organica séparation, hôte" "$HS"; verdict "Organica séparation, invité" "$CS"

run_split_cut() {
	local mode=$1 port=$2 label=$3 root="$organica_save/$1" mark="$OUT/$3_marqueur"
	rm -f "$mark"
	local flags=(--organica-split-trial --coop-biomes-trial --lag=80 --loss=0.02)
	run --host --bind=127.0.0.1 --port="$port" --hero=sabreur --net-test=organica_split_one --dev --organica-trial --resume \
		--organica-split-cut="$mode" --marker="$mark" --save-dir="$root/hote" "${flags[@]}" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test=relay_client \
		--organica-split-cut --save-dir="$root/invite" "${flags[@]}" > "$OUT/${label}_invite1.log" 2>&1 & local c1=$!
	local attempts=0
	while [ ! -f "$mark" ] && kill -0 "$h" 2>/dev/null && [ "$attempts" -lt 200 ]; do
		sleep 0.2
		attempts=$((attempts + 1))
	done
	local cc2=1 cc_other=1
	if [ -f "$mark" ]; then
		run --join=127.0.0.1 --port="$port" --hero=sabreur --token=jeton-autre-invite --net-test=client_refused \
			--save-dir="$root/autre" "${flags[@]}" > "$OUT/${label}_autre.log" 2>&1
		cc_other=$?
		run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test=relay_client \
			--save-dir="$root/invite" "${flags[@]}" > "$OUT/${label}_invite2.log" 2>&1
		cc2=$?
	else
		echo "  ECHEC marqueur de reconnexion absent"
		kill "$c1" 2>/dev/null || true
	fi
	wait "$h"; local hc=$?
	wait "$c1"; local cc1=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
	verdict "Organica $mode, hôte" "$hc"
	verdict "Organica $mode, premier invité" "$cc1"
	verdict "Organica $mode, autre invité refusé" "$cc_other"
	verdict "Organica $mode, invité réservé de retour" "$cc2"
}

echo "== Scénario 68 : Organica, coupure pendant le maintien et même invité de retour dans sa salle"
run_split_cut reconnect 24782 68_split_reconnect

echo "== Scénario 69 : Organica, retour de secours sans invité, puis reconnexion au même seuil"
run_split_cut secours 24783 69_split_secours

run_split_exit() {
	local mode=$1 port=$2 label=$3 root="$organica_save/$1"
	local mark="$OUT/$3_sortie" ready="$OUT/$3_sortie.relance"
	local cut=() guest_scenario=expect_host_loss
	if [ "$mode" = menu ]; then
		cut=(--organica-split-cut=secours)
		guest_scenario=relay_client
	fi
	rm -f "$mark" "$ready"
	local flags=(--organica-split-trial --coop-biomes-trial --lag=80 --loss=0.02)
	run --host --bind=127.0.0.1 --port="$port" --hero=sabreur --dev --organica-trial --resume \
		--net-test=organica_split_one --organica-split-exit="$mode" "${cut[@]}" --marker="$mark" \
		--save-dir="$root/hote" "${flags[@]}" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test="$guest_scenario" \
		--organica-split-cut --save-dir="$root/invite" "${flags[@]}" > "$OUT/${label}_invite.log" 2>&1 & local c=$!
	wait "$c"; local cc=$?
	verdict "Organica $mode, départ ou perte de l’hôte côté invité" "$cc"
	local attempts=0
	while [ ! -f "$ready" ] && kill -0 "$h" 2>/dev/null && [ "$attempts" -lt 100 ]; do
		sleep 0.2
		attempts=$((attempts + 1))
	done
	if [ -s "$ready" ]; then
		# L’hôte n’a jamais quitté son processus : Reprendre a rouvert le port.
		run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test=relay_client \
			--save-dir="$root/invite" "${flags[@]}" > "$OUT/${label}_reprise_invite.log" 2>&1
		cc=$?
	else
		cc=1
	fi
	wait "$h"; local hc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
	verdict "Organica $mode, sortie puis reprise par le menu chez l’hôte" "$hc"
	verdict "Organica $mode, retour et gains de l’invité" "$cc"
}

echo "== Scénario 70 : Organica, menu après secours et reprise par le bouton Reprendre"
run_split_exit menu 24784 70_split_menu

echo "== Scénario 71 : Organica, vrai hôte à terre, sortie protégée puis reprise des gains par le menu"
run_split_exit mort 24786 71_split_mort

echo "== Scénario 72 : Organica, aller-retour solo de l’invité et protection si mise à terre"
run_mirror() {
	local mode=$1 port=$2 label=$3 root="$organica_save/$1"
	mkdir -p "$root"
	local flags=(--organica-split-trial --coop-biomes-trial --lag=80 --loss=0.02)
	local host_flags=(--organica-mirror-trial) guest_flags=(--organica-mirror-trial)
	if [ "$mode" = mirror_legacy ]; then
		host_flags+=(--mirror-legacy)
		guest_flags=()
	elif [ "$mode" = mirror_death ]; then
		host_flags+=(--mirror-death)
	elif [ "$mode" = mirror_grid ]; then
		host_flags+=(--diverge)
		guest_flags+=(--diverge)
	fi
	run --host --bind=127.0.0.1 --port="$port" --hero=sabreur --net-test=organica_mirror_one 		--dev --organica-trial --resume --save-dir="$root/hote" "${flags[@]}" "${host_flags[@]}" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test=relay_client 		--save-dir="$root/invite" "${flags[@]}" "${guest_flags[@]}" > "$OUT/${label}_invite.log" 2>&1 & local c=$!
	wait "$h"; local hc=$?; wait "$c"; local cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
	verdict "Organica $mode, hôte" "$hc"
	verdict "Organica $mode, invité" "$cc"
}
run_mirror mirror 24788 72_mirror
run_mirror mirror_grid 24789 72_mirror_grille
run_mirror mirror_legacy 24790 72_mirror_ancien
run_mirror mirror_death 24795 72_mirror_chute

run_mirror_retry() {
	local mode=$1 port=$2 label=$3 root="$organica_save/mirror_retry"
	if [ "$mode" != continue ]; then root="$root${mode:+_$mode}"; fi
	local marker="$OUT/${label}_seuil"
	rm -f "$marker"
	local flags=(--organica-split-trial --organica-mirror-trial --coop-biomes-trial --lag=80 --loss=0.02)
	local host=(--host --bind=127.0.0.1 --port="$port" --hero=sabreur --dev --organica-trial
		--resume --save-dir="$root/hote" --marker="$marker")
	local guest=(--join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica
		--save-dir="$root/invite")
	local scenario=relay_client crash=()
	if [ "$mode" = host ] || [ "$mode" = menu ]; then scenario=expect_host_loss; fi
	if [ "$mode" = guest ]; then crash=(--mirror-guest-crash); fi
	run "${host[@]}" "${flags[@]}" --net-test=organica_mirror_one --mirror-retry="$mode" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run "${guest[@]}" "${flags[@]}" --net-test="$scenario" "${crash[@]}" > "$OUT/${label}_invite.log" 2>&1 & local c=$!
	local hc cc
	if [ "$mode" = guest ]; then
		wait "$c"; cc=$?
		if [ "$cc" -eq 137 ] && grep -q '^NET COUPURE ORGANICA : invité arrêté' "$OUT/${label}_invite.log"; then
			verdict "Organica nouvel essai : vraie coupure invité avant ACK" 0
		else
			verdict "Organica nouvel essai : vraie coupure invité avant ACK (code $cc)" 1
		fi
		for _ in $(seq 1 60); do
			[ -s "$marker" ] && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if [ ! -s "$marker" ]; then
			wait "$h"
			grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
			verdict "Organica nouvel essai : coupure de l’invité constatée par l’hôte" 1
			return
		fi
		run "${guest[@]}" "${flags[@]}" --net-test=relay_client > "$OUT/${label}_reprise_invite.log" 2>&1 & c=$!
	fi
	wait "$h"; hc=$?; wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC|COUPURE)|NETRESULT" "$OUT/${label}_hote.log"
	verdict "Organica nouvel essai $mode : invité" "$cc"
	if [ "$mode" != host ]; then
		verdict "Organica nouvel essai $mode : hôte" "$hc"
		return
	fi
	if [ "$hc" -ne 137 ] || [ ! -s "$marker" ]; then
		verdict "Organica nouvel essai : vraie coupure hôte après écriture (code $hc)" 1
		return
	fi
	verdict "Organica nouvel essai : vraie coupure hôte après écriture" 0
	run "${host[@]}" "${flags[@]}" --net-test=organica_mirror_restarted > "$OUT/${label}_reprise_hote.log" 2>&1 & h=$!
	sleep 1.5
	run "${guest[@]}" "${flags[@]}" --net-test=relay_client > "$OUT/${label}_reprise_invite.log" 2>&1 & c=$!
	wait "$h"; hc=$?; wait "$c"; cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_reprise_hote.log"
	verdict "Organica nouvel essai : hôte relancé" "$hc"
	verdict "Organica nouvel essai : invité du nouvel hôte" "$cc"
}
run_mirror_retry continue 24801 72_mirror_retry
run_mirror_retry host 24802 72_mirror_retry_hote
run_mirror_retry guest 24803 72_mirror_retry_invite
run_mirror_retry menu 24808 72_mirror_retry_menu

echo "== Scénario 73 : Organica à deux, abandon et défaite ordinaires (essais séparés désactivés)"
run_organica_ordinary_exit() {
	local mode=$1 port=$2 label=$3 root="$organica_save/$1"
	local death=()
	if [ "$mode" = ordinary_death ]; then
		death=(--ordinary-death)
	fi
	run --host --bind=127.0.0.1 --port="$port" --hero=sabreur --net-test=organica_ordinary_exit \
		--dev --organica-trial --coop-biomes-trial --resume --save-dir="$root/hote" "${death[@]}" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.5
	run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --net-test=relay_client \
		--coop-biomes-trial --save-dir="$root/invite" > "$OUT/${label}_invite.log" 2>&1 & local c=$!
	wait "$h"; local hc=$?; wait "$c"; local cc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
	verdict "Organica $mode, hôte" "$hc"
	verdict "Organica $mode, invité" "$cc"
}
run_organica_ordinary_exit ordinary_quit 24791 73_ordinaire_abandon
run_organica_ordinary_exit ordinary_death 24792 73_ordinaire_defaite

echo "== Scénario 74 : défaite intérieure d’Organica, véritable arrêt avant le Refuge et relance (solo / coop)"
run_terminal_solo() {
	timeout -k 5 ${RUN_TIMEOUT:-120} $NICE_OOM "$GODOT" --headless --path . \
		--script res://tests/organica_terminal_solo.gd -- "$@"
}
run_organica_terminal() {
	local mode=$1 port=$2 label=$3 root="$organica_save/$1" fault=${4:-}
	local save_dir="$root/hote" marker="$OUT/$3_preuve"
	mkdir -p "$root"
	rm -f "$marker"
	local opts=(--hero=sabreur --dev --organica-trial --save-dir="$save_dir" --marker="$marker")
	local first second invite=0 launch=run
	if [ -n "$fault" ]; then opts+=(--terminal-fault="$fault"); fi
	if [[ "$mode" == terminal_solo* ]]; then
		opts+=(--terminal-solo)
		launch=run_terminal_solo
		"$launch" "${opts[@]}" --terminal-fixture="$organica_save/terminal_depart/hote_organica" \
			--net-test=organica_terminal_cut > "$OUT/${label}_coupure.log" 2>&1
		first=$?
	else
		cp -a "$organica_save/terminal_depart/." "$root/" || exit 1
		opts+=(--host --bind=127.0.0.1 --port="$port" --coop-biomes-trial --lag=80 --loss=0.02)
		run "${opts[@]}" --resume --net-test=organica_terminal_cut > "$OUT/${label}_coupure.log" 2>&1 & local h=$!
		sleep 1.5
		run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-66_organica --save-dir="$root/invite" \
			--coop-biomes-trial --lag=80 --loss=0.02 --net-test=expect_host_loss > "$OUT/${label}_invite.log" 2>&1 & local c=$!
		wait "$h"; first=$?
		wait "$c"; invite=$?
	fi
	grep -E "^NET (ok|ECHEC|COUPURE)|NETRESULT" "$OUT/${label}_coupure.log"
	if [ "$fault" = foreign ]; then
		verdict "Organica $mode, sauvegarde substituée intacte" "$first"
		return
	fi
	if [ "$first" -ne 137 ] || [ ! -s "$marker" ]; then
		verdict "Organica $mode, vraie coupure avant Refuge (code $first)" 1
		return
	fi
	verdict "Organica $mode, vraie coupure avant Refuge" 0
	verdict "Organica $mode, arrêt de l’hôte constaté côté invité si coop" "$invite"
	"$launch" "${opts[@]}" --resume --net-test=organica_terminal_resume > "$OUT/${label}_reprise.log" 2>&1
	second=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_reprise.log"
	verdict "Organica $mode, relance et clôture de la défaite" "$second"
	"$launch" "${opts[@]}" --resume --net-test=organica_terminal_resume > "$OUT/${label}_seconde_reprise.log" 2>&1
	second=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_seconde_reprise.log"
	verdict "Organica $mode, deuxième relance sans compter deux fois la défaite" "$second"
}
run_organica_terminal terminal_solo 24793 74_terminal_solo
run_organica_terminal terminal_coop 24794 74_terminal_coop
echo "== Scénario 75 : défaite avec panne du principal, secours ancien ou reprise étrangère"
run_organica_terminal terminal_solo_tmp 24796 75_terminal_solo_tmp tmp
run_organica_terminal terminal_coop_tmp 24797 75_terminal_coop_tmp tmp
run_organica_terminal terminal_solo_backup 24798 75_terminal_solo_backup backup
run_organica_terminal terminal_coop_backup 24799 75_terminal_coop_backup backup
run_organica_terminal terminal_solo_foreign 24800 75_reprise_etrangere foreign

fi

if net_group b 76; then
echo "== Scénario 76 : secours de 60 s au premier décrochage du duo"
run_coop_rescue() {
	local mode=$1 port=$2 label="76_rescue_$1"
	local root="$OUT/$label" flag=(--coop-rescue-trial)
	local marker="$root/marker"
	mkdir -p "$root"
	rm -f "$marker"
	if [ "$mode" = off ] || [ "$mode" = replace_off ]; then flag=(); fi
	local common=(--coop-biomes-trial --lag=60 --loss=0.01)
	local host=(--host --bind=127.0.0.1 --port="$port" --dev --hero=sabreur --save-dir="$root/hote"
		--net-test=coop_rescue --rescue-case="$mode" --marker="$marker")
	local guest=(--join=127.0.0.1 --port="$port" --hero=mage --token=jeton-rescue
		--save-dir="$root/invite" --net-test=relay_client)
	RUN_TIMEOUT=195 run "${host[@]}" "${common[@]}" "${flag[@]}" > "$OUT/${label}_hote.log" 2>&1 & local h=$!
	sleep 1.6
	if [ "$mode" = replace_off ]; then
		run "${guest[@]}" "${common[@]}" --net-test=expect_host_loss > "$OUT/${label}_invite.log" 2>&1 & local old=$!
		for _ in $(seq 1 80); do
			grep -q 'prêt au refus OFF' "$marker" 2>/dev/null && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if grep -q 'prêt au refus OFF' "$marker" 2>/dev/null; then
			run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-autre-rescue --net-test=rescue_full_peer 				--save-dir="$root/autre" "${common[@]}" > "$OUT/${label}_refus.log" 2>&1
			verdict "Secours OFF : pair refusé fermé par l’hôte" "$?"
		else verdict "Secours OFF : marqueur de refus absent" 1; fi
		for _ in $(seq 1 80); do
			grep -q 'prêt au remplacement OFF' "$marker" 2>/dev/null && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if grep -q 'prêt au remplacement OFF' "$marker" 2>/dev/null; then
			run "${guest[@]}" "${common[@]}" --save-dir="$root/remplacant" > "$OUT/${label}_retour.log" 2>&1
			verdict "Secours OFF : retour du même jeton" "$?"
		else verdict "Secours OFF : marqueur de remplacement absent" 1; fi
		wait "$old"; verdict "Secours OFF : ancien pair voit une fermeture de l’hôte" "$?"
		wait "$h"; local hc=$?
		grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
		verdict "Secours OFF : hôte" "$hc"
		return
	fi
	local first_invite=()
	local returning_invite=()
	if [ "$mode" = hero_lock ]; then
		first_invite=(--hero=faucheuse --rescue-reaper-profile)
		returning_invite=(--save-dir="$root/invite_sans_deblocage")
	fi
	run "${guest[@]}" "${common[@]}" "${first_invite[@]}" > "$OUT/${label}_invite.log" 2>&1
	local c1=$?
	if [ "$c1" -eq 137 ] && grep -q '^NET COUPURE SECOURS' "$OUT/${label}_invite.log"; then verdict "Secours $mode : vraie coupure invité" 0
	else verdict "Secours $mode : vraie coupure invité ($c1)" 1; fi
	if [ "$mode" != off ] && [ "$mode" != down ]; then
		for _ in $(seq 1 80); do
			[ -s "$marker" ] && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if [ -s "$marker" ]; then
			run --join=127.0.0.1 --port="$port" --hero=mage --token=jeton-autre-rescue --net-test=client_refused \
				--save-dir="$root/autre" "${common[@]}" > "$OUT/${label}_refus.log" 2>&1
			verdict "Secours $mode : autre invité refusé" "$?"
		else verdict "Secours $mode : marqueur de gel absent" 1; fi
	fi
	if [ "$mode" = return ] || [ "$mode" = hero_lock ]; then
		for _ in $(seq 1 80); do
			grep -q 'premier retour interrompu' "$marker" 2>/dev/null && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if grep -q 'premier retour interrompu' "$marker" 2>/dev/null; then
			run "${guest[@]}" "${common[@]}" "${returning_invite[@]}" --rescue-hold-map-ms=9000 > "$OUT/${label}_retour_coupe.log" 2>&1
			local cut_early=$?
			if [ "$cut_early" -eq 137 ] && grep -q '^NET COUPURE SECOURS' "$OUT/${label}_retour_coupe.log"; then
				verdict "Secours : vrai retour coupé avant l’ACK" 0
			else verdict "Secours : vrai retour coupé avant l’ACK ($cut_early)" 1; fi
		else verdict "Secours : marqueur de retour à interrompre absent" 1; fi
	fi
	if [ "$mode" = return ] || [ "$mode" = late ] || [ "$mode" = hero_lock ]; then
		for _ in $(seq 1 80); do
			grep -q 'même jeton autorisé' "$marker" 2>/dev/null && break
			kill -0 "$h" 2>/dev/null || break
			sleep 0.2
		done
		if grep -q 'même jeton autorisé' "$marker" 2>/dev/null; then
			local rejoin=(--rescue-hold-map-ms=1600)
			if [ "$mode" = late ]; then rejoin=(--rescue-hold-map-ms=3500 --net-test=rescue_late_peer); fi
			run "${guest[@]}" "${common[@]}" "${returning_invite[@]}" "${rejoin[@]}" > "$OUT/${label}_retour.log" 2>&1
			local c2=$?
			if [ "$mode" = late ]; then
				verdict "Secours : refus et verdict si carte trop tardive" "$c2"
			elif [ "$c2" -eq 137 ] && grep -q '^NET COUPURE SECOURS' "$OUT/${label}_retour.log"; then
				verdict "Secours : vraie seconde coupure du même invité" 0
			else verdict "Secours : seconde coupure du même invité ($c2)" 1; fi
		else verdict "Secours : marqueur du retour absent" 1; fi
	fi
	wait "$h"; local hc=$?
	grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_hote.log"
	if [ "$mode" = crash ]; then
		local check_crash=1
		if [ "$hc" -eq 137 ] && [ -s "$marker" ]; then
			python3 - "$marker" "$root/hote" <<'PYCRASH'
import hashlib, json, pathlib, sys
meta = json.loads(pathlib.Path(sys.argv[1]).read_text())
saved = pathlib.Path(sys.argv[2])
assert meta["crash"] is True
for n, k in [("reprise.sav", "recovery_sha256"), ("monde.sav", "world_sha256")]:
    assert hashlib.sha256((saved / n).read_bytes()).hexdigest() == meta[k], n
PYCRASH
			check_crash=$?
		fi
		verdict "Secours : processus hôte tué, reprise et monde inchangés" "$check_crash"
	else
		verdict "Secours $mode : hôte" "$hc"
	fi
	if [ "$mode" = abandon_fault ] && [ "$hc" -eq 0 ]; then
		rmdir -- "$root/hote/monde.sav.tmp" "$root/hote/reprise.sav.tmp"
		verdict "Secours panne : obstacles retirés entre les deux processus" "$?"
		run "${host[@]}" "${common[@]}" "${flag[@]}" --net-test=rescue_restart --resume > "$OUT/${label}_relance.log" 2>&1
		local after=$?
		grep -E "^NET (ok|ECHEC)|NETRESULT" "$OUT/${label}_relance.log"
		verdict "Secours panne : nouveau processus, abandon définitif" "$after"
	fi
}
run_coop_rescue expiry 24811
run_coop_rescue return 24812
run_coop_rescue crash 24813
run_coop_rescue quit 24814
run_coop_rescue down 24815
run_coop_rescue off 24816
run_coop_rescue abandon 24817
run_coop_rescue late 24818
run_coop_rescue abandon_fault 24819
run_coop_rescue replace_off 24820
run_coop_rescue hero_lock 24821
run_coop_rescue menu 24822
fi

if net_group a 77 78 79; then
echo "== Scénario 77 : neuf combos, Sabreur hôte puis Mage invité (contacts de l'hôte, présentation sans doublon chez l'invité)"
PAIR_HOST_HERO=sabreur PAIR_GUEST_HERO=mage run_pair 77_neuf_combos_sm 24830 neuf_combos --encounter=training
echo "== Scénario 78 : neuf combos, Mage hôte puis Faucheuse invitée"
PAIR_HOST_HERO=mage PAIR_GUEST_HERO=faucheuse run_pair 78_neuf_combos_mf 24831 neuf_combos --encounter=training --rescue-reaper-profile
echo "== Scénario 79 : neuf combos, Faucheuse hôte puis Sabreur invité"
PAIR_HOST_HERO=faucheuse PAIR_GUEST_HERO=sabreur run_pair 79_neuf_combos_fs 24832 neuf_combos --encounter=training
fi

if net_group b 80 81; then
echo "== Scénario 80 : première expédition à deux (parcours réel, cabane, cloche sonnée par l'invité, retour de jour)"
RUN_TIMEOUT=300 run_pair 80_cloche_duo 24834 cloche_duo --cloche-duo
echo "== Scénario 81 : première expédition à deux sous 80 ms et 2 % de perte"
RUN_TIMEOUT=300 run_pair 81_cloche_duo_lag 24835 cloche_duo --cloche-duo --lag=80 --loss=0.02
fi

[[ "$mode" == --list ]] && exit 0

if [ $FAIL -ne 0 ]; then
	echo "== Diagnostic scénarios 37/38 (dernières lignes NET)"
	for f in "$OUT"/37_*.log "$OUT"/38_*.log; do [ -f "$f" ] || continue; echo "-- $(basename "$f")"; grep -aE "NET|ERROR" "$f" | tail -8; done
fi
echo "== Erreurs moteur éventuelles"
grep -hE "SCRIPT ERROR|Parse Error" "$OUT"/*.log | sort | uniq -c | head -20
label="RÉSULTAT RÉSEAU"
[[ "$group" == all ]] || label="$label $group"
if [ "$FAIL" -eq 0 ]; then echo "$label : TOUT PASSE"; else echo "$label : ÉCHECS"; fi
exit $FAIL
