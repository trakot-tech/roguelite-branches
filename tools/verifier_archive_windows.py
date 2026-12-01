#!/usr/bin/env python3
"""Vérifie l'archive Windows exportée (CI, sans Windows). Usage : verifier_archive_windows.py ARCHIVE.zip [BINAIRE_LINUX]

Contrôles : archive lisible (CRC), RogueliteBranches.exe présent, en-tête PE valide (« MZ », « PE\\0\\0 », machine x86-64),
taille plausible (>= 20 Mo, et dans un rapport 0,5 à 2 avec le binaire Linux s'il est donné : le .pck est embarqué dans les deux),
README / LICENSE / CREDITS joints.
LIMITE ASSUMÉE : démarrer l'exécutable Windows est IMPOSSIBLE ici (aucun Windows, pas de Wine) ; seule sa structure est vérifiée."""
import os, struct, sys, zipfile

MIN_EXE = 20 * 1024 * 1024
ok = True


def verdict(cond, msg):
    global ok
    print(("  ok    " if cond else "  ECHEC ") + msg)
    ok = ok and bool(cond)


def main():
    path = sys.argv[1]
    verdict(os.path.isfile(path) and os.path.getsize(path) > 0, "archive %s presente (%d octets)" % (path, os.path.getsize(path) if os.path.isfile(path) else 0))
    z = zipfile.ZipFile(path)
    verdict(z.testzip() is None, "archive lisible, somme de controle de chaque fichier correcte")
    names = {i.filename: i for i in z.infolist()}
    exe = names.get("RogueliteBranches.exe")
    verdict(exe is not None, "RogueliteBranches.exe dans l'archive")
    if exe is not None:
        head = z.open(exe).read(4096)
        verdict(head[:2] == b"MZ", "en-tete DOS « MZ »")
        pe = struct.unpack_from("<I", head, 0x3C)[0] if len(head) > 0x40 else 0
        verdict(pe < len(head) - 6 and head[pe:pe + 4] == b"PE\0\0", "signature PE a l'offset %d" % pe)
        machine = struct.unpack_from("<H", head, pe + 4)[0] if pe < len(head) - 6 else 0
        verdict(machine == 0x8664, "machine x86-64 (0x%04x)" % machine)
        verdict(exe.file_size >= MIN_EXE, "taille de l'exe %.1f Mo (>= %d Mo, jeu et .pck embarques)" % (exe.file_size / 1048576, MIN_EXE // 1048576))
        if len(sys.argv) > 2 and os.path.isfile(sys.argv[2]):
            lin = os.path.getsize(sys.argv[2])
            verdict(0.5 <= exe.file_size / lin <= 2.0, "taille exe / binaire Linux = %.2f (attendu entre 0,5 et 2)" % (exe.file_size / lin))
    # La console de debogage (.console.exe) n'est fabriquee par Godot que lorsque l'export se fait SOUS Windows : absente ici (normal).
    print("  info  " + "contenu : %s" % ", ".join(sorted(names)))
    for extra in ("README.md", "LICENSE", "CREDITS.md"):
        verdict(extra in names, "%s joint" % extra)
    print("DEMARRAGE de l'exe Windows : NON VERIFIABLE sans Windows (structure seule contrôlée).")
    print("RESULTAT ARCHIVE WINDOWS : " + ("OK" if ok else "ECHEC"))
    sys.exit(0 if ok else 1)


main()
