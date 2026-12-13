# Organica · CB38 — cœur, reprise à pied, puits, carte et contraction

Candidat isolé sur v2 `99e4122913aac841e4759e243ec09a384c8de66f` (lot 5 intégré). Uniquement derrière `--organica-bloc`. Aucun changement du profil, du protocole numéroté, du Ver ou de publication. Les deux pairs du bloc doivent avoir le même terrain : son empreinte change avec les nouveaux appuis.

## A — Guérison et reprise durable

- La salle est considérée quittée une fois la dernière place partie. Si le cœur a reçu un coup pendant la visite, il regagne la moitié de sa blessure selon la règle validée. Un allié encore présent, un remontage technique, un checkpoint ou une visite sans coup ne déclenchent pas de soin. L’état de visite séparé et lié à la graine garde ses PV bruts dans une reprise prise pendant la visite. La mort du cœur prime sur cet état.
- Le lot 5 savait reprendre après **Quitter**, mais pas après un arrêt brutal juste après une couture. L’hôte enregistre désormais les franchissements stables, découvertes de carte et morts confirmées. Les événements d’une même image partagent une écriture différée ; une position impossible ne remplace pas l’ancien seuil. Aucun enregistrement à chaque déplacement et pas d’écriture de l’invité.
- Preuves : 14/14 sur le montage (dont invité restant, double soin, éviction et PV bruts). Vraie Arena solo, graine 51803, aller/retour 11→0→11 : 600→359 par dégâts ; fichier brut 359 avant départ, puis cœur stable à 479 après retour et remontage contrôlé. `run_cb38_organica_autosave.py` : 5/5, avec deux vrais arrêts SIGKILL et deux nouvelles instances. Graines 51803 et 91827 : franchissements à pied 0→11 et 6→3, écritures distinctes pour découverte et mort réelle, bonne salle et appui restaurés, aucune réapparition. La version antérieure échoue sur les deux découvertes sur disque. Le coup est injecté dans le vrai moteur de dégâts ; ce n’est pas un test de visée.

## B — Puits et couloirs

- Les puits inférieurs utilisent des corniches rocheuses rattachées au massif. Le tablier supérieur garde l’appui traversable déjà utilisé en reprise et ses appuis aux deux rives. Aucune dalle isolée. Test terrain 9/9 : 32 graines, 467 cellules, 934 bords réciproques, 182 contacts murés ; trois héros passent deux puits successifs à la montée et à la descente, sans dégât.
- Parcours natifs dans le bloc chargé par zones : deux graines et deux aller-retours sur trois salles, environ 2 063 px réels par parcours, même corps du début à la fin, huit preuves de nœuds et de colliders conservés par parcours, éviction puis recréation de la salle de départ. Le terrain n’est pas limité à des paires de cellules de laboratoire.
- Un couloir traversé a la même identité active dans l’arène et la mini-carte, sans conserver l’ancienne rencontre. Ses découvertes sont persistées par place, avec contrôle de la graine, et ne sont révélées ni par voisinage ni depuis la carte du partenaire. Témoin carte 6/6. Comme au lot 5, pour se remettre au sol après un arrêt en plein couloir, la reprise sûre pointe dans la dernière salle avec rencontre, sans perdre la découverte du couloir.

## C — Contraction, portes et non-régression

- Avant montage, le pied exact du portail est vérifié sur la vraie variante et les cases raccordées : corps 12×28 libre, support sous l’empreinte entière, sans déborder sur une couture. Si le pied n’est pas sûr après contraction, le reçu provisoire est annulé ; si le passage non contracté n’est pas sûr non plus, la porte ne change pas la scène. Les contrôles historiques restent en place. Suite 11/11 : rocher dans la définition séparée mais vraie ouverture du bloc, épaule dans la roche malgré centre libre, absence d’appui et coordonnées invalides.
- Portail natif solo, graine 51803 : seuil interdit vérifié, maintien physique 37 images, raccourci 3→14, variante 1→2, pose exacte (−2450,160) au sol sur le bloc. Vrai retour par le seuil au hall (80,280), état contracté gardé.
- Régression lot 5 : reprise solo/hall/haut de puits et version future, 7/7 sorties ; deux paires ENet consécutives chacune dans la même salle puis deux salles voisines, les deux places rétablies. Montage 16/16, autorité 7/7 et ancien essai Web 24/24 headless.

Recettes ciblées Linux / Godot 4.7.2, dossiers jetables, sans CI complète. Les scénarios partent d’une mise en place déclarée dans Organica ; ils ne rejouent pas toute la campagne depuis la Retenue.

**Non vérifié** : contraction et dernier départ du cœur en vrai duo réseau, SIGKILL après une découverte en duo, comportement IndexedDB en vrai navigateur, rendu/ressenti humain, Windows et panne électrique. Les tests classiques OFF n’ouvrent pas la sauvegarde du bloc.
