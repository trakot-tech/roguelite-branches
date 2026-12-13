extends RefCounted

const LocalData = preload("res://scripts/core/local_data_reader.gd")
const ROOT := "res://tests/fixtures/cb12_public_1a9784f"
const SAMPLES := {
	"profil": "ffee1952e11c033512efc8e0636d6c9364bac33cc5e58afa844ea302bab3a25e",
	"monde": "f83660908dce4cde04376d310a2566e8342aea7a4721d27805ed546b15a92768",
	"reprise": "263fac7d37351043e31f62e9bde334c08991d9df9bf96c44c4cbffb9fcb28171",
}


func run(t: Node) -> void:
	var previous_error := SaveStore.last_error
	for kind: String in SAMPLES:
		var path := ROOT.path_join(kind + ".sav")
		t.check(FileAccess.get_sha256(path) == SAMPLES[kind],
			"CB12 archives publiques : octets d'origine " + kind)
		var source := LocalData.read_text(path, LocalData.SAVE_LIMIT)
		var envelope := LocalData.decode(str(source.get("text", "")))
		var expected: Variant = envelope.get("value", {})
		var payload := SaveStore.read(path, kind)
		t.check(expected is Dictionary and not payload.is_empty() and SaveStore.last_error.is_empty()
				and var_to_str(payload) == expected.get("body", null),
			"CB12 archives publiques : lecture sans perte ni conversion du contenu " + kind)
		t.check(FileAccess.get_sha256(path) == SAMPLES[kind],
			"CB12 archives publiques : fichier inchangé après lecture " + kind)
	SaveStore.last_error = previous_error
