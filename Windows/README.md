# Auralis pour Windows 11 x64

Télécharge l’exécutable depuis l’artefact Auralis-Windows-x64 de la compilation Windows. Une fois extrait, il se lance seul avec le runtime Microsoft Edge WebView2 et .NET Framework 4.8 de Windows. La compilation est non signée.

## Démarrer

1. Choisis ton dossier de musique. Auralis analyse les sous-dossiers, déduplique les fichiers par SHA-256 et mémorise leur emplacement sans les déplacer. Laisse le disque connecté pendant l’écoute. Le bouton d’actualisation relit le dossier.
2. Clique sur un titre pour démarrer, sur le cœur pour le garder en favori ou sur le signe plus pour créer une playlist. Active Automix pour enchaîner les morceaux. Ctrl+K donne accès à la recherche.
3. Dans « Pour toi », essaie « Rap français » ou « Musica italiana anni 90 ». Le moteur local utilise les noms des morceaux, les métadonnées et les playlists disponibles. La lecture audio dépend des codecs de WebView2. Seuls les MP3 disposent du lecteur de tags ID3 intégré.
4. Dans « Réglages », importe un export JSON du site ou d’Auralis. L’export enregistre les listes et les favoris sans inclure les fichiers son. Utilise les mêmes fichiers audio sur chaque appareil pour retrouver les titres.

## Lyra

L’onglet Lyra charge son lecteur web officiel à la demande. Le compte Lyra se gère sur le site, sans compte Auralis. Le lecteur peut rester ouvert pendant que tu changes d’onglet. Démarrer une lecture locale ferme la lecture Lyra en cours. Les contrôles du bas servent aux morceaux locaux. Un compte nécessitant une fenêtre de connexion externe peut utiliser l’application du Microsoft Store. Ce compte reste distinct du profil intégré.

Les deux interfaces ont des profils WebView2 séparés. Le site Lyra ne reçoit ni les chemins, ni le contenu des fichiers, ni l’accès aux commandes Windows. Le service de transfert est lancé uniquement après activation explicite du partage. Les réglages, listes, profils web et index se trouvent sous %LOCALAPPDATA%\AuralisDesktop.

## Construction

Avec Visual Studio 2022 ou plus récent, les outils .NET Framework, NuGet et Node.js et Go 1.25, lance depuis la racine du dépôt sous PowerShell les commandes suivantes.

    node Checks/verify.mjs
    Push-Location Companion
    go mod tidy
    go test ./...
    go build -trimpath -o ../AuralisShare.exe .
    Pop-Location
    ./Windows/build.ps1
    Start-Process ./Auralis-5.0.0-Windows.exe -ArgumentList --self-test -Wait

Le test démarre l’exécutable dans un profil temporaire. Il génère un WAV et un MP3 synthétiques, vérifie le décodage, les tags ID3, les favoris, les listes et l’isolation du volet web sans contacter Lyra.

### Paroles hors ligne

Lors de la lecture locale, Auralis cherche d’abord un fichier LRC importé puis une copie dans le profil Windows. Si les deux manquent, il demande le titre et, si connu, l’artiste à [LRCLIB](https://lrclib.net/). La durée sert au choix sur le PC. Les réponses retenues sont stockées dans le sous-dossier LRCLIB de %LOCALAPPDATA%\AuralisDesktop, hors des sauvegardes JSON et des transferts Wi-Fi. Le texte simple s’affiche lorsque la synchronisation manque. Les recherches sans résultat fiable attendent 24 h avant un nouvel essai automatique.

Dans Studio → Paroles hors ligne, désactive la recherche automatique ou efface les téléchargements. Dans Studio → Paroles · Karaoké, tu peux aussi importer ton propre fichier .lrc. Les titres lus dans le lecteur externe Lyra restent séparés.
