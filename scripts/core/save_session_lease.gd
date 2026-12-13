class_name SaveSessionLease
extends RefCounted
## Exclusivité native, même machine. Le noyau libère les sockets même après un arrêt brutal.
## Trois emplacements TCP locaux dérivés du dossier : deux suffisent, pour tolérer un port
## occupé sans permettre deux propriétaires (deux majorités ont toujours un port commun).
## Aucun paquet n'est envoyé ou lu ; aucun fichier de verrou, PID ou délai à nettoyer.
## Deux ports occupés pour une autre raison entraînent un refus conservateur.

const REFUSAL := "Cette sauvegarde est déjà utilisée ou son verrou est indisponible. Fermez l’autre copie du jeu ou choisissez un autre dossier (--save-dir)."
const BAND_STARTS := [10000, 16000, 22000]
const BAND_SIZE := 6000
var _held: Dictionary = {}


func acquire(dirs: Array[String]) -> bool:
	if OS.has_feature("web"):
		return true
	var added: Array[String] = []
	for dir: String in dirs:
		if dir.is_empty():
			continue
		var key := _directory_key(dir)
		if _held.has(key):
			continue
		var pins: Array[TCPServer] = []
		if not key.is_empty():
			var digest := ("roguelite-save-session:" + key).sha256_buffer()
			for i in range(BAND_STARTS.size()):
				var pin := TCPServer.new()
				var port: int = BAND_STARTS[i] + digest.decode_u16(i * 2) % BAND_SIZE
				if pin.listen(port, "127.0.0.1") == OK:
					pins.append(pin)
		if pins.size() < 2:
			for pin: TCPServer in pins:
				pin.stop()
			for new_key: String in added:
				_release(new_key)
			return false
		_held[key] = pins
		added.append(key)
	return true


func owns_directory(dir: String) -> bool:
	return not dir.is_empty() and _held.has(_directory_key(dir))


func release() -> void:
	for key: String in _held.keys():
		_release(key)


func _release(key: String) -> void:
	for pin: TCPServer in _held[key]:
		pin.stop()
	_held.erase(key)


static func _directory_key(dir: String) -> String:
	var path := ProjectSettings.globalize_path(dir)
	if OS.get_name() == "Windows":
		path = path.replace("\\", "/")
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	# Résoudre aussi les liens sur un parent d’un dossier qui n'existe pas encore.
	# Limite : ce verrou local ne couvre ni un partage entre machines, ni un ancien binaire.
	for _hop in range(24):
		path = path.simplify_path()
		if path.length() > 1 and path.ends_with("/") and not path.ends_with(":/"):
			path = path.trim_suffix("/")
		var cursor := path
		var rewritten := false
		while cursor != cursor.get_base_dir() and not cursor.get_file().is_empty():
			var parent := cursor.get_base_dir()
			var folder := DirAccess.open(parent)
			if folder != null and folder.is_link(cursor.get_file()):
				var target := folder.read_link(cursor.get_file())
				if OS.get_name() == "Windows":
					target = target.replace("\\", "/")
				if target.is_empty():
					return ""
				if target.is_relative_path():
					target = parent.path_join(target)
				path = target + path.substr(cursor.length())
				rewritten = true
				break
			cursor = parent
		if not rewritten:
			# macOS et Windows peuvent avoir des volumes insensibles à la casse.
			# Sur un volume sensible, un refus conservateur vaut mieux que deux écrivains.
			return path.to_lower() if OS.get_name() in ["Windows", "macOS"] else path
	return ""
