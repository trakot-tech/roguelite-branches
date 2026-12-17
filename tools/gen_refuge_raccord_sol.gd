extends SceneTree
## Raccord du sol du Refuge à x 1594 : la rue pavée (à gauche) et le chemin de terre (à droite) du décor peint se touchent
## par une arête verticale franche. On prolonge la rue en miroir (continuité parfaite à l'arête) et on la fond dans le
## chemin par un tramage aléatoire par blocs de 2 × 2 : les pixels non retenus restent transparents (le chemin peint apparaît).
## Sortie : art/refuge/sol_raccord.png (64 × 64, posé en (1594, 300), teinte du terrain appliquée au dessin comme physical.png).
## Lancer : godot --headless --path <projet minimal> --script <ce fichier> -- <racine du dépôt>

const SEAM := 1594
const WIDTH := 64
const TOP := 300
const HEIGHT := 60


func _init() -> void:
	var root: String = OS.get_cmdline_user_args()[0]
	var src := Image.load_from_file(root.path_join("art/refuge/physical.png"))
	src.convert(Image.FORMAT_RGBA8)
	var out := Image.create_empty(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for dx in WIDTH:
		var keep: float = 1.0 - smoothstep(0.0, float(WIDTH), float(dx) + 4.0)
		for y in HEIGHT:
			var h: int = hash(Vector3i(dx / 2, y / 2, 17)) & 0xffff
			if float(h) / 65535.0 < keep:
				out.set_pixel(dx, y, src.get_pixel(SEAM - 1 - dx, TOP + y))
	out.save_png(root.path_join("art/refuge/sol_raccord.png"))
	quit()
