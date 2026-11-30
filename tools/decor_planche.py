"""Compose les maquettes à taille native et les galeries à l'échelle ×2."""

from PIL import Image, ImageDraw, ImageFont


FOND = "#222123"
ENCRE = "#e2d9cd"
LEGENDE = "#b1a59c"
TAILLE_CAPTURE = (640, 360)
MARGE = 20
COLONNES = 6

# Ancrages en pixels dans les captures ramenées à 640 × 360.
# Les maquettes laissent libres les silhouettes et les télégraphes déjà présents.
MAQUETTES = {
    "refuge": (
        "Refuge", "u11_refuge_nef.png", (
            ("mousse", 72, 208),
            ("seau", 165, 264),
            ("sacs", 260, 320),
            ("foyer", 365, 320),
            ("luge", 446, 320),
            ("reserves", 540, 320),
            ("tessons", 596, 320),
            ("racines", 528, 60),
        ),
    ),
    "escarpement": (
        "Escarpement", "u11_a1_entree.png", (
            ("touffe", 149, 264),
            ("roue_eau", 225, 264),
            ("monolithe", 303, 264),
            ("lanterne", 281, 196),
            ("stalactites", 463, 118),
            ("releve_grave", 408, 188),
            ("seau", 434, 248),
            ("cailloux", 475, 248),
            ("echafaudage", 550, 200),
        ),
    ),
    "basses_terres": (
        "Basses Terres", "u11_b1_entree.png", (
            ("citerne_fendue", 173, 220),
            ("poterie", 227, 220),
            ("flaque", 248, 220),
            ("roseaux", 377, 220),
            ("filtre_etage", 495, 220),
            ("seau", 551, 220),
            ("racines", 288, 146),
            ("gravure", 365, 172),
            ("champignons", 195, 332),
            ("panier", 302, 260),
            ("ossements", 419, 332),
        ),
    ),
    "carrefour": (
        "Carrefour", "u11_carrefour_sol.png", (
            ("fanion_puits", 134, 136),
            ("fanion_cretes", 534, 141),
            ("citerne", 106, 320),
            ("crible", 343, 320),
            ("coude", 369, 271),
            ("suintement", 533, 218),
            ("caisse", 474, 320),
            ("flaque", 506, 320),
            ("mousse", 535, 320),
            ("cailloux", 61, 320),
        ),
    ),
    "repaire": (
        "Repaire", "u11_repaire_chambre.png", (
            ("contrepoids", 48, 231),
            ("lanterne", 108, 54),
            ("stalactites", 547, 54),
            ("coulure", 357, 171),
            ("chaine", 398, 127),
            ("tablier_vanne", 266, 320),
            ("treuil", 487, 320),
            ("basalte", 175, 320),
            ("caisse", 365, 320),
            ("maillons", 414, 46),
        ),
    ),
}


def decouper(atlas, element):
    x, y, largeur, hauteur = element["rect"]
    return atlas.crop((x, y, x + largeur, y + hauteur))


def composer_maquette(root, capture, placements, atlas, elements):
    with Image.open(root / "docs" / "media_j8b" / capture) as source:
        maquette = source.convert("RGBA").resize(TAILLE_CAPTURE, Image.Resampling.NEAREST)
    ordre = {"arriere": 0, "avant": 1}
    for identifiant, x, y in sorted(placements, key=lambda pose: ordre[elements[pose[0]]["couche"]]):
        element = elements[identifiant]
        pivot_x, pivot_y = element["pivot"]
        maquette.alpha_composite(decouper(atlas, element), (x - pivot_x, y - pivot_y))
    return maquette


def render_planche(root, collections):
    """Rend les cinq lieux avec une capture et tous les éléments par lieu."""
    titre = ImageFont.load_default(size=19)
    texte = ImageFont.load_default(size=13)
    lieux = []
    colonne = 130
    for lieu, (nom, capture, placements) in MAQUETTES.items():
        atlas, manifeste = collections[lieu]
        elements = {element["id"]: element for element in manifeste["elements"]}
        galerie = [(identifiant, decouper(atlas, element)) for identifiant, element in elements.items()]
        lignes = [galerie[i:i + COLONNES] for i in range(0, len(galerie), COLONNES)]
        hauteurs = [max(sprite.height for _, sprite in ligne) * 2 + 30 for ligne in lignes]
        colonne = max(
            colonne,
            max(
                max(sprite.width * 2, round(texte.getlength(identifiant))) + 16
                for identifiant, sprite in galerie
            ),
        )
        hauteur = 62 + max(TAILLE_CAPTURE[1], sum(hauteurs))
        maquette = composer_maquette(root, capture, placements, atlas, elements)
        lieux.append((nom, capture, maquette, lignes, hauteurs, hauteur))

    galerie_x = MARGE * 2 + TAILLE_CAPTURE[0]
    largeur = galerie_x + COLONNES * colonne + MARGE
    hauteur = MARGE + sum(lieu[-1] + MARGE for lieu in lieux)
    planche = Image.new("RGB", (largeur, hauteur), FOND)
    dessin = ImageDraw.Draw(planche)
    y = MARGE
    for nom, capture, maquette, lignes, hauteurs, hauteur in lieux:
        dessin.text((MARGE, y), nom, font=titre, fill=ENCRE)
        dessin.text((MARGE, y + 30), f"Maquette x1 · {capture}", font=texte, fill=LEGENDE)
        dessin.text((galerie_x, y + 30), "Atlas x2", font=texte, fill=LEGENDE)
        planche.paste(maquette, (MARGE, y + 53))
        rangee_y = y + 53
        for ligne, hauteur_ligne in zip(lignes, hauteurs, strict=True):
            for indice, (identifiant, sprite) in enumerate(ligne):
                agrandi = sprite.resize((sprite.width * 2, sprite.height * 2), Image.Resampling.NEAREST)
                centre = galerie_x + indice * colonne + colonne // 2
                planche.paste(agrandi, (centre - agrandi.width // 2, rangee_y), agrandi)
                dessin.text(
                    (centre, rangee_y + hauteur_ligne - 12), identifiant,
                    font=texte, anchor="ms", fill=LEGENDE,
                )
            rangee_y += hauteur_ligne
        y += hauteur + MARGE
    return planche
