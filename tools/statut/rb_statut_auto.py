#!/usr/bin/env python3
"""Reconstruit l'état du chantier à partir des sources locales et de GitHub."""

import fcntl
import json
import math
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError


DEPOT = "trakot-tech/roguelite-branches-dev"
CHAMPS_RUN = (
    "databaseId,status,conclusion,headBranch,workflowName,"
    "createdAt,updatedAt,displayTitle"
)
JOUR_MS = 86_400_000
COMMANDE = re.compile(r"(\d+[a-z]?)_(.+)\.txt")
LIGNE_RELAIS = re.compile(r"^(\d{2}/\d{2}) (\d{2}:\d{2}) ChatGPT : (.+)")
RESULTAT = re.compile(r"RESULTAT : \d+ ok, \d+ echec")
LIBELLES = {
    "butin": "Butin régional",
    "clans": "Clans",
    "cycles_claude": "Cycles du jeu",
    "ennemis_1": "Ennemis, premier lot",
    "ennemis_2": "Ennemis, deuxième lot",
    "factions": "Factions",
    "finition": "Finition du jeu",
    "finition_mage_v3": "Finition du mage V3",
    "heros_mage": "Héros mage",
    "heros_sabreur": "Héros sabreur",
    "recette": "Vérification de la version candidate",
    "suivi_auto": "Automatisation du suivi du chantier",
}


def lire_json(chemin, type_attendu):
    try:
        valeur = json.loads(chemin.read_text(encoding="utf-8"))
    except (OSError, ValueError, RecursionError):
        return type_attendu()
    return valeur if isinstance(valeur, type_attendu) else type_attendu()


def commande(*args, sortie=None):
    try:
        resultat = subprocess.run(
            args, stdout=subprocess.PIPE if sortie is None else sortie,
            stderr=subprocess.DEVNULL, timeout=20 if args[0] == "gh" else 5,
            env={**os.environ, "GH_PROMPT_DISABLED": "1", "TZ": "UTC", "LC_ALL": "C"},
            check=True,
        )
        return resultat.stdout.decode("utf-8", errors="replace").strip() if sortie is None else ""
    except (OSError, subprocess.SubprocessError):
        return None


def atomique(chemin, contenu):
    temporaire = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", errors="backslashreplace",
            dir=chemin.parent, delete=False,
        ) as fichier:
            temporaire = Path(fichier.name)
            fichier.write(contenu)
        temporaire.replace(chemin)
    finally:
        if temporaire is not None:
            temporaire.unlink(missing_ok=True)


def ecrire_json(chemin, contenu):
    atomique(chemin, json.dumps(contenu, ensure_ascii=False, indent=2) + "\n")


def entier_ms(valeur):
    return type(valeur) is int and 0 < valeur <= 8_640_000_000_000_000


def duree(valeur):
    return (
        type(valeur) in (int, float)
        and 0 <= valeur <= 8_640_000_000_000_000 / 60_000
        and math.isfinite(valeur)
    )


def texte(valeur):
    return valeur.strip() if isinstance(valeur, str) else ""


def millisecondes(iso):
    try:
        instant = datetime.fromisoformat(iso.replace("Z", "+00:00"))
        if instant.tzinfo is not None:
            return int(instant.timestamp() * 1000)
    except (AttributeError, ValueError, OverflowError, OSError):
        pass
    return None


def tache(identifiant, libelle, lieu, debut, minutes, detail, etat="en_cours"):
    return dict(id=identifiant, libelle=libelle, ou=lieu, debut=debut,
                estimation_min=minutes, etat=etat, detail=detail)


def a_venir(libelle, minutes, qui):
    return dict(libelle=libelle, estimation_min=minutes, qui=qui)


def fait(libelle, fin, resultat):
    return dict(libelle=libelle, fin=fin, resultat=resultat)


def enfants(chemin):
    try:
        return sorted(chemin.iterdir())
    except OSError:
        return []


def fichiers_commandes(chemin):
    commandes = {}
    for fichier in enfants(chemin):
        if not COMMANDE.fullmatch(fichier.name):
            continue
        try:
            if fichier.is_file():
                commandes[fichier.stem] = fichier
        except OSError:
            continue
    return commandes


def libelle_commande(nom):
    sujet = nom.partition("_")[2]
    return LIBELLES.get(sujet, re.sub(r"[_-]+", " ", sujet).strip().capitalize()
                        or "Commande ChatGPT")


