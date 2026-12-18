extends Node
## Recette par lanceur seulement, jamais ajoutée en jeu : vrais profils isolés et vrais RPC.
var arena: TestArena
var phase: String
var marker_dir: String
var failed := 0

const HERO := &"mage"
const FIRST := [101, 7, 3, 2]
const SECOND := [117, 11, 5, 60]
const THIRD := [124, 13, 6, 61]


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var net := arena.net
	var connected := await _until(func() -> bool:
		return net.guest_connected() if net.is_host() else net.local_slot == NetSync.GUEST_SLOT)
	if not _check(connected and not arena.coop_biomes_active and not arena.profile_path.is_empty(),
			"connexion historique avec profils filet et reçu"):
		_finish()
		return
	match phase:
		"host_crash":
			var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
			arena.award(NetSync.GUEST_SLOT, HERO, 101, 7, 3, {&"kills": 2})
			_check(await _until(func() -> bool:
				return net._coop_pending_batch(recipient).is_empty() and _has_stamp("hold-ready")),
				"premier crédit reçu normalement et acquittement efface la file")
			arena.award(NetSync.GUEST_SLOT, HERO, 16, 4, 2, {&"kills": 58})
			if _check(await _until(func() -> bool: return _has_stamp("second-durable"))
					and _pending_saved(recipient).size() == 1, "second crédit durable sur les deux disques, ACK retenu"):
				_stamp("kill-host")
				await _until(func() -> bool: return false) # le lanceur tue réellement ce processus
		"guest_first":
			var paid := await _until(func() -> bool: return _totals() == FIRST and _receipts() == 1)
			_check(paid and arena.hud.local_notice.begins_with("Niveau 2 atteint"), "message de niveau après le premier crédit persisté")
			var first_ack := await _until(func() -> bool: return not net.test_profile_reward_acks.is_empty())
			_check(paid and first_ack, "premier crédit : XP, or, essence et compteurs exacts")
			_check(await _until(func() -> bool: return arena.hud.local_notice.is_empty()),
				"message local effacé après son délai, même avec G07 coupé")
			net.test_hold_coop_reward_ack = true
			_stamp("hold-ready")
			if _check(await _until(func() -> bool: return _totals() == SECOND and _receipts() == 2),
					"second crédit : profil écrit avant l'ACK"):
				_check(arena.hud.local_notice.begins_with("Voie débloquée : Pyromancien"), "message de voie après le second crédit persisté")
				_stamp("second-durable")
			_check(await _until(func() -> bool: return net._server_lost_emitted), "panne réelle de l'hôte reçue")
		"host_other":
			var other := net.coop_reward_recipient(NetSync.GUEST_SLOT)
			_check(_pending_saved(other).is_empty() and net._coop_reward_outbox.size() == 1,
				"autre invité légitime : aucune file pour lui, ancienne file conservée")
			_check(await _until(func() -> bool: return _has_stamp("other-done"))
				and net._coop_reward_outbox.size() == 1, "ancienne file encore présente après l'arrivée de l'autre invité")
		"guest_other":
			await get_tree().create_timer(1.7).timeout
			_check(_totals() == [0, 0, 0, 0] and _receipts() == 0 and net.test_coop_reward_deliveries == 0,
				"autre jeton et autre profil : aucun transfert ancien")
			_stamp("other-done")
		"host_return":
			var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
			_check(await _until(func() -> bool:
				return _has_stamp("return-replayed") and net._coop_pending_batch(recipient).is_empty()), "même jeton : reçu d'avant la panne acquitté et retiré")
			arena.award(NetSync.GUEST_SLOT, HERO, 7, 2, 1, {&"kills": 1})
			_check(await _until(func() -> bool:
				return _has_stamp("third-durable") and net._coop_pending_batch(recipient).is_empty()),
				"nouveau gain après redémarrage : nouvel identifiant, file acquittée")
		"guest_return":
			_check(await _until(func() -> bool: return not net.test_profile_reward_acks.is_empty())
				and _totals() == SECOND and _receipts() == 2, "relivraison après panne : zéro double crédit")
			_check(not arena.hud.local_notice.begins_with("Voie débloquée") and not arena.hud.local_notice.begins_with("Niveau"),
				"aucun nouveau message lors du rejeu")
			_stamp("return-replayed")
			_check(await _until(func() -> bool: return _totals() == THIRD and _receipts() == 3),
				"nouveau gain après panne : crédit et troisième reçu distincts")
			_stamp("third-durable")
			await get_tree().create_timer(0.7).timeout
		_:
			_check(false, "phase de recette invalide")
	_finish()


func _totals() -> Array:
	var p := PlayerProfile.from_dict(SaveStore.read(arena.profile_path, PlayerProfile.KIND))
	var h := ProgressBook.hero(p.progress, HERO)
	return [h["xp"], p.progress["gold"], p.progress["essence"], h["stats"][&"kills"]]


func _receipts() -> int:
	return SaveStore.read(arena.profile_path, PlayerProfile.KIND).get("coop_receipts", {}).size()


func _pending_saved(recipient: String) -> Dictionary:
	return SaveStore.read(arena.net._coop_reward_path, "gains_coop_v4").get("pending", {}).get(recipient, {})


func _until(cond: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 18000
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await get_tree().create_timer(0.05).timeout
	return false


func _has_stamp(name: String) -> bool:
	return FileAccess.file_exists(marker_dir.path_join(name))


func _stamp(name: String) -> void:
	var f := FileAccess.open(marker_dir.path_join(name), FileAccess.WRITE)
	if f != null:
		f.store_string("ok")
		f.close()


func _check(ok: bool, label: String) -> bool:
	print("C3 %s %s" % ["OK" if ok else "KO", label])
	if not ok:
		failed += 1
	return ok


func _finish() -> void:
	print("C3RESULT %s %d" % [phase, failed])
	get_tree().quit(0 if failed == 0 else 1)
