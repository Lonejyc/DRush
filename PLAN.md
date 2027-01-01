# Photo Derush : plan

App macOS native pour trier les photos d'une carte SD après un événement.

## Stack

**Swift + SwiftUI, décodage JPEG matériel avec VideoToolbox, sans dépendance externe.**

Pourquoi pas Rust/Tauri : le système décode déjà les JPG en matériel (environ 50 ms pour 40 MP, contre 320 ms avec ImageIO), et l'affichage reste natif, sans webview. La carte SD est le facteur limitant (environ 90 Mo/s) : les fichiers sont lus en mémoire bien avant d'être affichés.

## Contexte constaté (23/12/2026)

- Mac Apple Silicon, 32 Go de RAM, macOS 27.3.1, Swift 6.4.4.
- Xcode 27.3 installé : projet Xcode pour l'app, package Swift local `DerushCore` pour la logique testable.
- Carte « Fuji » en ExFAT : 396 JPG, 345 RAF, 22 Go, dont 51 JPG du 22/12.
- JPG de 7728 × 5152 (40 MP), environ 17 Mo. Une image décodée en pleine résolution pèse environ 160 Mo en mémoire.

## Critères d'acceptation

### Ouverture
1. L'app détecte la carte SD et propose les dates de prise de vue (EXIF), la plus récente présélectionnée. Plusieurs dates sont sélectionnables.
2. L'utilisateur choisit ou crée le dossier de destination.
3. Un JPG et un RAF de même nom, dans le même dossier, comptent pour une seule photo.

### Tri
4. La photo s'affiche en grand, dans le bon sens.
5. Chaque action est disponible à la souris et au clavier :

| Action | Souris | Clavier |
|---|---|---|
| Garder le JPG | bouton « Garder JPG » | `D` |
| Garder JPG + RAF | bouton « Garder JPG + RAF » | `F` |
| Supprimer | bouton « Supprimer » | `X` |
| Photo précédente / suivante | flèches à l'écran, clic sur une miniature | `←` `→` |
| Zoom 100 % | clic sur la photo, glisser pour se déplacer | `Espace` |
| Comparer 2 photos (zoom synchronisé) | bouton « Comparer » | `C` |
| Noir et blanc (aperçu et choix) | bouton « N&B » | `B` |

6. Après un choix, l'app passe à la photo suivante.
7. « Garder JPG + RAF » est désactivé si la photo n'a pas de RAF.
8. La bande de miniatures montre l'état de chaque photo et la progression.
9. Vitesse, ouverture, ISO et focale sont affichés.

### Fluidité
10. Passage à la photo voisine en moins de 100 ms, sans écran vide ni image floue intermédiaire.
11. Zoom sur la photo affichée en moins de 100 ms.

### Fin de session
12. Un récapitulatif indique ce qui sera copié et ce qui sera effacé.
13. Les fichiers sont copiés, puis chaque copie est vérifiée (SHA-256). Un fichier existant n'est jamais écrasé.
14. Si une seule copie ou vérification échoue, rien n'est effacé.
15. La suppression demande une confirmation séparée. Elle est définitive.
16. « Supprimer » ne fait que marquer la photo : rien n'est effacé avant cette confirmation. Le JPG et le RAF sont alors effacés.
17. Une photo gardée en « JPG » conserve son RAF sur la carte.
18. Les photos sans décision et les dates non sélectionnées ne sont jamais touchées.

### Noir et blanc
21. `B` affiche la photo courante en noir et blanc neutre, et ce réglage est enregistré. Une photo gardée ainsi est copiée en un seul JPG noir et blanc, EXIF conservés. Le RAF et les fichiers de la carte ne sont pas modifiés.

### Reprise et confidentialité
19. Les choix sont enregistrés au fur et à mesure dans `~/Library/Application Support`, et retrouvés à la réouverture. Une carte reformatée ne récupère pas d'anciens choix.
20. Aucun appel réseau, hors recherche et téléchargement des mises à jour (Sparkle).

## Étapes

Chaque étape est vérifiée et commitée avant de passer à la suivante. La suppression vient en dernier.

1. **Socle** : projet Xcode (généré depuis `project.yml` avec xcodegen) et package `DerushCore`.
   → vérif : `xcodebuild build` et un test d'exemple passent, l'app s'ouvre.
2. **Prototype de fluidité** (risque principal) : affichage et préchargement des voisines, à l'écran et en pleine résolution.
   → vérif : temps mesurés sur une copie des photos du 22/12, critères 10 et 11 tenus. Sinon, revoir le cache avant de continuer.
3. **Lecture de la carte** : détection, appariement JPG/RAF, EXIF, filtre par date.
   → vérif : tests sur les appariements, les JPG sans RAF, les noms identiques dans deux dossiers, les fichiers `._*`.
4. **Interface de tri** : boutons, clavier, souris, miniatures, infos, avancement automatique.
   → vérif : critères 4 à 9 passés un par un.
5. **Comparaison** : deux photos côte à côte, zoom synchronisé, décision sur chacune.
   → vérif : critères 10 et 11 toujours tenus.
6. **Sauvegarde et reprise**.
   → vérif : tests, puis fermeture forcée en cours de tri et réouverture.
7. **Copie, vérification, suppression**.
   → vérif : tests sur dossiers temporaires (copie échouée, destination pleine, carte retirée, nom déjà pris). Aucun effacement dans ces cas.
8. **Recette** sur une image disque de test, puis sur la vraie carte une fois les photos sauvegardées ailleurs.

## Points d'attention

- **Mémoire** : ne garder en pleine résolution que la photo courante et ses voisines ; précharger en priorité dans le sens de navigation.
- **Lecture sur carte SD** : précharger en arrière-plan, sans bloquer l'interface.
- **Défilement très rapide** : le délai de 100 ms suppose que le préchargement a eu le temps de suivre. Le mesurer à l'étape 2.
- **Suppression** : ne jamais effacer un fichier qui a changé depuis son analyse.

## Hors périmètre

Retouche du RAF et retouche locale (la retouche du JPG est décrite dans `PLAN-EDITION.md`), détection automatique du flou, vidéos, notation par étoiles, distribution de l'app à d'autres Mac.
