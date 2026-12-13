# Fixtures de compatibilité de la version Web publiée

Profil neuf jetable, généré par les entrées de jeu ordinaires de l’export Pages de
`1a9784fb1c07d74343f0cf4fa6d4451de4a7cb38` (déploiement 8505044412,
workflow 49050031356, artefact 16649580424). L’archive officielle avait le SHA-256
`46f58e18d70f914fddf2fe4c469aabdc8a6de54eedbe38fcbc3fe653a51b646b`.

Les trois fichiers viennent du même stockage IndexedDB dans un Chromium vierge :
clic réel « Essayer Organica », Hall, puis lecture des octets côté navigateur. Un
rechargement et un nouveau clic ont retrouvé le même Hall et le même identifiant
d’expédition dans cette ancienne version. Aucune sauvegarde personnelle, donnée
injectée ni modification de l’export. La fixture est celle d’avant rechargement.

La suite compare les empreintes des trois fichiers et le contenu du profil, du
monde et du seuil de reprise à la sérialisation d’origine. Ce test natif ne prouve
ni l’écriture IndexedDB ni la reprise de la version Web candidate.
