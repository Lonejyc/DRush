<p align="center"><img src="docs/images/icone.png" alt="L'icône de DRush : une touche de clavier avec deux chevrons" width="160"></p>

<h1 align="center">DRush</h1>

<p align="center">Trie au clavier les photos d'une carte SD Fujifilm, sur macOS :<br>
<b>supprimer</b>, <b>garder le JPG</b> ou <b>garder JPG + RAF</b>. Une touche, photo suivante.</p>

<p align="center"><img src="docs/images/tri.png" alt="L'écran de tri : miniatures à gauche, photo au centre, décisions à droite" width="100%"></p>

---

# Pour les utilisateurs

## Installer
1. Télécharge `DRush-<version>-arm64.dmg` depuis la [page des releases](https://github.com/Lonejyc/DRush/releases) et ouvre-le.
2. Glisse `DRush.app` sur **Applications**.
3. L'app n'est pas notarisée : au premier lancement, macOS la bloque. Autorise-la dans **Réglages Système > Confidentialité et sécurité > Ouvrir quand même**.
4. Autorise l'accès aux volumes amovibles quand macOS le demande : c'est ta carte SD.

<p align="center"><img src="docs/images/installation.png" alt="La fenêtre d'installation : DRush à glisser sur Applications" width="560"></p>

Prérequis : Mac Apple Silicon, macOS 27 ou plus récent. Pour désinstaller : mets `DRush.app` à la corbeille, ainsi que `~/Library/Application Support/PhotoDerush/`.

## Utiliser

**1. Choisis la carte, les dates et le dossier de destination.**

<p align="center"><img src="docs/images/ouverture.png" alt="L'écran d'ouverture : carte, dates à trier et destination" width="100%"></p>

**2. Trie.** Chaque choix est enregistré aussitôt, tu peux fermer l'app et reprendre plus tard.

| Touche | Effet |
|---|---|
| `R` | garder JPG + RAF |
| `J` | garder le JPG |
| `X` | supprimer |
| `B` | noir et blanc |
| `C` | comparer deux photos |
| `Z` | zoom (synchronisé en comparaison) |
| `←` `→` | photo précédente / suivante |

<p align="center"><img src="docs/images/comparaison.png" alt="La comparaison de deux photos côte à côte" width="100%"></p>

**3. Termine.** DRush copie les photos gardées, vérifie chaque copie, puis propose à part d'effacer les photos marquées « Supprimer ».

<p align="center"><img src="docs/images/fin.png" alt="Le récapitulatif de fin de session" width="560"></p>

## Ce qui est fait à tes photos
- **Les photos gardées restent sur la carte** : elles sont copiées vers ta destination, pas déplacées.
- **Chaque copie est vérifiée** (relecture et SHA-256). Un fichier existant n'est jamais écrasé : la copie prend un suffixe (`DSCF0001_2`).
- **L'effacement n'est jamais automatique.** Il n'est proposé qu'après des copies vérifiées, avec une case à cocher. Il est définitif.
- **Noir et blanc** : la photo est copiée en un JPG noir et blanc, EXIF conservés. Les fichiers de la carte ne sont pas modifiés.
- **Aucune donnée ne quitte ta machine** : l'app n'utilise pas le réseau.

## Limites connues
- Apple Silicon uniquement, app non notarisée.
- Pensée pour les cartes Fujifilm (JPG et RAF).
- Pas de retouche, de notation par étoiles ni de vidéos.

---

# Pour les développeurs

## Démarrer
```sh
open PhotoDerush.xcodeproj            # Xcode 27
cd DerushCore && swift test           # tests de la logique
xcodegen generate                     # après avoir ajouté un fichier ou modifié project.yml
./installer/build-dmg.sh              # image disque dans installer/
```

## Architecture
- `DerushCore/` : la logique, sans interface, testée avec Swift Testing (lecture de la carte, décisions, copie vérifiée, effacement, noir et blanc).
- `PhotoDerush/` : l'app SwiftUI et AppKit (affichage par `CALayer`, cache et préchargement des images).

Le projet, le dossier et l'identifiant de l'app gardent l'ancien nom `PhotoDerush`, pour conserver les choix déjà enregistrés.

## Crédits
Polices [Inter](https://github.com/rsms/inter) et [Space Grotesk](https://github.com/floriankarsten/space-grotesk) sous licence SIL OFL ([textes](PhotoDerush/Fonts)). Les images des captures sont des paysages de synthèse. DRush est un projet indépendant, non affilié à Fujifilm.
