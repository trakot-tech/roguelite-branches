# Les cinq voix du Hautcreux

**[D]** Fiches d'écriture du premier palier. Les répliques, leurs boîtes et leurs conditions exactes sont dans [pnj.json](../../data/narration/pnj.json). Les liens privés ci-dessous guident les sous-entendus. Certains restent des secrets d'auteur.

## 0. Règles communes

Les PNJ sont intouchables et extérieurs au combat. Parler ne choisit ni camp ni destination. Aucune réplique ne fait chercher le repaire et aucun phénomène surnaturel n'est actif à la première expédition. Les réactions après manifestation exigent `surnaturel_vu`. La première rencontre peut évoquer un souvenir rapporté.

Chaque boîte comporte deux ou trois lignes de 60 caractères au maximum. Appui court sur Interagir pour ouvrir, puis Saut, Attaque ou Interagir pour avancer. Échap ferme le dialogue. Les conversations sont locales en coopération.

## 1. Sélection et mémoire

`NpcLines` lit les conditions dans l'état existant. `premiere` correspond à `exp == 0` et `exp` compte les expéditions précédentes. `dernier_retour` vient du journal des expéditions, `dernier_camp`, `dernier_vainqueur` et `dernier_attaquant` de l'historique du conflit. `dernier_cause` peut être déduit à la reprise. Les suffixes `_min` et `_max` sont inclusifs. `{echecs}` s'affiche sous forme de nombre.

Le premier échange prend la priorité la plus haute, puis l'ordre du fichier à égalité. En reparlant, la ligne `.repete` s'applique si elle existe et correspond au contexte. Sinon, les lignes `.ambiance.` admissibles sont proposées dans un ordre déterministe, hors réplique principale. `une_fois` utilise la fenêtre de première occasion déduite des compteurs et journaux, sans mémoire de lecture. La première défaite d'un chef doit être fraîche. Le premier témoignage d'un affleurement est prévu après le retour qui suit l'observation.

## 2. Présences

