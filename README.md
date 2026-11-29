# OLBI — La Nuit de 23h42 (v1.0)

Jeu d'exploration hivernale contemplatif et d'énigmes en **Pure-ASCII TrueColor natif** (moteur Godot 4.7 GPU 1 draw call + couche flottante sous-pixel 165 Hz), conçu sans HUD permanent ni horreur, autour du mystère silencieux de *La Nuit de 23h42*.

## Contenu de la version v1.0
- **6 biomes interconnectés & 8 refuges/intérieurs** :
  1. *Forêt de Givre* & Tanière du renard
  2. *Le Hameau Endormi* (Terrier des lapins, Chalet Silencieux, Ancien Atelier — énigme des 2 braseros)
  3. *Le Lac Miroir & Marais Gelés* (Hutte des castors — énigme silencieuse des 3 braseros `~ -> ^ -> o`)
  4. *Les Grottes de Cristal & Galerie* (Niche des hermines — énigme harmonique des 3 cristaux `I / II / III`)
  5. *Le Bois Mort & Le Vieux Clocher* (Sanctuaire des oiseaux — énigme des 3 carillons)
  6. *L'Ascension & La Gare du Col* (Salle d'attente, révélation devant le bassin d'eau claire, **2 fins jouables** et générique Pure-ASCII)
- **23 souvenirs & notes** accordés Homme/Femme, sauvegarde automatique JSON (`user://save.json`), Carte de la Vallée (`M` / `Y` / `View`), Carnet (`Tab` / `X`), options graphiques/audio/vibrations en direct (`user://settings.cfg`).
- **Support complet Clavier + Manette Xbox/SDL** (déplacement analogique fluide, bascule automatique des prompts `[E]` ↔ `[A]`, micro-vibrations optionnelles).
- **Bande-son & SFX** : piste musicale continue de 15 min sur le bus `Music` (avec effet cocon en intérieur et ducking pendant la révélation) + 28 bruitages WAV sur le bus `SFX` (pas par surface, énigmes, échos, UI, réverbération en grotte et au clocher).

## Installer ou lancer le jeu

### Via les installateurs autonomes (aucun prérequis)
Générer les deux installateurs `v1.0` dans `dist/` :
```bash
./tools/build_installers.sh --all
```
- **Linux (Fedora KDE Plasma / GNOME / CLI, sans `sudo`) :**
  ```bash
  ./dist/OLBI-v1.0-Linux-Installer.sh
  ```
- **Windows 10/11 (64-bit, sans droits admin) :**
  Lancer `dist/OLBI-v1.0-Windows-Setup.exe` *(si Windows SmartScreen s'affiche : « Informations complémentaires » → « Exécuter quand même »)*.

### Depuis les sources (Godot 4.7)
```bash
# Linux
godot --path /home/jerome/Documents/olbi

# Windows (ou double-clic sur jouer.bat)
godot --path .
```

### Tests automatisés (headless — 573 assertions)
```bash
godot --headless --import --quit --path .
godot --headless --path . res://tests/full_playthrough_test.tscn
```

## Contrôles

| Action | Clavier / Souris | Manette (Xbox / SDL) |
|---|---|---|
| Se déplacer | `Z Q S D` ou `Flèches` | Stick gauche (analogique) ou Croix directionnelle |
| Interagir / Confirmer | `E` / `Entrée` | `A` (bouton bas) |
| Retour / Annuler | `Échap` | `B` (bouton droite) |
| Carte de la Vallée | `M` | `Y` ou `View / Back` (`LB`/`RB` bascule Carte ↔ Carnet) |
| Carnet (notes & souvenirs) | `Tab` | `X` |
| Pause & Options en direct | `Échap` | `Start` |
| Densité grille ASCII | `F1` / `F2` (ou Options) | Options (`Start`) |

## Documentation projet
- [CONTEXT.md](CONTEXT.md) — Architecture technique, moteur Pure-ASCII et commandes de test
- [WORLD.md](WORLD.md) — Géographie des 6 biomes, trame narrative et règles anti-spoil
- [TODO.md](TODO.md) — Historique complet des phases réalisées (Phases 1 à 11)
