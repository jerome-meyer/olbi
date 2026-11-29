# OLBI — Exploration Contemplative Pure-ASCII (Godot 4.7)

Jeu d'exploration hivernale et d'énigmes en **Pure-ASCII TrueColor natif** (rendu GPU 1 draw call + couche flottante sous-pixel 165 Hz), conçu sans HUD permanent ni horreur, autour du mystère silencieux de *La Nuit de 23h42*.

## État actuel du projet
- **Jouable** : Menu principal complet (`Continuer`, `Nouvelle Partie` Homme/Femme, `Options`, `Quitter`), cinématique d'ouverture, **Biome 1 — Forêt de Givre** (+ *Tanière du renard*), **Biome 2 — Le Hameau Endormi** (+ *Terrier des lapins* & *Chalet Silencieux*), sauvegarde automatique JSON (`user://save.json`), options graphiques/audio en direct (`user://settings.cfg`), Carte de la Vallée (`M`), Carnet (`Tab`) et passe confort visuel validée.
- **Suite prévue** : consulter [TODO.md](TODO.md), [WORLD.md](WORLD.md) et [CONTEXT.md](CONTEXT.md) pour la feuille de route des Biomes 3 à 6.

## Lancer le jeu

### Linux
```bash
godot --path /home/jerome/Documents/olbi
```

### Windows
1. Installer **Godot 4** (PowerShell / Terminal Windows) :
   ```powershell
   winget install GodotEngine.GodotEngine
   ```
   *(Fermer puis rouvrir le terminal après l'installation pour que `godot` soit reconnu.)*
2. Lancer le jeu :
   ```powershell
   cd C:\chemin\vers\olbi
   godot --path .
   ```
   *(Ou double-cliquer sur `jouer.bat`.)*

> **Premier lancement après clonage** : si Godot doit réindexer le projet sans ouvrir l'éditeur :
> ```bash
> godot --headless --import --quit --path .
> godot --path .
> ```

## Contrôles
- **Z Q S D** ou **Flèches** : se déplacer (8 directions)
- **Souris** : orienter la lanterne / torche
- **E** : entrer / sortir / examiner un indice
- **M** : ouvrir / fermer la **Carte de la Vallée**
- **Tab** : ouvrir / fermer le **Carnet** (indices & objets)
- **F1 / F2** : ajuster la densité de la grille ASCII (`Fin` / `Standard` / `Rétro`)
- **Échap** : pause & options graphiques / audio en direct
