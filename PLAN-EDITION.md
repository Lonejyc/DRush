# DRush : plan pour la retouche et les raccourcis

Statut : implémenté. Les raccourcis ci-dessous sont les défauts, modifiables dans les Réglages (`⌘,`).

## Objectif

Recadrer une photo et régler l'exposition, la balance des blancs et les autres réglages de base, sans quitter le tri et sans jamais modifier les fichiers de la carte.

## Hypothèses

- La retouche porte sur le **JPG**. Le RAF est copié tel quel, comme pour le noir et blanc actuel.
- Les réglages sont **non destructifs** : ils sont enregistrés avec les choix, puis appliqués à la copie.
- Une photo retouchée donne **un seul JPG retouché**, EXIF conservés.
- Aucune dépendance ajoutée : Core Image suffit.

### Pourquoi le JPG et pas le RAF

| | JPG (proposé) | RAF (`CIRAWFilter`) |
|---|---|---|
| Rendu Fujifilm (simulation de film) | conservé | perdu, à recréer |
| Récupération des hautes lumières | limitée | bonne |
| Balance des blancs | correction relative | vraie température en kelvins |
| Vitesse | compatible avec le tri | décodage nettement plus lent, à mesurer |

Le RAF pourra venir plus tard, avec les mêmes réglages enregistrés.

## Réglages

- **Cadre** : recadrage (libre, original, 1:1, 3:2, 4:5, 16:9), redressement, rotation de 90°.
- **Lumière** : exposition, contraste, hautes lumières, ombres, blancs, noirs.
- **Couleur** : température, teinte, vibrance, saturation, noir et blanc.
- **Détail** : netteté.

## Raccourcis

Ce qui gêne aujourd'hui : `R`, `J` et `X` sont éparpillés sur un clavier AZERTY, les deux mains sont prises par les choix et les flèches, il n'y a ni annulation, ni retrait d'un choix, ni aide à l'écran.

Principe proposé : **main gauche pour décider, main droite pour naviguer**.

| Action | Aujourd'hui | Proposé |
|---|---|---|
| Supprimer | `X` | `X` |
| Garder le JPG | `J` | `D` |
| Garder JPG + RAF | `R` | `F` |
| Photo précédente / suivante | `←` `→` | `←` `→` |
| Annuler la dernière action | aucun | `⌘Z` (`⇧⌘Z` rétablit) |
| Retirer le choix | aucun | `⌫` |
| Zoom | `Z` | `Espace` |
| Comparer | `C` | `C` |
| Noir et blanc | `B` | `B` |
| Ouvrir / fermer la retouche | aucun | `E` |
| Recadrer | aucun | `R` (`Entrée` valide, `Échap` annule) |
| Voir l'original | aucun | `V` maintenu |
| Copier / coller les réglages | aucun | `⌘C` / `⌘V` |
| Terminer la session | bouton | `⌘↩` |
| Aide des raccourcis | aucun | `?` |

Les raccourcis passent aussi dans la **barre de menus** : ils deviennent visibles et ne dépendent plus du focus de la photo (`PhotoNSView.keyDown`), ce qui compte dès qu'un panneau de curseurs existe.

`R` change de sens (garder JPG + RAF → recadrer) : les boutons, le README et `PLAN.md` sont mis à jour en même temps.

## Architecture

1. **`Adjustments`** (`DerushCore`) : struct `Codable` et `Equatable`, avec le cadre et les curseurs. Elle absorbe le booléen `blackAndWhite`.
2. **`DecisionStore`** : `Record` gagne un champ `adjustments` optionnel. Les fichiers JSON existants avec `blackAndWhite` restent lus.
3. **`Develop`** (`DerushCore`) : une seule fonction `CIImage + Adjustments → CIImage`, utilisée par l'aperçu et par la copie. Elle remplace `BlackAndWhite`.
4. **Aperçu** : une photo sans réglage garde l'affichage actuel. Une photo retouchée est rendue par un `CIContext` Metal dans une `IOSurface`, à la taille écran (pleine résolution en zoom).
5. **Copie** : `Transfer.copy` convertit le JPG dès que les réglages ne sont pas neutres. Dimensions, orientation et miniature EXIF sont recalculées après recadrage.
6. **Interface** : en mode retouche, un panneau de curseurs remplace le rail des décisions. Double-clic sur un curseur : retour à zéro. Les miniatures montrent les réglages et un badge.

## Étapes

Chaque étape est testée avant de passer à la suivante.

1. **Raccourcis** : nouveau mapping, menus, annulation, retrait d'un choix, aide `?`.
   → vérif : tests sur l'annulation et le retrait, puis chaque touche essayée sur un clavier AZERTY.
2. **Modèle et sauvegarde** : `Adjustments`, persistance, reprise des anciens choix.
   → vérif : tests, dont la lecture d'un JSON au format actuel.
3. **Prototype exposition + balance des blancs** (risque principal : la fluidité).
   → vérif : curseur → image en moins de 33 ms à la taille écran, navigation toujours sous 100 ms.
4. **Copie des photos retouchées**.
   → vérif : tests sur la taille, le profil couleur, les EXIF, la différence de rendu avec l'aperçu, et l'original intact.
5. **Autres curseurs**.
   → vérif : un test par réglage, valeur neutre sans effet.
6. **Recadrage, redressement, rotation**.
   → vérif : tests sur les orientations EXIF 1, 3, 6 et 8, en couleur et en noir et blanc.
7. **Confort** : voir l'original, copier / coller, miniatures, README.
   → vérif : parcours complet sur une image disque de test.

## Points d'attention

- **Hautes lumières et ombres** : `CIHighlightShadowAdjust` ne couvre pas toute la plage voulue, une courbe (`CIToneCurve`) sera sans doute nécessaire.
- **Netteté** : son rayon dépend de la résolution, il faut le mettre à l'échelle pour que l'aperçu corresponde au fichier.
- **Qualité** : réenregistrer un JPG ajoute une légère perte (qualité 0,95, comme aujourd'hui).
- **Comparaison** : les réglages s'affichent dans les deux volets, mais se modifient sur la photo seule.

## Hors périmètre

Retouche locale (masques, pinceau), correction d'objectif, réduction de bruit, préréglages, histogramme, réglages automatiques, retouche du RAF.
