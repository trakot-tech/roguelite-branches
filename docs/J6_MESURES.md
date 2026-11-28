# J6 — Mesures générées (bots ≠ humains)

Fichiers bruts : `tests/chief_report.tscn`, `tests/build_report.tscn`, `tests/loop_report.tscn`.

## Boucles complètes (loop_report, 12 cas, 120 vérifications, 0 échec)

```
Sabreur seul / soutien des defenseurs / route A exp1   57 s x1 (engagement, chef cretes, 1 recomp.)  exp2   80 s x1 (manif. b1)  equipe vaincue 0+0  pic image 13.1 ms
Sabreur seul / soutien des defenseurs / route B exp1   79 s x1 (engagement, chef cretes, 1 recomp.)  exp2   58 s x1 (manif. a1)  equipe vaincue 0+0  pic image 15.0 ms
Sabreur seul / soutien des assaillants / route A exp1   77 s x1 (engagement, chef puits, 1 recomp.)  exp2   73 s x1 (manif. b1)  equipe vaincue 0+0  pic image 12.8 ms
Sabreur seul / soutien des assaillants / route B exp1   93 s x1 (inaction, chef puits, 1 recomp.)  exp2   69 s x1 (manif. a1)  equipe vaincue 0+0  pic image 12.7 ms
Mage seul / soutien des defenseurs / route A exp1   79 s x1 (engagement, chef cretes, 1 recomp.)  exp2  108 s x1 (manif. b1)  equipe vaincue 0+0  pic image 12.8 ms
Mage seul / soutien des defenseurs / route B exp1   71 s x1 (engagement, chef cretes, 2 recomp.)  exp2   99 s x1 (manif. a1)  equipe vaincue 0+0  pic image 12.7 ms
Mage seul / soutien des assaillants / route A exp1   86 s x1 (engagement, chef puits, 1 recomp.)  exp2  109 s x1 (manif. b1)  equipe vaincue 0+0  pic image 13.9 ms
Mage seul / soutien des assaillants / route B exp1   89 s x1 (inaction, chef puits, 2 recomp.)  exp2  111 s x1 (manif. a1)  equipe vaincue 0+0  pic image 13.3 ms
Coop Sabreur+Mage / soutien des defenseurs / route A exp1   51 s x1 (engagement, chef cretes, 2 recomp.)  exp2   64 s x1 (manif. b1)  equipe vaincue 0+0  pic image 12.6 ms
Coop Sabreur+Mage / soutien des defenseurs / route B exp1   62 s x1 (engagement, chef cretes, 3 recomp.)  exp2   74 s x1 (manif. a1)  equipe vaincue 0+0  pic image 13.0 ms
Coop Sabreur+Mage / soutien des assaillants / route A exp1   63 s x1 (engagement, chef puits, 2 recomp.)  exp2   63 s x1 (manif. b1)  equipe vaincue 0+0  pic image 13.8 ms
Coop Sabreur+Mage / soutien des assaillants / route B exp1   67 s x1 (inaction, chef puits, 3 recomp.)  exp2   96 s x1 (manif. a1)  equipe vaincue 0+0  pic image 12.4 ms
```

### Chefs (après correction coop) — Solo

| Chef | Héros | Victoires | Durée moy. (s) | Dégâts subis moy. | PV restants moy. |
|---|---|---|---|---|---|
| chef_puits | Sabreur | 6 / 6 | 43.9 | 40 | 60 |
| chef_puits | Mage | 6 / 6 | 46.8 | 16 | 84 |
| chef_cretes | Sabreur | 6 / 6 | 26.4 | 36 | 64 |
| chef_cretes | Mage | 6 / 6 | 38.3 | 39 | 61 |

### Chefs (après correction coop) — Coop (Sabreur + Mage)

| Chef | Victoires | Durée moy. (s) | Attaques reçues J1 / J2 (moy.) |
|---|---|---|---|
| chef_puits | 4 / 4 | 35.8 | 6.3 / 6.3 |
| chef_cretes | 4 / 4 | 21.6 | 4.0 / 3.8 |

### Chefs (après correction coop) — Pression selon la position (héros qui ne fait qu'esquiver, 30 s)

| Chef | Position | Menaces visant le héros | Intervalle moyen (s) | Dégâts subis |
|---|---|---|---|---|
| chef_puits | perche | 11 | 2.7 | 0 |
| chef_puits | pilier | 11 | 2.7 | 0 |
| chef_puits | distance | 8 | 3.9 | 18 |
| chef_puits | contact | 13 | 2.3 | 58 |
| chef_cretes | perche | 10 | 3.1 | 48 |
| chef_cretes | pilier | 9 | 3.5 | 64 |
| chef_cretes | distance | 13 | 2.3 | 56 |
| chef_cretes | contact | 11 | 2.7 | 32 |

Échecs de critère : 0

## Builds de reliques (mesuré AVANT la correction coop des chefs)
### Solo, par build

| Chef | Héros | Build | Victoires | Durée moy. (s) | Dégâts subis moy. |
|---|---|---|---|---|---|
| chef_puits | Sabreur | aucune | 4 / 4 | 45.4 | 39 |
| chef_puits | Sabreur | offensif | 4 / 4 | 32.4 | 24 |
| chef_puits | Sabreur | defensif | 4 / 4 | 45.4 | 39 |
| chef_puits | Sabreur | complet (5) | 4 / 4 | 32.6 | 24 |
| chef_puits | Mage | aucune | 4 / 4 | 48.3 | 16 |
| chef_puits | Mage | offensif | 4 / 4 | 38.1 | 7 |
| chef_puits | Mage | defensif | 4 / 4 | 48.3 | 16 |
| chef_puits | Mage | complet (5) | 4 / 4 | 38.1 | 7 |
| chef_cretes | Sabreur | aucune | 4 / 4 | 26.7 | 44 |
| chef_cretes | Sabreur | offensif | 4 / 4 | 20.1 | 24 |
| chef_cretes | Sabreur | defensif | 4 / 4 | 26.7 | 44 |
| chef_cretes | Sabreur | complet (5) | 4 / 4 | 20.0 | 24 |
| chef_cretes | Mage | aucune | 4 / 4 | 39.8 | 23 |
| chef_cretes | Mage | offensif | 4 / 4 | 31.1 | 26 |
| chef_cretes | Mage | defensif | 4 / 4 | 39.8 | 23 |
| chef_cretes | Mage | complet (5) | 4 / 4 | 31.1 | 26 |

### Coop (Sabreur + Mage), par build

| Chef | Build | Victoires | Durée moy. (s) | Dégâts subis moy. (J1 + J2) |
|---|---|---|---|---|
| chef_puits | aucune | 4 / 4 | 27.8 | 6 |
| chef_puits | complet (5) | 4 / 4 | 23.7 | 6 |
| chef_cretes | aucune | 4 / 4 | 15.4 | 0 |
| chef_cretes | complet (5) | 4 / 4 | 12.9 | 0 |

### Mage contre le chef des Crêtes : où part le temps (sans relique)

| Héros | Durée moy. (s) | Dégâts/s moyens | Part du temps : chef en bond / en attaque / autre | Actions du bot (tir-combo / esquive / navigation-recul) |
|---|---|---|---|---|
| Sabreur | 26.7 | 24.2 | 24 % / 20 % / 55 % | 80 % / 6 % / 15 % |
| Mage | 39.8 | 16.5 | 31 % / 20 % / 49 % | 55 % / 4 % / 41 % |

### Coût de calcul (combats avec effets, headless)

Temps de physique par image : médiane 2.89 ms, 99e centile 3.31 ms, max 3.31 ms (budget 16,7 ms).
