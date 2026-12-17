# Auralis 4.1 · Studio

## Première écoute

Dans Windows, ouvre le dossier de musique. Laisse le disque connecté. Sur un téléphone, importe tes fichiers depuis le sélecteur ou utilise le transfert Wi-Fi. Les fichiers locaux se lisent sans compte.

Dans la bibliothèque sur iPhone, ouvre **Studio**. Sur Android, utilise **Studio** en haut de l’écran. Sur le PC, le bouton est dans la colonne de gauche.

| Fonction | Utilisation |
| --- | --- |
| DJ personnel | Démarre jusqu’à 30 titres. Les favoris, les artistes écoutés, les morceaux récents et les analyses déjà disponibles orientent la sélection. |
| Pour toi | Écris une demande en français ou en italien. Le mode local utilise les informations disponibles sur les titres. Le mode Ollama est facultatif. |
| Égaliseur | Règle basses, voix et aigus. Sur Android, le moteur audio de la sortie doit accepter l’égaliseur. |
| Volume équilibré | Auralis estime le niveau sur un extrait et atténue les passages globalement plus forts. Les fichiers restent intacts. |
| Automix | Active le fondu pour les morceaux locaux. Les estimations de tempo, de tonalité et de durée guident sa longueur. Un résultat peu fiable peut rester vide. |
| Reprise | Rouvre l’application et choisis le bouton Reprendre. Le point d’écoute est conservé sur cet appareil, à quelques secondes près. |
| Sommeil | Choisis 15, 30 ou 60 minutes. La pause s’applique au lecteur local. |
| Historique et statistiques | Consulte les morceaux récents, la durée d’écoute et les artistes les plus écoutés. L’effacement se limite aux données d’écoute de cet appareil. |
| Karaoké | Pendant la lecture, ouvre **Studio → Paroles · Karaoké** ou **Karaoké · Paroles**. Les lignes synchronisées suivent le morceau. Tu peux aussi lire le texte simple. |
| Doublons | Une empreinte SHA-256 regroupe les copies identiques. Compare les enregistrements ayant le même titre et le même artiste avant de faire du tri. |
| Grandes commandes | Utilise les boutons agrandis. Configure la lecture avant de conduire. |

Ces outils agissent sur les fichiers lus par Auralis. Le lecteur de Lyra reste indépendant.

## Paroles hors ligne

1. Lance un morceau local sur l’appareil avec Internet. Quand les paroles ne sont pas déjà disponibles, Auralis cherche le titre et l’artiste sur [LRCLIB](https://lrclib.net/docs). Le son reste sur l’appareil. La durée aide à choisir une version localement.
2. Ouvre les paroles dans **Studio**. Une fois la mention « Hors ligne » affichée, les paroles restent dans le stockage privé de cet appareil, même après fermeture. Les MP3, les exportations et les transferts Wi-Fi ne contiennent pas les textes téléchargés. Chaque appareil fait sa première recherche indépendamment.
3. Si rien ne correspond, vérifie le titre et l’artiste. Appuie sur **Rechercher sur LRCLIB** pour refaire un essai sans attendre le délai automatique de 24 heures après une recherche sans résultat. Un incident réseau permet un nouvel essai à la prochaine écoute. Un fichier .lrc en UTF-8, avec des repères comme [00:12.50], peut aussi être importé et reste prioritaire.
4. Dans **Studio → Paroles hors ligne**, désactive **Paroles automatiques** pour utiliser uniquement ta copie locale, sauf recherche manuelle. L’effacement des textes téléchargés garde tes imports personnels. Si la recherche est activée, la prochaine écoute relancera une recherche. Désinstaller l’application mobile ou effacer ses données peut supprimer la bibliothèque et les téléchargements.

La vérification Android utilise une application de test séparée. Elle interroge LRCLIB avec un exemple public, puis rouvre le cache sans connexion. En cas d’indisponibilité, le test indique explicitement le remplacement de la réponse par un exemple local. Seul l’état du test est journalisé.

## Transfert privé

1. Sur le PC, ouvre Studio et choisis **Partager en Wi-Fi** ou **Avec Ollama**. Vérifie le dossier affiché et utilise un réseau privé de confiance. Si le pare-feu demande un choix de réseau, limite le partage au réseau privé.
2. Sur un téléphone relié au même réseau, scanne le QR code dans Auralis. Sur iPhone, ouvre **Depuis mon PC**. Sur Android, ouvre **Studio**.
3. Vérifie l’espace libre et lance la copie. Garde Auralis ouvert sur les deux appareils pendant le transfert. Les fichiers audio vont du PC vers le téléphone, avec contrôle d’intégrité.
4. Pour récupérer des favoris et playlists du téléphone sur le PC, choisis **Proposer mes listes au PC** et valide leur fusion sur Windows. Les ajouts sont fusionnés. Les suppressions ne se propagent pas automatiquement.
5. Pour transférer les changements sur un autre appareil, arrête puis relance le partage. Termine le partage quand tu as fini. Une session expire au bout d’une heure.

Le QR code donne accès aux fichiers musicaux pris en charge dans le dossier choisi et ses sous-dossiers, aux listes et éventuellement au modèle local. Garde-le privé. Auralis utilise une connexion TLS avec empreinte du certificat et un jeton aléatoire. Le PC n’accepte aucun chemin de fichier envoyé par le téléphone.

Pour le mode Ollama, démarre Ollama avec le modèle qwen3:8b sur le PC. Seule la demande est transmise au modèle via l’adresse de boucle locale. Il n’est pas nécessaire d’exposer le port d’Ollama au réseau.

## Installation et voiture

- L’APK de test exige Android 8 ou plus récent et un composant Android System WebView à jour. Son identifiant est distinct de la version 4.0 pour éviter d’avoir à la désinstaller. Les deux bibliothèques restent séparées. La signature de test est générée pour chaque compilation.
- L’IPA arm64 cible iOS 16 ou plus récent. La sortie GitHub est non signée. Conserve une sauvegarde de tes listes et les originaux de tes morceaux avant une réinstallation.
- Le programme Windows x64 est non signé. Il utilise .NET Framework 4.8 et Microsoft Edge WebView2.
- Le service Android Auto publie la bibliothèque locale via MediaBrowserService. Google peut limiter la visibilité des APK de test dans Android Auto.
- L’interface CarPlay Audio nécessite l’autorisation d’Apple et une signature avec le profil de provisionnement correspondant. L’IPA standard ne l’active pas. Les commandes agrandies et les commandes multimédias restent disponibles séparément.
- Windows dispose de grandes commandes et des touches multimédias. Les fonctions de projection en voiture appartiennent aux systèmes mobiles.

## Sources et vérification

Les workflows Studio utilisent la branche paroles-hors-ligne. Ils ciblent un exécuteur macOS pour iPhone, Windows pour le PC et Linux pour Android. Les anciens workflows gardent leurs propres branches. Les fichiers texte d’Auralis contiennent le moteur partagé. Les tests de logique se lancent avec `node Checks/verify.mjs` et `node Android/test.mjs`.

Le lecteur QR Android utilise ZXing Core 3.5.3 sous licence Apache 2.0. Le générateur de QR sur le PC utilise go-qrcode sous licence MIT. Le lecteur Windows intègre le chargeur et les bibliothèques du SDK Microsoft WebView2. Voir les conditions des projets respectifs avant redistribution.
