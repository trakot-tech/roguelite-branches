class_name SessionLog
extends Node
## Journal de session LOCAL (J7) : un fichier texte lisible par session, dans le dossier du joueur
## (user://journal_sessions/). Rien n'est envoyé nulle part, aucune donnée personnelle (ni nom, ni
## adresse, ni identifiant de machine). But : rendre les essais humains comparables entre eux et aux
## bots — secteurs et durées, dégâts subis par source, chutes/relèves, récompenses, soins, camp, chefs,
## issues des expéditions.

const DIR: String = "user://journal_sessions"
## Tests : dossier de remplacement (ne touche jamais les journaux des essais humains).
static var dir_override: String = ""

var path: String = ""
var enabled: bool = true
var _start_ms: int = 0
var _sector_start_ms: int = 0
var _sector: String = ""
var _damage: Dictionary = {}
var _lines: int = 0


func open(header: String) -> void:
	if not enabled:
		return
	var d: String = dir_override if dir_override != "" else DIR
	DirAccess.make_dir_recursive_absolute(d)
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	path = d.path_join("session_%s_%d.txt" % [stamp, OS.get_process_id()])
	_start_ms = Time.get_ticks_msec()
	_sector_start_ms = _start_ms
	_write("=== Session de test — %s ===" % Time.get_datetime_string_from_system(false, true))
	_write("Journal local uniquement (aucun envoi). " + header)


func note(text: String) -> void:
	_write(text)


## Dégâts subis par le joueur local, regroupés par source et par secteur.
func damage(amount: int, source: String) -> void:
	_damage[source] = int(_damage.get(source, 0)) + amount


func sector(id: String, title: String) -> void:
	_flush_sector()
	_sector = id
	_sector_start_ms = Time.get_ticks_msec()
	_write("→ secteur « %s »" % title)


func close(reason: String) -> void:
	_flush_sector()
	_write("=== Fin de session (%s), durée %s ===" % [reason, _clock(Time.get_ticks_msec() - _start_ms)])


func _flush_sector() -> void:
	if _sector == "":
		return
	var parts: Array[String] = []
	for k: String in _damage:
		parts.append("%s %d" % [k, _damage[k]])
	_write("   fin de « %s » : %s ; dégâts subis : %s" % [_sector, _clock(Time.get_ticks_msec() - _sector_start_ms), ", ".join(parts) if not parts.is_empty() else "aucun"])
	_damage.clear()
	_sector = ""


func _write(text: String) -> void:
	if not enabled or path == "":
		return
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("[%s] %s" % [_clock(Time.get_ticks_msec() - _start_ms), text])
	f.close()
	_lines += 1


static func _clock(ms: int) -> String:
	var s: int = ms / 1000
	return "%02d:%02d" % [s / 60, s % 60]
