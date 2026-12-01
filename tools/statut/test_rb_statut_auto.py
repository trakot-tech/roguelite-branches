#!/usr/bin/env python3
"""Vérifie le générateur sans réseau et sans toucher à l'état du joueur."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import rb_statut_auto as auto


class StatutAutoTest(unittest.TestCase):
    def setUp(self):
        temporaire = tempfile.TemporaryDirectory()
        self.addCleanup(temporaire.cleanup)
        self.home = Path(temporaire.name)
        self.etat = self.home / ".local/state"
        self.file = self.etat / "rb-file"
        self.statut = self.etat / "rb-statut"
        (self.file / "fait").mkdir(parents=True)
        self.statut.mkdir()
        self.maintenant = auto.millisecondes("2026-12-01T12:00:00Z")

    def ecrire(self, chemin, contenu):
        chemin.write_text(contenu, encoding="utf-8")

    def lire_etat(self):
        return json.loads((self.statut / "courant.json").read_text())

    def run_github(self, identifiant, **champs):
        return dict(
            databaseId=identifiant, status="completed", conclusion="success",
            headBranch="recette", workflowName="Tests (hors ligne + réseau)",
            createdAt="2026-12-01T10:00:00Z",
            updatedAt=f"2026-12-01T11:{identifiant:02}:00Z",
            displayTitle=f"Livraison {identifiant}",
        ) | champs

    def test_file_relais_et_reprise(self):
        for nom in ("16_captures.txt", "15_suivi_auto.txt", "99_ignore.md"):
            (self.file / nom).touch()
        (self.file / "fait/14_recette.txt").touch()
        (self.file / "fait/pousse_codex").touch()
        self.ecrire(self.statut / "estimations.json", '{"15": 25, "15_suivi": 18}')
        journal = self.etat / "rb-relais.log"
        messages = (
            "01/12 12:45 ChatGPT : 14_recette terminé (20 lignes de journal)\n"
            "01/12 12:55 ChatGPT : lancement de 15_suivi_auto\n"
        )
        self.ecrire(journal, messages)

        def systeme(*args, **kwargs):
            if args[0] == "pgrep":
                return "42"
            if args[0] == "ps":
                return "Tue Dec  1 11:55:09 2026"
            return None

        with patch.object(auto, "commande", side_effect=systeme):
            auto.actualiser(self.home, self.maintenant)
        etat = self.lire_etat()
        self.assertEqual(etat["taches"][0]["libelle"], "Automatisation du suivi du chantier")
        self.assertEqual(etat["taches"][0]["estimation_min"], 18)
        self.assertEqual(etat["taches"][0]["debut"], self.maintenant - 300_000)
        self.assertEqual([item["libelle"] for item in etat["a_venir"]], ["Captures"])
        self.assertEqual(etat["faits"], [{
            "libelle": "Vérification de la version candidate",
            "fin": self.maintenant - 900_000, "resultat": "Commande terminée",
        }])

        self.ecrire(journal, messages + "01/12 12:56 ChatGPT : limite d'usage, reprise 13:15\n")
        reprise = self.maintenant + 900_000
        self.ecrire(self.file / "reprise", str(reprise // 1000))
        with patch.object(auto, "commande", return_value=None):
            auto.actualiser(self.home, self.maintenant)
            etat = self.lire_etat()
            attente, = etat["taches"]
            self.assertEqual((attente["ou"], attente["etat"]), ("attente", "attente"))
            self.assertEqual(attente["debut"] + attente["estimation_min"] * 60_000, reprise)
            self.assertEqual(etat["alertes"][0]["jusqu_a"], reprise)
            self.assertEqual([item["estimation_min"] for item in etat["a_venir"]], [18, 30])
            auto.actualiser(self.home, reprise)
        self.assertEqual(self.lire_etat()["alertes"], [])
        self.assertEqual(self.lire_etat()["taches"], [])

    def test_github_cache_et_publie_seulement_si_modifie(self):
        runs = [self.run_github(i) for i in range(1, 8)]
        runs.extend([
            self.run_github(8, status="in_progress", workflowName="Captures en jeu"),
            self.run_github(9, status="queued", workflowName="Parcours web complet (navigateur)"),
            self.run_github(10, workflowName="Captures en jeu", conclusion="failure"),
            self.run_github(11, workflowName="Captures en jeu", updatedAt="2026-11-30T11:59:59Z"),
            self.run_github(12, updatedAt=42),
            [],
        ])
        self.ecrire(self.statut / "cache_runs.json", '{"7": "RESULTAT : 7 ok, 0 echec"}')
        appels = []

        def systeme(*args, sortie=None):
            if args[:3] == ("gh", "run", "list"):
                self.assertEqual(args[3:], ("-R", auto.DEPOT, "-L", "30", "--json", auto.CHAMPS_RUN))
                return json.dumps(runs)
            if args[:3] == ("gh", "run", "view"):
                appels.append(args[3])
                if args[3] == "4":
                    return None
                if args[3] != "5":
                    sortie.write(b"Tests\tRESULTAT : 42 ok, 1 echec\n")
                return ""
            return None

        with patch.object(auto, "commande", side_effect=systeme):
            self.assertTrue(auto.actualiser(self.home, self.maintenant))
            etat = self.lire_etat()
            self.assertEqual(etat["maj"], self.maintenant)
            self.assertEqual(sorted(appels), ["3", "4", "5", "6"])
            self.assertEqual(
                [(item["etat"], item["estimation_min"], item["branche"]) for item in etat["taches"]],
                [("en_cours", 2, "recette"), ("attente", 6, "recette")],
            )
            resultats = [item["resultat"] for item in etat["faits"]]
            self.assertIn("vert — Livraison 7 — RESULTAT : 7 ok, 0 echec", resultats)
            self.assertIn("vert — Livraison 6 — RESULTAT : 42 ok, 1 echec", resultats)
            self.assertIn("échec — Livraison 10", resultats)
            self.assertFalse(any("Livraison 11" in resultat for resultat in resultats))
            courant = self.statut / "courant.json"
            inode = courant.stat().st_ino
            (self.statut / "a_synchroniser").unlink()
            self.assertFalse(auto.actualiser(self.home, self.maintenant + 1000))
            self.assertEqual(courant.stat().st_ino, inode)
            self.assertFalse((self.statut / "a_synchroniser").exists())
            self.assertEqual(sorted(appels), ["3", "4", "5", "6"])

    def test_main_public_et_worktree(self):
        projet = self.home / "jeux/roguelite-branches"
        public = projet.with_name("roguelite-branches-public")
        travail = self.home / "studio/workspaces/claude-cycles"
        travail.mkdir(parents=True)
        self.ecrire(self.statut / "claude_en_cours.json", json.dumps([
            {"id": "mage", "libelle": "Retouche du mage", "debut": self.maintenant,
             "estimation_min": 15, "detail": "Rendu des poses"},
            {"id": "incorrect", "debut": []},
        ]))

        def systeme(*args, **kwargs):
            if args[0] != "git":
                return None
            if args[2] == str(projet):
                self.assertEqual(args[-2], "refs/heads/main")
                return "revision\t1796125500\tAmélioration des combats"
            if args[2] == str(public):
                return "public\t1796120000\tDernière publication"
            if args[2] == str(travail) and args[-2] == "revision..HEAD":
                return "travail\t1796125600\tNouveau cycle"
            if args[2] == str(travail) and args[-1] == "--show-current":
                return "cycles"
            return None

        with patch.object(auto, "commande", side_effect=systeme):
            auto.actualiser(self.home, self.maintenant)
        etat = self.lire_etat()
        self.assertEqual(etat["faits"][0]["resultat"], "Amélioration des combats")
        self.assertEqual(etat["a_venir"][0]["libelle"], "Republication du jeu en ligne")
        self.assertEqual(etat["taches"][0]["branche"], "cycles")
        self.assertEqual(etat["taches"][0]["etat"], "attente")
        self.assertEqual(etat["taches"][1]["id"], "mage")

    def test_sources_corrompues_et_gh_expire(self):
        (self.file / "reprise").write_bytes(b"\xff")
        self.ecrire(self.statut / "estimations.json", '{"tests": "invalide"}')
        self.ecrire(self.statut / "claude_en_cours.json", "{}")
        self.ecrire(self.statut / "courant.json", "{")
        with patch.object(subprocess, "run", side_effect=subprocess.TimeoutExpired("gh", 20)) as run:
            self.assertTrue(auto.actualiser(self.home, self.maintenant))
        gh = [appel for appel in run.call_args_list if appel.args[0][0] == "gh"]
        self.assertEqual([appel.kwargs["timeout"] for appel in gh], [20])
        self.assertEqual(self.lire_etat(), {
            "maj": self.maintenant, "taches": [], "a_venir": [], "faits": [], "alertes": [],
        })


if __name__ == "__main__":
    unittest.main()
