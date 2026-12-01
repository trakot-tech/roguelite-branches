#!/usr/bin/env python3
"""Assemble les preuves de CI du HEAD à partir de dossiers d'artefacts extraits."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CAHIER = ("05_PLAN_IMPLANTATION_ET_TESTS.md", "11_TESTS_ACCEPTATION_ROUTES.md")
ID = re.compile(r"[TR]-\d\d")
ASSERTION = re.compile(r"^(?:NET |\s+)(ok|ECHEC)\s+(.*)$")
PREFIXES = {
    "Retraite :": "T-05 R-07",
    "Sans intervention :": "T-02 R-06",
    "Parcours solo route": "T-13 R-02 R-03",
    "Refuge : deux sorties physiques": "R-01",
    "u8 refuge : sorties A": "R-01",
    "u8 refuge : aucune planche": "R-01",
    "Routes distinctes :": "R-01 R-02 R-03",
    "Passage : joueurs dans deux sorties": "R-09",
    "Passage : un seul joueur": "R-10",
    "Divergence :": "R-09 R-10",
    "Repaire : retour ferme": "T-09 R-13",
    "Repaire : retour au refuge": "T-09 R-13",
    "Combo simultane :": "T-15",
    "Arbitrage :": "T-06",
    "Reconnexion :": "T-16 R-19",
    "Reprise hote (2) :": "T-17 R-18",
    "Reprise J8 (2) :": "T-17 R-18",
}


def head():
    return subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()


def cases():
    for name in CAHIER:
        for line in (ROOT / "docs/cahier" / name).read_text(encoding="utf-8").splitlines():
            if re.match(r"^\| [TR]-\d\d \|", line):
                case, setup, expected = (part.strip() for part in line.split("|")[1:4])
                yield case, setup, expected


def context(data):
    return [data.get(key) if data.get(key) not in (None, "") else "—"
            for key in ("seed", "heros", "mode", "route", "camp")]


def assertions(path, link, evidence, meta):
    with path.open(encoding="utf-8", errors="replace") as log:
        for number, line in enumerate(log, 1):
            match = ASSERTION.match(line)
            if not match:
                continue
            result, raw_label = match.groups()
            label, marker, payload = raw_label.partition("\tRECETTE ")
            data = json.loads(payload) if marker else {}
            if line.startswith("NET "):
                data.setdefault("mode", "coop ENet")
            ids = set(ID.findall(label))
            for prefix, mapped in PREFIXES.items():
                if label.startswith(prefix):
                    ids.update(mapped.split())
            if label.startswith("Carrefour (") and "cible" in data:
                ids.update({"aucune": ("T-02", "R-06"), "assaillants": ("T-03", "R-07"),
                            "défenseurs": ("T-04", "R-08")}[data["cible"]])
            if "R-02" in ids and data.get("route") == "B":
                ids.remove("R-02")
            if "R-03" in ids and data.get("route") == "A":
                ids.remove("R-03")
            if "T-07" in ids:
                ids.add("R-11")
            if "T-19" in ids:
                ids.add("R-17")
            if label.startswith("Parcours solo route") and "detour pris" in label:
                ids.add("R-20")
            for case in sorted(ids):
                evidence[case].append((*context(data), f"{result.upper()} · {label}",
                                       f"{link}:{number}", meta))


def web(path, link, evidence, meta):
    data = json.loads(path.read_text(encoding="utf-8"))
    route = data["route_visee"]
    for step in data["steps"]:
        label = step["nom"]
        if label == "pilote : accès au carrefour":
            ids = ("R-01", "R-02" if route == "A" else "R-03")
            suffix = "_secteur_carrefour.png"
        elif label.startswith("pilote : chef vaincu"):
            ids = ("T-09", "T-13", "R-13")
            suffix = "_secteur_repaire.png"
        else:
            continue
        shot = next((name for name in data["captures"]
                     if name.endswith(suffix) and path.with_name(name).is_file()), "")
        proof = f"{link} / {label}" + (f" + {shot}" if shot else "")
        result = "OK" if step["ok"] else "ÉCHEC"
        evidence_row = (*context(data["contexte"]), f"{result} · {label}", proof,
                        f"{meta} · {data['terrain']} · route visée {route} · parcours {'OK' if data['ok'] else 'en échec'}")
        for case in ids:
            evidence[case].append(evidence_row)


def frames(path, link, evidence, meta):
    with path.open(encoding="utf-8", errors="replace") as log:
        for number, line in enumerate(log, 1):
            if not line.startswith("RECETTE_TRAMES "):
                continue
            d = json.loads(line.removeprefix("RECETTE_TRAMES "))
            verdict = "OK" if d["ok"] else "ÉCHEC"
            label = (f"{verdict} · {d['chef']} / {d['role']} · "
                     f"{d['frames']} trames, dont {d['effect_frames']} avec effets · "
                     f"p95/p99 {d['p95_ms']:.2f}/{d['p99_ms']:.2f} ms · "
                     f"avec effets {d['effect_p95_ms']:.2f}/{d['effect_p99_ms']:.2f} ms")
            evidence["T-20"].append((*context({"mode": "coop ENet", "heros": "Sabreur + Mage", "seed": d.get("seed")}),
                                     label, f"{link}:{number}", meta))


def cell(value):
    return str(value).replace("|", "&#124;").replace("\n", " ").replace("\r", " ")


def build(commit, roots):
    evidence = defaultdict(list)
    rejected = 0
    sources = []
    visited = set()
    for root in roots:
        for stamp in sorted(root.rglob("recette-source.json")):
            if stamp.resolve() in visited:
                continue
            visited.add(stamp.resolve())
            metadata = json.loads(stamp.read_text(encoding="utf-8"))
            if metadata["commit"] != commit:
                rejected += 1
                continue
            kind = metadata["source"]
            base = stamp.parent
            source = f"#{metadata['run']}/{metadata['attempt']} · {kind}"
            sources.append(source)
            if kind.startswith("web-"):
                files = [(base / "preuves-web.json", web)]
            elif kind == "tests":
                files = [(base / "hors_ligne.log", assertions)]
                files += [(log, assertions) for log in sorted((base / "net").glob("*_hote.log"))]
            elif kind == "trames":
                files = [(base / role, frames) for role in ("hote.log", "invite.log")]
            else:
                raise ValueError(f"type d’artefact inconnu {kind}")
            for path, read in files:
                if path.is_file():
                    read(path, f"{kind}/{path.relative_to(base).as_posix()}", evidence,
                         f"{source} · Godot {metadata['godot']}")
    lines = ["# Recette candidate", "", f"Commit **`{commit}`**", "",
             f"Sources acceptées ({len(sources)}) · {', '.join(sources) or 'aucune'}",
             f"Sources d’un autre commit écartées · {rejected}", "",
             "Chaque ligne rapporte un résultat observé de portée limitée à l’assertion citée.",
             "Un tiret indique une donnée absente. La matrice ne prononce aucun verdict global.",
             "Priorités et suites humaines dans le [rapport](RECETTE_RAPPORT.md).", ""]
    for case, setup, expected in cases():
        lines += [f"## {case}", "", f"Action · {setup}", "", f"Attendu · {expected}", ""]
        rows = evidence[case]
        if not rows:
            status = {"R-21": "Hors V1.", "R-22": "Hors V1.",
                      "R-23": "Inventaire disponible. Contrôle d’originalité à effectuer."}
            lines += [status.get(case, "Aucune preuve fournie pour ce commit."), ""]
        else:
            lines += ["| Seed | Héros | Mode | Route | Camp | Résultat observé | Preuve | Source |",
                      "| --- | --- | --- | --- | --- | --- | --- | --- |"]
            lines += ["| " + " | ".join(map(cell, row)) + " |" for row in rows] + [""]
        if case == "R-23":
            lines += ["[Inventaire de provenance](PROVENANCE_VISUELS.md)", ""]
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifacts", nargs="*", type=Path)
    parser.add_argument("--stamp", type=Path, help="Écrit la provenance CI dans ce dossier.")
    parser.add_argument("--source")
    parser.add_argument("--output", type=Path, default=ROOT / "docs/RECETTE_CANDIDATE.md")
    args = parser.parse_args()
    commit = head()
    if args.stamp is not None:
        import os
        if not args.source:
            parser.error("--stamp requiert --source")
        args.stamp.mkdir(parents=True, exist_ok=True)
        record = {"commit": commit, "source": args.source, "godot": os.environ["GODOT_VERSION"],
                  "run": os.environ["GITHUB_RUN_ID"], "attempt": os.environ["GITHUB_RUN_ATTEMPT"]}
        (args.stamp / "recette-source.json").write_text(json.dumps(record) + "\n", encoding="utf-8")
    else:
        if any(not root.is_dir() for root in args.artifacts):
            parser.error("chaque argument doit désigner un dossier d’artefacts extrait")
        args.output.write_text(build(commit, args.artifacts), encoding="utf-8")


if __name__ == "__main__":
    main()
