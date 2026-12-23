# Auralis 5.3 — multi-plateformes (travail en cours)

## État vérifié du dépôt
- Projet iOS Swift/XcodeGen existant ; version déclarée dans `project.yml` : 3.0.0.
- Workflow existant : compilation IPA non signée et compagnon Windows en Go.
- Aucune application Android, Android TV ou macOS complète n'est encore présente dans cette branche de base.
- La branche `main` ne doit pas être modifiée par ce chantier.

## Fonctionnalités prévues
1. Paramètres > Comptes musicaux : Spotify, Apple Music, YouTube Music, Lyra et MP3 locaux ; affichage de l'état de connexion et déconnexion.
2. Recherche en ligne : une plateforme sélectionnée ou « Toutes » ; résultats dédupliqués et source affichée.
3. Playlists : sections « Toutes », « Plateformes » et « MP3 locaux » ; rafraîchissement des listes distantes selon API.
4. Playlists MP3 : choix et stockage local d'une image de couverture ; sauvegarde et restauration des métadonnées.
7. Conserver les fonctions existantes : MP3 hors ligne, lecteur, automix, paroles, widgets lorsqu'ils existent.

## Contraintes techniques et de sécurité
- OAuth 2.0 avec PKCE lorsque pris en charge ; ne jamais demander le mot de passe d'une plateforme dans Auralis.
- Ne pas committer de client secret, token, mot de passe ou fichier MP3 privé.
- Les fonctionnalités dépendent des API et droits réels : Spotify n'autorise pas l'extraction de pistes en MP3 ; l'accès au lecteur peut nécessiter Premium et des approbations.
- YouTube Music et Lyra : vérifier les API, autorisations et identité exacte du service avant de promettre une synchronisation.
- Ne pas annoncer une synchronisation fonctionnelle avant des tests de bout en bout avec comptes autorisés.

## Cibles de livraison
| Cible | Point de départ | Travail restant |
| --- | --- | --- |
| iOS | SwiftUI existant | Interfaces, adaptateurs API, tests, IPA |
| Windows | compagnon Go existant | vraie interface musicale Windows, packaging |
| macOS | aucun target macOS vérifié | target/app et compilation |
| Android | aucun projet Android vérifié | application, tests, APK |
| Android TV | aucun projet TV vérifié | interface TV et APK |

## Étapes de réalisation
- [x] Créer la branche isolée.
- [x] Poser la spécification et le modèle de fournisseurs.
- [ ] Inspecter et adapter les vues SwiftUI existantes sans régression.
- [ ] Implémenter les authentifications officielles.
- [ ] Implémenter les synchronisations et les images de playlists MP3.
- [ ] Ajouter les applications Android, Android TV, macOS et Windows.
- [ ] Ajouter des workflows de compilation par plateforme.
- [ ] Compiler et tester les artefacts avant livraison.

**Note :** ce document ne signifie pas que les applications 5.3 sont compilées ou que les connexions aux services sont opérationnelles.