Vernelle, Cabre et Tracelin restent au Refuge. Lisandre taille près de l'entrée des Basses terres. Nève reste près de l'entrée de l'Escarpement, parfois derrière le point d'arrivée si le terrain impose ce placement. Le Refuge creusé garde Tracelin sur un appui de roche. Les gestes cités se lisent sur les [planches et fiches d'animation](../../art/npcs/NPCS.md). Seules les réactions présentes dans les données sont jouées avec les répliques.

## Vernelle, gardienne du feu

- **Passé et désir.** Ancienne porteuse pour les deux rives. Le jour où elle a pris le feu du Refuge, elle a reçu le nom de Vernelle avec la charge. Elle veut que quelqu'un puisse encore frapper à sa porte une fois les cuves vides.
- **Peur, secret et contradiction.** Elle craint qu'on transforme son feu en poste de garde. Elle frotte seule l'inscription sous la mousse, convaincue que le nom appartenait à une aïeule. Elle réclame la neutralité et garde pourtant un deuxième bol pour un blessé qu'elle s'attend à recevoir.
- **Liens.** Cabre lui confie les blessés, elle lave la laine qu'il prétend facturer. Lisandre emprunte ses seaux, souvent rendus trop secs. Nève a appris chez elle à repriser les chausses avant de reprendre les filets. Tracelin peut mesurer le seuil, elle surveille son ongle près du V. Elle a porté l'eau du Puits et mangé chez les Crêtes. Les deux maisons lui réclament la même louche.
- **Voix.** Tutoie chacun, emploie le pluriel quand elle voit deux paires de bottes. « Semelle », phrases courtes, impératif puis détail de ménage. « Bon » clôt les disputes. Humour de savon, balai, linge et bols. Elle ne nomme jamais le blessé pour lequel elle met un deuxième bol.
- **Arc.** De la dalle lavée à l'accueil de mains qui tremblent après un échec. Une victoire lui fait compter les places qu'elle garde sans y penser. Les rumeurs de camp ramènent toujours le héros à la table commune. À partir de trois expéditions passées, le nom reçu lui coûte une confidence. La canne ponctue l'inscription, la corde appartient au guide.

## Cabre, brancardier des deux rives

- **Passé et désir.** Sa sœur est revenue de la route plus légère que le bois qu'il tirait. Il a appris depuis à juger une charge par le souffle et tient à ramener vivant tout ce qu'il peut porter.
- **Peur, secret et contradiction.** Il redoute de sentir une charge cesser de bouger. Les longues encoches comptent les morts, les courtes les souffles qu'il a rapportés. Il annonce son prix à voix haute et glisse sa propre laine sous les nuques sans jamais en faire le compte devant elles.
- **Liens.** Vernelle reçoit les corps qu'il ne sait plus réchauffer. Lisandre lui a fourni une sangle qui garde le poids du bon côté. Nève lui réclame toujours sa laine, dont elle a fait son bandage. Tracelin lui emprunte le bâton pour comparer des longueurs, Cabre lui en cache la face longue. Le Puits charge sa luge de cuir trempé, les Crêtes empruntent ses couvertures.
- **Voix.** Tutoie, dit « voyage », passe au pluriel pour la paire. Segments brefs, presque des pesées. Bâton, sangle, charge, laine, souffle. Il facture pour plaisanter et s'interdit de prononcer le nom de sa sœur.
- **Arc.** Au premier échec il évalue le poids. Aux suivants il connaît la place exacte de la laine. Après une victoire, un chef redevient une charge vivante. Selon le camp rapporté, il compte des couvertures ou du cuir là où d'autres comptent des alliés. Après observation d'un appui qui cède, il demande le geste du pied. Le bâton s'anime sur les échecs.

## Lisandre, fontainière du Puits

- **Passé et désir.** A appris avec sa mère à décanter la boue en deux passes et à enregistrer chaque distribution. Elle cherche une pierre de crible qui tienne le temps d'apprendre à quelqu'un à la remplacer.
- **Peur, secret et contradiction.** Elle craint de compter des mesures qui n'existent plus. Elle a lu tout un été sans sortie dans le registre familial et a longtemps laissé circuler l'histoire du partage. Sa précision lui sert à établir une faute et à la dissimuler.
- **Liens.** Vernelle lui laisse prendre des seaux sans reçu et lui en tient rigueur à sa manière. Cabre sait ce que coûte un joint ouvert dans un cuir qui plie. Nève fait des nœuds là où Lisandre voudrait des graduations. Tracelin lui demande le délai exact de chaque phénomène, elle lui rend la question. Elle réserve sa loyauté au Puits et surveille les outres des Crêtes parce qu'elle en connaît la boue.
- **Voix.** Vouvoie même un adversaire, l'appelle par « vous » et le place par rapport à son trait. Constat mesuré puis réserve ou question précise. Empan, limon, dépôt, joint, charge. Humour rare et involontaire. Elle ne cite jamais le nom de sa mère, même quand elle ouvre son registre.
- **Arc.** Écarte d'abord les semelles de son trait. Évalue ensuite la chute d'un héros ou la victoire à l'aune des joints qui cèdent encore. Un garde secoué lui importe davantage qu'un remerciement. Les rapports des gardes changent selon les gestes des héros. À partir de deux expéditions passées, elle peut avouer l'été vide. Si le Puits s'assèche, ses chiffres deviennent une question publique. Elle croise les bras sur l'hostilité.

## Nève, repriseuse des filets des Crêtes

- **Passé et désir.** Une cheville foulée l'a écartée des porteurs. Elle raccommode les filets et veut que son petit frère puisse laisser de l'eau dans son bol sans se faire gronder.
- **Peur, secret et contradiction.** Elle redoute qu'il la croie quand elle promet le grand bol. Elle présente sa théorie des pioches du Puits comme une certitude alors que sa mère lui a seulement parlé de la porte fermée. Elle rêve de rejoindre les porteurs et surveille la navette qu'ils seraient bien incapables de manier.
- **Liens.** Vernelle lui a enseigné la reprise, Nève refuse qu'elle voie ses premières coutures. Cabre l'a bandée, elle porte sa laine avec insolence. Lisandre a un jour contrôlé l'eau tordue de son filet, souvenir qu'elle ressort à chaque crible. Tracelin lui laisse une largeur de craie, elle vérifie au fil. Elle revendique les Crêtes et reconnaît à contrecœur un geste des siennes chez les gens qu'elle attribue au Puits.
- **Voix.** Tutoie, dit « grosse botte ». Départ à l'emporte-pièce, chute qui révèle le bol. Navette, brin, nœud plat, maille. Elle raille avant de répondre. Elle ne parle jamais du père de son frère.
- **Arc.** Promet d'abord un bol sans savoir ce que les porteurs rapporteront. Prend les boucliers ou les fourches frappées personnellement. Après échec, reconnaît un autre bandage. Après victoire, demande à quoi sert la gloire à table. Si l'eau revient vraiment, elle boit le fond laissé par son frère. En reparlant après deux expéditions révolues, elle admet ce qu'elle a brodé. Le ricanement souligne surtout son dépit.

## Tracelin, releveur de seuils

- **Passé et désir.** Ancien apprenti d'un mesureur de conduites qui disait avoir vu des marches pâles. Il veut rendre à son maître un relevé qu'un autre pied pourrait reproduire.
- **Peur, secret et contradiction.** Sa main prend du jeu. Il a recopié une cote de son maître comme s'il l'avait prise lui-même. Depuis, il marque d'un point tout renseignement indirect. Il réclame des témoins et économise ses propres aveux.
- **Liens.** Vernelle lui prête le seuil et lui retire le droit de gratter la pierre. Cabre lui prête un bois droit dont Tracelin respecte les encoches. Lisandre vérifie ses mesures de limon. Nève lui a montré qu'un fil mouillé donne une longueur trompeuse. Il distingue la provenance des gardes du Puits et des porteurs des Crêtes, et laisse une marge à chaque rive.
- **Voix.** Vouvoie les « témoins ». Deux phrases, une mesure, une correction. Demi-pied, grain, cote, point, trait. Humour d'excuse consignée. Il ne donne jamais le nom de son maître ni les circonstances de sa disparition.
- **Arc.** Au premier départ, range les pâleurs au rang de souvenir rapporté. Après une chute, raye une estimation faite sur les héros. Après une victoire, laisse un blanc entre deux faits. Il entend les versions des deux camps sans les additionner. Une fois l'empreinte vécue, il demande au témoin de lui montrer le geste. Puis il envisage une prise à vérifier. Le relevé de l'inscription reste indépendant et le geste figé ponctue l'écoute.