def date_relais(date, heure, maintenant):
    # Le journal omet l'année et l'heure d'hiver peut répéter une heure.
    for annee in (maintenant.year, maintenant.year - 1):
        try:
            locale = datetime.strptime(f"{annee}/{date} {heure}", "%Y/%d/%m %H:%M")
        except ValueError:
            continue
        candidats = [
            locale.replace(tzinfo=maintenant.tzinfo, fold=pli).timestamp()
            for pli in (0, 1)
        ]
        valides = [seconde for seconde in candidats if seconde <= maintenant.timestamp()]
        if valides:
            return int(max(valides) * 1000)
    return None


def lire_relais(chemin, maintenant, noms_connus):
    try:
        paris = ZoneInfo("Europe/Paris")
        locale = datetime.fromtimestamp(maintenant / 1000, paris)
    except (ZoneInfoNotFoundError, ValueError, OverflowError, OSError):
        return None, {}
    dernier = None
    termines = {}
    try:
        with chemin.open(encoding="utf-8", errors="replace") as fichier:
            for ligne in iter(lambda: fichier.readline(65_536), ""):
                correspondance = LIGNE_RELAIS.match(ligne)
                if not correspondance:
                    continue
                date, heure, message = correspondance.groups()
                lancement = re.fullmatch(r"lancement de (\S+)", message)
                termine = re.match(r"(\S+) terminé(?:\s|$)", message)
                limite = re.search(r"limite d['’]usage.*reprise \d{2}:\d{2}", message)
                if not (lancement or termine or limite):
                    continue
                instant = date_relais(date, heure, locale)
                if instant is None:
                    continue
                if lancement:
                    dernier = ("lancement", lancement[1], instant)
                elif termine:
                    nom = termine[1]
                    dernier = ("fin", nom, instant)
                    if instant >= maintenant - JOUR_MS or nom in noms_connus:
                        termines[nom] = instant
                else:
                    dernier = ("limite", "", instant)
    except OSError:
        return None, {}
    return dernier, termines


def debut_codex():
    pid = commande("pgrep", "-o", "-f",
                   r"^([^[:space:]]*/)?codex[[:space:]]+exec([[:space:]]|$)")
    if pid and pid.isascii() and pid.isdecimal():
        debut = commande("ps", "-p", pid, "-o", "lstart=")
        try:
            return int(datetime.strptime(debut, "%a %b %d %H:%M:%S %Y")
                       .replace(tzinfo=timezone.utc).timestamp() * 1000)
        except (TypeError, ValueError, OverflowError, OSError):
            pass
    return None


