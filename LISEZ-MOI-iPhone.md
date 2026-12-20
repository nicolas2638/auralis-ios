# Auralis 5.2 pour iPhone

Cette mise à jour conserve la bibliothèque de la version 5 et ajoute deux widgets, une activité en direct et un affichage des paroles en grand.

## Avant de changer de version

Conserve tes MP3 d’origine. Exporte tes playlists et tes favoris depuis les réglages si tu souhaites une copie de secours. Cet export ne contient aucun fichier audio. Garde Auralis sur ton iPhone et utilise le même compte Apple et le même identifiant d’application dans Sideloadly.

L’IPA est non signée. Sous Windows, branche ton iPhone, glisse le fichier IPA dans Sideloadly et laisse l’extension **AuralisWidgets** dans l’app. Si Sideloadly demande de supprimer des extensions ou PlugIns, conserve celle-ci pour que les widgets et l’activité en direct soient disponibles. Ouvre l’app après l’installation. Une signature avec un compte Apple gratuit doit être renouvelée au bout de sept jours.

## Voir les paroles dans En veille

1. Dans les réglages de l’iPhone, active **En veille** et autorise les activités en direct pour Auralis.
2. Ouvre Auralis et lance un MP3. Touche le mini-lecteur, puis active **Paroles en veille**. Le titre et l’artiste pourront apparaître sans déverrouiller le téléphone. Si tu désactives **Afficher les paroles**, seul le suivi du morceau reste visible.
3. Vérifie que le panneau indique **Paroles synchronisées**. Pour un morceau sans repères de temps, ouvre **Paroles** pour chercher une version synchronisée ou importer un fichier LRC. Les paroles locales sont prioritaires.
4. Branche l’iPhone, pose-le immobile sur la tranche et verrouille-le. Touche la petite icône de l’activité Auralis pour voir le titre, l’artiste, la progression et les paroles en grand.

L’activité s’actualise sur les changements de ligne. iOS garde la main sur la cadence d’affichage, notamment lorsque la luminosité est réduite. Si l’activité a été balayée, touche **Relancer** dans Auralis. Les morceaux du lecteur web Lyra ne sont pas analysés.

Pour lire sans chargeur, choisis **Paroles en grand** dans le lecteur et tourne l’iPhone. Ce mode reste dans Auralis, suit l’horloge de lecture et permet de toucher une ligne pour reprendre à cet endroit. **Garder allumé** ne s’applique que pendant la lecture et lorsque cet écran est visible.

## Deux widgets

- **Auralis · Commandes** permet de reprendre la lecture, de la mettre en pause ou de changer de titre. Il existe en petit format et en format rectangulaire pour l’écran verrouillé.
- **Auralis · Paroles et veille** ouvre les réglages de l’activité en direct. Le format moyen offre aussi un accès aux paroles en grand, aux playlists et à Pour toi. Le format circulaire ouvre les paroles.

Les widgets et l’activité en direct de cette version demandent iOS 17 ou ultérieur. Ils partagent une seule extension. L’app principale conserve iOS 16 comme version minimale. Les widgets sont des commandes et des raccourcis. Le suivi ligne par ligne sur l’écran verrouillé est assuré par l’activité en direct.

## Vibrations et mises à jour

Dans **Studio → Musique tactile**, les modes **Rythme** et **Basses** traitent le fichier localement. L’option **Essayer en arrière-plan** est facultative. Auralis essaie de conserver les vibrations pendant la lecture audio avec l’iPhone verrouillé ou dans une autre app. iOS peut arrêter le moteur tactile. L’app respecte cet arrêt et peut reprendre au retour au premier plan. La piste Apple reste une option pour les enregistrements pris en charge.

La version 5.1 vérifie les mises à jour sur demande dans **Studio**. La 5.2 vérifie aussi à l’ouverture au maximum une fois par jour après une vérification réussie. Tu peux couper la vérification automatique dans **Studio**. Seules les métadonnées de version sont consultées sur GitHub. Le téléchargement, la signature et l’installation restent manuels.

## Fichiers du projet

Le fichier `project.yml` décrit les cibles Auralis, AuralisWidgets et AuralisTests. Les fichiers communs sont dans `Shared`. Les sources de l’extension sont dans `Widgets`. XcodeGen 2.49.1 permet de générer le projet Xcode. Le flux `.github/workflows/studio-iphone.yml` utilise un Mac standard et produit une IPA arm64 sans signature. Les tests de sélection musicale s’exécutent aussi avec `node Checks/verify.mjs`.

Le canal iPhone est le fichier `version.json` de la branche `auralis-ios-5-1` afin que les appareils qui utilisent encore cette version puissent vérifier les mises à jour. Pour chaque version annoncée, le lien cible une révision Git précise et l’annonce compare les octets téléchargés à l’empreinte SHA-256 du paquet validé.
