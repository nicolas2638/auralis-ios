# Auralis 5.1 pour iPhone

Ce dossier contient le projet iPhone et ses tests. L’IPA installable s’obtient après compilation et signature. Les fichiers audio personnels restent en dehors du projet.

## Première écoute

Dans **Mes titres**, touche **+** pour ajouter des fichiers audio ou un dossier. Pour reprendre une bibliothèque depuis le PC, choisis **Depuis mon PC**. Le menu **…** donne accès aux réglages, aux artistes, aux albums et à l’historique.

Pour une mise à jour, garde tes originaux sur le PC et exporte tes listes dans les réglages. L’export des listes ne contient aucun MP3. Garde l’application existante et utilise le même compte de signature et le même identifiant d’application. Ne désinstalle pas l’ancienne version pour faire de la place.

## Créer une playlist

Dans **Pour toi**, décris ta sélection en français ou en italien. Tu peux aussi partir du raccourci **Créer une playlist** dans **Mes titres**.

- « 15 titres italiens pour danser sans rap »
- « 10 brani italiani anni 90 senza Laura Pausini »
- « 20 morceaux entre 105 et 125 BPM »
- « Mes favoris sans les titres déjà écoutés »

Touche **Options et exclusions** pour régler le nombre de titres, choisir les favoris, varier les artistes ou éviter les 20 dernières écoutes. Sépare les noms à exclure par des virgules. Le nombre écrit dans la demande a priorité sur le réglage, dans la limite de 200.

Auralis utilise les informations des fichiers, le nom des dossiers et les tempos connus. Les estimations de langue et de style peuvent se tromper. Un morceau sans année fiable peut manquer dans une demande par décennie. Pour chercher par tempo, utilise **Analyser les tempos manquants**, garde l’app ouverte, puis relance la sélection. L’analyse peut être interrompue.

Le mode local fonctionne sans compte. L’IA de l’iPhone et l’assistant Ollama sur le PC associé restent facultatifs. Si tu choisis Ollama, le texte de la demande part vers ce PC. Par défaut, la sélection reste sur l’iPhone. Les réglages de paroles en ligne restent indépendants.

Dans l’aperçu, touche un titre pour l’écouter. Les flèches circulaires le remplacent quand il reste une autre proposition. Le signe moins le retire de l’aperçu. **Ajouter d’autres titres** complète la sélection. Modifie le nom, puis touche **Enregistrer dans Playlists**. L’aperçu reste en mémoire pendant les changements d’onglet, jusqu’à la fermeture de l’app. Pour composer une liste à la main, choisis **Playlists → Choisir les titres moi-même**.

## Ressentir les MP3

Lance un fichier local et touche le mini-lecteur. Active **Musique tactile**, règle l’intensité et touche **Tester**. Deux vibrations permettent de vérifier le réglage. Le même panneau se trouve dans **Studio**.

- **Rythme** suit les attaques du son. **Basses** conserve surtout les pulsations graves.
- L’analyse locale travaille par petits extraits, sans micro et sans réécrire les MP3. Elle s’arrête en pause et quand l’app quitte le premier plan. La lecture audio peut continuer en arrière-plan.
- **Privilégier la piste Apple** est facultatif sur iOS 18 et plus. Active aussi **Réglages → Accessibilité → Musique tactile** sur l’iPhone. Si un code ISRC est présent et qu’iOS confirme une piste tactile, Auralis transmet ce code à la lecture système. Dans les autres cas, l’analyse locale reste disponible. Le lecteur web Lyra et les liens en ligne ne sont pas analysés.
- Les vibrations peuvent augmenter la consommation de batterie. Le délai dépend aussi de la sortie audio, en particulier en Bluetooth. Leur ressenti se vérifie sur un iPhone physique.

## Projet et vérifications

Le projet part de la version stable 5.0.0, révision `c2ff5b2128177fae05423ed3917406654d166076`. L’identifiant reste `be.auralis.music` et le numéro de build est 510. Les données de la bibliothèque, l’historique et l’égaliseur gardent les clés de stockage de la version 5.

- `node Checks/verify.mjs` vérifie les règles partagées, le classement, les cas en français et en italien, les exclusions, les empreintes, les imports et Automix.
- Le fichier `project.yml` décrit l’app et les tests pour XcodeGen. Sur Mac, utiliser Xcode 26 ou ultérieur et XcodeGen 2.49.1, puis lancer `xcodegen generate` dans le dossier du projet. Ouvrir `Auralis.xcodeproj` et sélectionner le schéma Auralis.
- Le flux iPhone dans `.github/workflows/studio-iphone.yml` cible la branche `auralis-ios-5-1`. Il vérifie le paquet arm64 et prévoit les tests sur simulateur quand celui-ci est disponible. L’artefact produit par la compilation n’est pas signé.
- Les tests natifs incluent une piste synthétique, les silences, la reprise après déplacement, le filtrage des basses, la lecture d’une base de la version 5 et la sélection locale. Ils nécessitent Xcode. Le simulateur ne permet pas de confirmer le ressenti physique des vibrations.

Les fonctions de la version 5 sont décrites dans `STUDIO.md`. Pour les menus et le suivi de version sur iPhone, les indications de ce fichier-ci sont prioritaires.