def chatgpt(etat, dossier, maintenant, estimation):
    file = dossier / "rb-file"
    en_file = fichiers_commandes(file)
    archives = fichiers_commandes(file / "fait")
    dernier, termines = lire_relais(dossier / "rb-relais.log", maintenant, archives)
    for nom, fichier in archives.items():
        if nom in termines:
            continue
        try:
            termines[nom] = fichier.stat().st_mtime_ns // 1_000_000
        except OSError:
            continue
    for nom, fin in termines.items():
        if nom not in en_file:
            etat["faits"].append(fait(libelle_commande(nom), fin, "Commande terminée"))

    fichier_reprise = file / "reprise"
    try:
        reprise = int(fichier_reprise.read_text(encoding="utf-8").strip()) * 1000
    except (OSError, ValueError):
        reprise = None
    if entier_ms(reprise) and reprise > maintenant:
        if dernier and dernier[0] == "limite":
            debut = dernier[2]
        else:
            try:
                debut = min(maintenant, fichier_reprise.stat().st_mtime_ns // 1_000_000)
            except OSError:
                debut = reprise
        minutes = (reprise - debut) / 60_000
        detail = "Limite d’usage de ChatGPT"
        attente = tache("chatgpt-reprise", "Reprise de ChatGPT", "attente",
                        debut, minutes, detail, "attente")
        etat["taches"].append(attente)
        etat["alertes"].append(dict(niveau="attention", texte=detail, jusqu_a=reprise))

    actif = None
    debut = debut_codex()
    if entier_ms(debut) and debut <= maintenant:
        if (dernier and dernier[0] == "lancement" and dernier[1] in en_file
                and -60_000 <= debut - dernier[2] <= 300_000):
            actif = dernier[1]
            debut = dernier[2]
        etat["taches"].append(tache(
            "chatgpt-commande", libelle_commande(actif) if actif else "Travail de ChatGPT",
            "chatgpt", debut, estimation(actif or "", 30), "Commande en cours",
        ))

    for nom in sorted(en_file):
        if nom != actif:
            etat["a_venir"].append(a_venir(libelle_commande(nom), estimation(nom, 30), "ChatGPT"))


def type_run(workflow):
    nom = workflow.casefold()
    if nom.startswith("tests"):
        return "tests", 20, "Tests du jeu"
    if nom.startswith("captures"):
        return "captures", 2, "Captures en jeu"
    if nom.startswith("parcours web"):
        return "parcours web", 6, "Vérification dans le navigateur"
    if nom.startswith("version navigateur"):
        return "publication", 15, "Publication du jeu en ligne"
    return nom, 15, workflow


def lire_resume(identifiant):
    # Le journal peut être volumineux. La sortie de gh reste sur disque.
    try:
        with tempfile.TemporaryFile() as journal:
            if commande("gh", "run", "view", identifiant, "-R", DEPOT, "--log",
                        sortie=journal) is None:
                return None
            journal.seek(0)
            resume = ""
            for ligne in iter(lambda: journal.readline(65_536), b""):
                correspondances = RESULTAT.findall(ligne.decode("utf-8", errors="replace"))
                if correspondances:
                    resume = correspondances[-1]
            return resume
    except OSError:
        return None


def github(etat, statut, maintenant, estimation):
    sortie = commande("gh", "run", "list", "-R", DEPOT, "-L", "30", "--json", CHAMPS_RUN)
    try:
        runs = json.loads(sortie) if sortie else None
    except (ValueError, RecursionError):
        return
    if not isinstance(runs, list):
        return

    termines = []
    for run in runs:
        if not isinstance(run, dict):
            continue
        identifiant = run.get("databaseId")
        workflow = texte(run.get("workflowName"))
        if type(identifiant) is not int or identifiant <= 0 or not workflow:
            continue
        identifiant = str(identifiant)
        categorie, defaut, libelle = type_run(workflow)
        # Le dépôt de travail ne publie jamais (Pages et versions PC sont réservées au dépôt public) :
        # ses runs « publication » sont toujours sautés ou en échec et ne disent rien du jeu en ligne.
        if categorie == "publication" or run.get("conclusion") == "skipped":
            continue
        titre = texte(run.get("displayTitle"))
        statut_run = run.get("status")
        if statut_run == "completed":
            fin = millisecondes(run.get("updatedAt"))
            conclusion = texte(run.get("conclusion"))
            if entier_ms(fin) and fin <= maintenant and conclusion:
                termines.append((fin, identifiant, categorie, libelle, titre, conclusion))
        elif statut_run in ("in_progress", "queued", "requested", "waiting", "pending"):
            debut = millisecondes(run.get("createdAt"))
            if not entier_ms(debut):
                continue
            actif = statut_run == "in_progress"
            item = tache(
                f"github-{identifiant}", libelle, "github", debut,
                estimation(categorie, defaut, workflow),
                titre or ("Exécution en cours" if actif else "En attente sur GitHub"),
                "en_cours" if actif else "attente",
            )
            branche = texte(run.get("headBranch"))
            if branche:
                item["branche"] = branche
            etat["taches"].append(item)

    termines.sort(reverse=True)
    chemin_cache = statut / "cache_runs.json"
    cache = lire_json(chemin_cache, dict)
    nouveau_cache = cache.copy()
    derniers_tests = [run for run in termines if run[2] == "tests"][:5]
    for _, identifiant, *_ in derniers_tests:
        if identifiant not in nouveau_cache:
            nouveau_cache[identifiant] = lire_resume(identifiant)
            try:
                ecrire_json(chemin_cache, nouveau_cache)
            except OSError:
                pass

    for fin, identifiant, _, libelle, titre, conclusion in termines:
        if fin < maintenant - JOUR_MS:
            break
        resultat = "vert" if conclusion == "success" else "échec"
        if titre:
            resultat += f" — {titre}"
        resume = texte(nouveau_cache.get(identifiant))
        if RESULTAT.fullmatch(resume):
            resultat += f" — {resume}"
        etat["faits"].append(fait(libelle, fin, resultat))


def dernier_commit(depot, reference):
    sortie = commande("git", "-C", str(depot), "log", "-1", "--format=%H%x09%ct%x09%s",
                      reference, "--")
    if sortie:
        champs = sortie.split("\t", 2)
        if len(champs) == 3 and champs[1].isascii() and champs[1].isdecimal():
            try:
                instant = int(champs[1]) * 1000
            except ValueError:
                return None
            if entier_ms(instant):
                return champs[0], instant, champs[2]
    return None


def git_local(etat, home, statut, estimation):
    projet = home / "jeux" / "roguelite-branches"
    main = dernier_commit(projet, "refs/heads/main")
    if main:
        revision, date, sujet = main
        etat["faits"].append(fait("Version principale mise à jour", date, sujet))
        public = dernier_commit(projet.with_name("roguelite-branches-public"), "HEAD")
        if public and date > public[1]:
            etat["a_venir"].append(a_venir(
                "Republication du jeu en ligne", estimation("republication", 15), "Claude",
            ))

    marqueurs = lire_json(statut / "claude_en_cours.json", list)
    actifs = set()
    for marqueur in marqueurs:
        if not isinstance(marqueur, dict):
            continue
        identifiant = texte(marqueur.get("id"))
        libelle = texte(marqueur.get("libelle"))
        debut = marqueur.get("debut")
        minutes = marqueur.get("estimation_min")
        if (identifiant and identifiant not in actifs and libelle
                and entier_ms(debut) and duree(minutes)):
            actifs.add(identifiant)
            etat["taches"].append(tache(
                identifiant, libelle, "claude", debut, minutes, texte(marqueur.get("detail")),
            ))

    if not main:
        return
    for dossier in enfants(home / "studio" / "workspaces"):
        if not dossier.name.startswith("claude-") or dossier.name in actifs:
            continue
        commit = dernier_commit(dossier, f"{revision}..HEAD")
        if not commit:
            continue
        branche = commande("git", "-C", str(dossier), "branch", "--show-current")
        if branche and branche in actifs:
            continue
        _, date, sujet = commit
        item = tache(
            f"claude-worktree-{dossier.name}", "Travail de Claude à intégrer", "claude",
            date, estimation("integration", 15), sujet, "attente",
        )
        if branche:
            item["branche"] = branche
        etat["taches"].append(item)


def generer(home, maintenant):
    dossier = home / ".local" / "state"
    statut = dossier / "rb-statut"
    config = lire_json(statut / "estimations.json", dict)
    prefixes = sorted(
        (cle.casefold(), valeur) for cle, valeur in config.items() if cle and duree(valeur)
    )
    prefixes.sort(key=lambda item: -len(item[0]))

    def estimation(nom, defaut, autre_nom=""):
        for prefixe, minutes in prefixes:
            if nom.casefold().startswith(prefixe) or autre_nom.casefold().startswith(prefixe):
                return minutes
        return defaut

    etat = dict(taches=[], a_venir=[], faits=[], alertes=[])
    chatgpt(etat, dossier, maintenant, estimation)
    github(etat, statut, maintenant, estimation)
    git_local(etat, home, statut, estimation)
    etat["taches"].sort(key=lambda item: (item["debut"], item["id"]))
    etat["faits"].sort(key=lambda item: (item["fin"], item["libelle"], item["resultat"]),
                       reverse=True)
    return etat


def actualiser(home, maintenant=None):
    statut = home / ".local" / "state" / "rb-statut"
    statut.mkdir(parents=True, exist_ok=True)
    with (statut / ".verrou_auto").open("a") as verrou:
        fcntl.flock(verrou, fcntl.LOCK_EX | fcntl.LOCK_NB)
        maintenant = maintenant if maintenant is not None else int(datetime.now().timestamp() * 1000)
        etat = generer(home, maintenant)
        chemin = statut / "courant.json"
        ancien = lire_json(chemin, dict)
        ancien.pop("maj", None)
        if ancien == etat:
            return False
        ecrire_json(chemin, dict(maj=maintenant, **etat))
        atomique(statut / "a_synchroniser", f"{maintenant}\n")
        return True


if __name__ == "__main__":
    try:
        actualiser(Path.home())
    except BlockingIOError:
        pass
    except OSError as erreur:
        print(f"Écriture de l’état impossible ({erreur})", file=sys.stderr)
        sys.exit(1)
