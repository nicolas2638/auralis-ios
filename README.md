# SideStore FR pour iPhone

Édition indépendante du 20 décembre 2026, sous licence GNU AGPL v3. Les auteurs de SideStore et AltStore conservent leurs droits. Cette branche sert uniquement à construire SideStore FR. Elle ne modifie aucune version d’Auralis.

## Installer la première fois

1. Sur Windows, installe [iTunes et iloader](https://docs.sidestore.io/docs/installation/prerequisites). Sur l’iPhone, installe [LocalDevVPN depuis l’App Store](https://apps.apple.com/be/app/localdevvpn/id6755608044).
2. Branche l’iPhone par USB. Autorise le PC sur le téléphone. Dans iloader, sélectionne l’appareil, connecte ton compte Apple et utilise **Importer IPA** avec le fichier de cette édition. Le bouton SideStore (Stable) installerait la version d’origine. Si un message propose de révoquer un certificat, lis-le avant de continuer. Les apps déjà installées avec ce certificat peuvent cesser de fonctionner.
3. Dans iloader, choisis **Gérer le fichier de jumelage** puis **Placer** en face de **SideStore**. Ne transmets jamais ce fichier à une autre personne.
4. Si nécessaire, approuve ton compte dans Réglages › Général › VPN et gestion de l’appareil. Active le Mode développeur dans Réglages › Confidentialité et sécurité, puis confirme après le redémarrage.
5. Connecte le Wi-Fi et LocalDevVPN. Ouvre SideStore, vérifie le jumelage et connecte le même compte Apple. Dans **Mes apps**, touche d’abord le nombre de jours de SideStore, laisse l’app se renouveler puis rouvre-la.
6. Utilise **Signer › Choisir un IPA** et confirme l’installation. Dans **Signer**, l’option **Garder les IPA signés** conserve les nouvelles copies dans Fichiers › Sur mon iPhone › SideStore › ResignedApps. Ces copies contiennent des profils personnels et restent destinées à ton appareil.

Avec un compte gratuit, 3 apps actives au total, dont SideStore, et 10 identifiants par période de 7 jours. Les extensions peuvent consommer des identifiants. Renouvelle les apps avant les 7 jours. Vérifie le compteur même si l’actualisation en arrière-plan est activée. Si SideStore expire ou si le jumelage est perdu, le PC peut être nécessaire. Une mise à jour depuis la source d’origine peut remplacer cette édition française.

## Version 1.0

[Compilation vérifiée du 20 décembre 2026](https://github.com/nicolas2638/auralis-ios/actions/runs/50638144414) sur Mac avec Xcode 26.6. L’IPA généré contient SideStore 0.7.0 modifié pour iPhone arm64, son widget et l’utilitaire de sauvegarde. La version minimale déclarée est iOS 15.0. Les contrôles portent sur le fichier et ne remplacent pas un essai sur iPhone.

L’empreinte SHA-256 de l’IPA avant signature personnelle est `cbc0c1f0afd4a500022c50ffd1ed1e9643183f94def75268ba3fcebaad2d3199`.

## Sources et reconstruction

Cette édition adapte [SideStore, révision 6133825](https://github.com/SideStore/SideStore/tree/613382511840fe3a8bcbb604eeb16edee492ce8e). Son code source correspondant associe cette révision et ses sous-modules fixes aux modifications intégrales publiées ici. Le script applique la traduction, ouvre Mes apps au démarrage, ajoute la feuille SignatureFR, protège l’export et retire la recopie du certificat privé dans le paquet. Les vérifications iOS, les profils et le moteur de signature SideStore restent nécessaires. Le nom SideStore est conservé pour le jumelage avec iloader. Certains outils avancés et les erreurs des services externes restent en anglais.

Sur macOS avec Xcode 26.6 (version utilisée pour le premier IPA), Python 3, Git et ldid, depuis ce dossier dans une copie propre, exécuter les commandes suivantes.

~~~sh
git clone --no-checkout https://github.com/SideStore/SideStore.git upstream
git -C upstream checkout --detach 613382511840fe3a8bcbb604eeb16edee492ce8e
git -C upstream submodule update --init --recursive
python3 prepare.py upstream
(cd upstream && make -B build && make fakesign && make ipa)
python3 check.py upstream/SideStore.ipa
~~~

La préparation reprend le marquage ad hoc de SideStore pour conserver les droits à la signature. L’IPA n’est pas signé avec un compte Apple. Aucune clé personnelle n’est nécessaire à la compilation. Les tests de structure ne valident pas la connexion, la signature personnelle ou le renouvellement sur un iPhone réel.

La licence et les conditions d’absence de garantie figurent dans [LICENSE](LICENSE). Projet d’origine et documentation sur [sidestore.io](https://sidestore.io).
