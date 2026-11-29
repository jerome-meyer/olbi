# CONTEXT.md — Architecture, État Actuel & Conventions (OLBI)

> **Guide de reprise pour toute nouvelle session** : Lis `CONTEXT.md`, `WORLD.md` et `TODO.md` avant toute modification.
> **Point d'arrêt actuel** : **Biomes 1, 2, 3 & 4 complets et jouables** (Forêt de Givre + Tanière du renard + Le Hameau Endormi + Terrier des lapins + Chalet Silencieux + Ancien Atelier + Le Lac Miroir & Marais Gelés + Hutte des Castors + **Les Grottes de Cristal & Galerie** + **Niche des Hermines**, énigme silencieuse des 3 cristaux harmoniques `I=EMERAUDE / II=AMBRE / III=CYAN`, cinématique d'arrivée 6s, Écho près de la cascade, grille Est ouverte vers l'escalier du Bois Mort), **Fondations techniques du jeu long (6 biomes)** opérationnelles, et **Passe Confort Visuel & Repos de l'œil** respectée sur les 12 scènes (0 erreur). Dépôt Git privé : `github.com/jerome-meyer/olbi`.

## 1. Vision technique & Décisions validées (À NE PAS CASSER)
**OLBI** est un jeu d'exploration contemplatif et d'énigmes (objectif 1h30–2h, 6 biomes interconnectés) en vue 2.5D sous **Godot 4.7 (GDScript)**.
- **Moteur de rendu validé — Pure-ASCII TrueColor natif (inspiré de `winterfall.py`)** :
  - **NE PAS revenir à un shader post-process pixel-vers-ASCII** (testé et rejeté : flou/blocs gris).
  - Le jeu dessine directement une grille de caractères **Pure-ASCII** (`ord 32..126`, zéro bloc Unicode, zéro fond coloré par cellule) en TrueColor RGB sur fond uni sombre (`#050916` Nuit Polaire ou `#000000` AMOLED dehors, `#0c0704` / `#0b0705` / `#0d0805` en intérieurs) via un **atlas GPU 2× supersamplé `TextServer` en 1 draw call** + une **couche flottante sous-pixel** (`AsciiGridCanvas.gd`).
- **Règle stricte ZÉRO HUD permanent par défaut** : 100 % décor pendant l'exploration.
  - Couche `20` (temporaire, invisible par défaut) : `[E]` (`InteractPrompt`), boîte de lecture d'indice (`DialogueBox`) et pensées éphémères non bloquantes (`ThoughtOverlay`).
  - Couche `35` (`ExplorationOverlays`) : Carte de la Vallée (`M`), Carnet (`Tab`) et mini-carte `15×7` en coin **désactivée par défaut** (activable en direct dans les Options, rendue sur fond **100 % opaque**).
  - Couche `40` (`CinematicManager`) : cinématiques in-engine ASCII (lettrebox, pan caméra, sous-titres).
  - Couche `90` (`PauseOverlay`) : pause (`Échap`) et options graphiques/audio temps réel.
- **Ton validé** : mélancolie, tristesse douce, solitude et contemplation — **jamais horreur ni jumpscare**, **zéro spoil avant le Biome 6**.

## 2. Arborescence exacte du projet
```text
/home/jerome/Documents/olbi/
├── project.godot                     # Godot 4.7, Forward Mobile, VSync Mailbox, HDR 2D, InputMap ZQSD/WASD/Flèches/E/M/Tab/Échap
├── CONTEXT.md                        # Ce fichier (mémoire technique complète & état de reprise)
├── WORLD.md                          # Scénario « La Nuit de 23h42 », 3 règles anti-spoil & réseau des 6 biomes
├── TODO.md                           # Feuille de route détaillée des 6 biomes & prochaines étapes
├── README.md                         # Présentation, contrôles complets et lancement Linux/Windows
├── jouer.bat                         # Lanceur direct Windows
├── .gitignore                        # Ignore .godot/* (sauf global_script_class_cache.cfg) et *.import
├── .godot/global_script_class_cache.cfg # Conservé pour lancer `godot --path` directement sans ouvrir l'éditeur
├── assets/
│   ├── audio/ambient.ogg             # Musique de fond douce (believe_polar_express_cozy)
│   └── fonts/neo_ascii_font.tres     # SystemFont monospace (JetBrains Mono / Cascadia Mono / Consolas)
├── data/
│   └── dialogues.json                # Textes d'inspection centralisés (3 lignes max, variantes homme/femme)
├── autoload/
│   ├── GameState.gd                  # Sauvegarde JSON user://save.json, settings.cfg live, flags, inventory, visited_zones, dialogues.json, audio
│   ├── SceneManager.gd               # Transitions fondu au noir + repositionnement exact du joueur
│   ├── PauseOverlay.gd               # Menu pause + Options graphiques/audio en direct (Échap, couche 90)
│   └── ExplorationOverlays.gd        # Carte de la Vallée (M), Carnet (Tab) & Mini-carte 15×7 100% opaque optionnelle (couche 35)
├── scenes/
│   ├── MainMenu.tscn                 # [ CONTINUER ], [ NOUVELLE PARTIE ] (Homme/Femme), [ OPTIONS ], [ QUITTER ]
│   ├── IntroCutscene.tscn            # Cinématique d'intro (écran noir, texte blanc, 4 temps sans spoil)
│   ├── Player.tscn                   # CharacterBody2D + Camera2D (smoothing 9.0 + deadzone anti-tremblement 0.05..0.06)
│   ├── Forest.tscn                   # Biome 1 : Forêt de Givre (hub central, micro-cinématique réveil, passages Est -> Hamlet & Sud -> MirrorLake)
│   ├── FoxBurrow.tscn                # Intérieur Biome 1 : Tanière du renard (fox_scarf, fox_note)
│   ├── Hamlet.tscn                   # Biome 2 : Le Hameau Endormi (retour Ouest -> Forest, énigme 2 braseros -> Atelier)
│   ├── RabbitWarren.tscn             # Intérieur Biome 2 : Terrier des lapins (rabbit_watch, rabbit_ticket)
│   ├── HamletHouse.tscn              # Intérieur Biome 2 : Chalet Silencieux (hamlet_table, hamlet_diary, horloge 23:42)
│   ├── HamletWorkshop.tscn           # Intérieur Biome 2 : Ancien Atelier (workshop_plans, workshop_ledger, 1er EchoSilhouette)
│   ├── MirrorLake.tscn               # Biome 3 : Le Lac Miroir & Marais Gelés (glace sombre lisse, reflets, ponton/écho, énigme 3 braseros -> îlot -> arche Grottes)
│   ├── BeaverLodge.tscn              # Intérieur Biome 3 : Hutte des Castors (2 castors, bassin d'eau sombre, 3 galets ~ ^ o, boussole & note)
│   ├── CrystalCaves.tscn             # Biome 4 : Les Grottes de Cristal & Galerie (voûte rocheuse/stalactites, sol sombre, rails, cascade/écho, 3 cristaux harmoniques -> grille Est)
│   ├── ErmineHollow.tscn             # Intérieur Biome 4 : Niche des Hermines (source chaude, vapeur, 2 hermines, indice Ambre II, ermine_tablet & ermine_note)
│   └── ui/
│       ├── DialogueBox.tscn          # Boîte terminal (couche 20) pour lecture des indices
│       └── InteractPrompt.tscn       # Petit indicateur discret [E] (couche 20)
└── scripts/
    ├── BiomeProfiles.gd              # Profils des 6 biomes (sky_mode, palettes nuit calmes, météo, render_sky_backdrop + lune ASCII + cave_ceiling)
    ├── CinematicManager.gd           # Autoload cinématiques in-engine ASCII (couche 40, lettrebox, pan caméra, sous-titres)
    ├── puzzles/
    │   ├── ThermalTarget.gd          # Objet pris dans le givre qui fond à la chaleur de la lanterne -> flag GameState
    │   ├── CrystalRelay.gd           # Cristal harmonique interactif [E] à 3 états (CYAN / EMERAUDE / AMBRE) avec persistance GameState
    │   ├── LockablePassage.gd        # Portail conditionné par flag/inventaire avec feedback immersif sans tutoriel
    │   └── EchoSilhouette.gd         # Silhouette ASCII instable qui se dissipe en neige/poussière à l'approche
    ├── core/
    │   ├── AsciiGridCanvas.gd        # Grille Pure-ASCII TrueColor GPU 1 draw call + couche flottante sous-pixel + halo 1 cellule + Y-Sort
    │   ├── AsciiPalette.gd           # Constantes couleurs & polices UI
    │   └── WinterfallSprites.gd      # Sprites + masques + flip_x (Homme/Femme 9 lignes contrastés, renard, lapins snow/fawn, castors, hermines, hibou, chalets, silhouette)
    ├── entities/
    │   ├── Player.gd                 # Déplacement 8 dir 165 Hz, visée torche, cycle 6 frames, signal step_taken, interactions
    │   ├── Interactable.gd           # Base Area2D + projection écran du prompt [E] sur couche 20
    │   └── Portal.gd                 # Transition scène + sauvegarde position de retour
    ├── ui/
    │   ├── MainMenu.gd               # Menu principal complet (Continuer / Nouvelle Partie / Options / Quitter)
    │   ├── IntroCutscene.gd          # Cinématique d'ouverture accordée Homme/Femme -> lance Forest.tscn
    │   ├── DialogueBox.gd            # Fenêtre terminal 3-4 lignes (couche 20)
    │   ├── InteractPrompt.gd         # Badge discret [E] flottant (couche 20)
    │   └── ThoughtOverlay.gd         # Pensées intérieures éphémères sur fond sombre lisible (couche 20)
    └── world/
        ├── ForestAsciiWorld.gd       # Biome 1 (Forêt de Givre) : horizon -34, sol calme, passage Est -> Hamlet, micro-anomalie neige -35 %
        ├── FoxBurrowAsciiWorld.gd    # Intérieur Biome 1 : renard endormi, indices fox_scarf & fox_note (dialogues.json)
        ├── HamletAsciiWorld.gd       # Biome 2 (Le Hameau Endormi) : horizon +56, sol calme, 4 lapins, terrier, 3 chalets, 4 lanternes, 2 braseros givrés
        ├── RabbitWarrenAsciiWorld.gd # Intérieur Biome 2 : 2 lapins blottis, montre 23h42 (rabbit_watch) & billet 24 déc. (rabbit_ticket)
        ├── HamletHouseAsciiWorld.gd  # Intérieur Biome 2 : cheminée animée, horloge 23:42, fenêtre givrée, table tiède & carnet
        ├── HamletWorkshopAsciiWorld.gd # Intérieur Biome 2 : atelier poussiéreux, poêle, établi/plans Lac Miroir, registre Veilleur & 1er EchoSilhouette
        ├── MirrorLakeAsciiWorld.gd   # Biome 3 (Lac Miroir & Marais Gelés) : horizon 54 (~38%), glace sombre 15-20%, reflets (joueur brouillé anti-spoil), ponton/barque/écho, 3 braseros (~ -> ^ -> o), barrière & îlot -> CrystalCaves
        ├── BeaverLodgeAsciiWorld.gd  # Intérieur Biome 3 : parois bois/pierres, bassin libre de glace, 2 castors, 3 galets gravés (~ ^ o), beaver_compass & beaver_note
        ├── CrystalCavesAsciiWorld.gd # Biome 4 (Grottes de Cristal & Galerie) : cave_ceiling ~34%, sol pierre humide 15-20%, rails rouillés, gouttes/ondes/spores, wagonnet, cascade/écho, 3 CrystalRelay (I=EMERAUDE, II=AMBRE, III=CYAN) & grille Est
        ├── ErmineHollowAsciiWorld.gd # Intérieur Biome 4 : cocon rocheux chaud, source chaude + vapeur, 2 hermines (#eef4ff / queue #1b212e), indice Ambre + II, ermine_tablet & ermine_note
        └── SnowParallax.gd           # Neige ASCII animée utilisée par MainMenu.tscn
```

## 3. Détails techniques & pièges déjà résolus (IMPORTANT)
- **Performance & fluidité (`AsciiGridCanvas.gd`, `Player.gd`, `project.godot`)** :
  - `AsciiGridCanvas.gd` génère un **atlas 2× supersamplé natif** des 95 glyphes Pure-ASCII (`32..126`) depuis la `SystemFont` via `TextServer` (`_rebuild_glyph_atlas()`), puis dessine toute la grille en **1 draw call GPU** via `present()` (`~0,09 ms` CPU, HDR 2D préservé via `FORMAT_RGBAF`).
  - **Couche flottante sous-pixel** (`put_floating_char` / `put_floating_str_char` + masque d'occlusion `fg_mask` pour le Y-Sort) : le voyageur, les lapins, la silhouette et toutes les particules glissent au pixel près sans saut de cellule ni scintillement.
  - **Interpolation 165 Hz & anti-tremblement** dans `Player.gd` (`visual_position` interpolé via `Engine.get_physics_interpolation_fraction()`, `Camera2D` `smoothing_speed = 9.0` + deadzone `drag_*_margin = 0.05..0.06`, `move_speed = 185`, `acceleration = 2400`, `friction = 2200`) + moteur `Forward Mobile` + `vsync_mode = 3` (Mailbox).
- **Confort visuel & lisibilité (passe repos de l'œil validée)** :
  - **Horizon bas (`36–40 %` de ciel)** : `HORIZON_WORLD_Y` recalé (`-34` Forêt / `cam.limit_top=-310..440`, `+56` Hameau / `cam.limit_top=-240..520`) avec ciel nocturne calme, étoiles fines, lune Pure-ASCII (`.-. / (   ) / '-'`) placée au-dessus des cimes, aurore discrète et silhouettes de sapins / toits de chalets nettes.
  - **Sol enneigé calme (zéro effet static / neige TV)** : densité réduite à **~20–26 % max** (74–80 % d'espaces vides), uniquement des glyphes doux (`.`, `,`, et rares `-`/`~` sur de longues courbes de congères ancrées en coordonnées monde `int(wx), int(wy)`), bande de sentier dégagée (~12 %), tons bleu-gris nuit doux (`#1e2d47` → `#3b5278`, sentier `#24344f`) qui ne se teintent en ambre/or **que** dans les halos lumineux, **sans jamais générer de nouveaux caractères dans les halos**.
  - **Séparation figure / fond** : `AsciiGridCanvas.emit_floating_sprite_halo()` ménage une **marge propre de 1 cellule vide** autour du voyageur (respectant `fg_mask` Y-Sort) dans les 5 scènes jouables ; intérieur nettoyé sur lapins, renard, chalets et objets ; palettes Homme/Femme contrastées ; sapins vert-bleu nuit apaisants avec neige uniquement sur les bordures hautes des étages ; flocons ralentis et réduits de ~30 % (`125` en mode Normale).
  - **Mini-carte discrète 100 % opaque** : lorsque activée dans les Options, elle utilise un fond `#050916` (ou `#000000` en mode AMOLED) à opacité `1.0` et un intérieur vide (`|             |`) sans aucune transparence parasite.
- **Caches précalculés & Copy-On-Write GDScript** :
  - Sol neigeux (`_rebuild_ground_cache()`) et sapins (`_build_tree_cache()`) sont précalculés au `_ready()`.
  - Toujours écrire directement dans `_canvas.chars[i]` et `_canvas.fg[i]` (ne jamais muter une copie locale d'un `Packed*Array`).
- **Proportions & bornes actuelles** :
  - Voyageurs : 2 modèles réalistes **Homme / Femme** (`9 lignes × 13 cols`, idle + 6 frames + miroir `flip_x`) dans `WinterfallSprites.gd`.
  - **Forêt de Givre** : `PLAYABLE_MIN = (-920, 8)`, `PLAYABLE_MAX = (920, 390)`, `DEFAULT_SPAWN = (0, 200)`, `BURROW_WORLD_POS = (360, 24)`, passage Est `y ∈ [82, 258]`, passage Sud `x ∈ [-105, 105]`.
  - **Le Hameau Endormi** : `PLAYABLE_MIN = (-1860, 96)`, `PLAYABLE_MAX = (1860, 440)`, `DEFAULT_SPAWN = (-1740, 220)`, `WARREN_WORLD_POS = (-780, 118)`, 3 chalets en `y = 104..122` (chalet central `x = 840` visitable, chalet Est `x = 1440` = Ancien Atelier déverrouillé par 2 braseros givrés à `x = 380` et `x = 1305`).
  - **Le Lac Miroir & Marais Gelés** : `PLAYABLE_MIN = (-2100, 92)`, `PLAYABLE_MAX = (2100, 440)`, `DEFAULT_SPAWN = (-1835, 148)` (arrivée Ouest + panneau d'orientation), `HORIZON_WORLD_Y = 54`, retour Nord-Ouest `x ∈ [-1940, -1730]`, ponton Ouest `x ∈ [-1920, -1345]` (`lake_pier_note`, `EchoSilhouette`, poteau `~ = 1`, barque), `LODGE_WORLD_POS = (-40, 122)` (indice `^ = 2` devant le bassin), 3 braseros `( ~ )`/`( ^ )`/`( o )` (`x = -1210, 290, 860`), plaque de fer & barrière de givre `x = 1040`, îlot central `x = 1590` (`islet_stele` + portail arche souterraine -> `CrystalCaves.tscn`).
  - **Les Grottes de Cristal & Galerie** : `PLAYABLE_MIN = (-2040, 114)`, `PLAYABLE_MAX = (2040, 420)`, `DEFAULT_SPAWN = (-1815, 255)`, `HORIZON_WORLD_Y = 30` (voûte rocheuse/stalactites ~34 %), escalier Ouest (`x = -1930` -> retour exact sur l'îlot de `MirrorLake`), wagonnet déraillé (`x = -1430`, `cave_cart_note`), indice silencieux Émeraude `I` (`x = -1285`), cascade (`x = -185`), indice silencieux Cyan `III` (`x = -36`), `EchoSilhouette` (`x = -108`, `seen_cave_echo`), alcôve tiède `ERMINE_ALCOVE_POS = (360, 134)` (-> `ErmineHollow.tscn` avec indice silencieux Ambre `II`), 3 `CrystalRelay` (`x = -880, 640, 1180`, solution `EMERAUDE / AMBRE / CYAN`, persistance `cave_crystal_0..2` + `cave_crystals_solved`), stèle (`x = 1535`, `cave_gate_stele`), grille Est (`x = 1715`) & escalier Nord (`x = 1920`) prêt pour Biome 5.
- **Compatibilité Windows & partage** :
  - Polices Windows en fallback (`Cascadia Mono`, `Consolas`, `Courier New`), chargement tolérant de `ambient.ogg`, et `.godot/global_script_class_cache.cfg` conservé dans le dépôt.
- **Glow (`WorldEnvironment`)** : `BG_CANVAS`, `hdr_2d = true`, seuil `glow_hdr_threshold = 1.02` piloté dynamiquement par `GameState.glow_mode` (`off` / `subtle` / `intense`).

## 4. Flux de jeu actuel & Prochaine étape à la reprise
- **Jouable dès maintenant** :
  `MainMenu.tscn` → `IntroCutscene.tscn` → `Forest.tscn` (micro-cinématique de réveil 5s ⇄ `FoxBurrow.tscn`) ⇄ *(passage Est)* `Hamlet.tscn` (⇄ `RabbitWarren.tscn`, `HamletHouse.tscn` & énigme 2 braseros → `HamletWorkshop.tscn`) et ⇄ *(passage Sud)* `MirrorLake.tscn` (cinématique d'arrivée 6s avec hibou, ponton/barque/Écho + `lake_pier_note`, ⇄ `BeaverLodge.tscn` [`beaver_compass`, `beaver_note`, 3 galets `~ ^ o`], énigme silencieuse des 3 braseros → barrière brisée → îlot central [`islet_stele`]) ⇄ *(arche souterraine)* `CrystalCaves.tscn` (cinématique d'arrivée 6s, wagonnet `cave_cart_note`, cascade & Écho `seen_cave_echo`, ⇄ `ErmineHollow.tscn` [2 hermines, source chaude, indice Ambre `II`, `ermine_tablet`, `ermine_note`], énigme des 3 cristaux harmoniques `I=EMERAUDE / II=AMBRE / III=CYAN` → grille Est ouverte → escalier Nord prêt pour Biome 5).
- **Prochaines étapes recommandées à la reprise** (voir `TODO.md`) :
  1. Ouvrir le passage Nord-Ouest (`Forest.tscn` & escalier Nord de `CrystalCaves.tscn`) et construire le **Biome 5 : Le Bois Mort & Vieux Clocher** (`DeadWoods.tscn` + `BirdSanctuary.tscn`, énigme du clocher `bell_tower_solved`).
  2. Construire le **Biome 6 : L'Ascension & La Gare du Col** (`ColStation.tscn`, bassin d'eau claire, révélation finale & 2 fins).

## 5. Commandes de test & Workflow Git
- Lancer le jeu : `godot --path /home/jerome/Documents/olbi`
- Réindexer & valider sans fenêtre :
  `godot --headless --import --quit --path /home/jerome/Documents/olbi`
  `godot --headless --quit-after 15 --path /home/jerome/Documents/olbi res://scenes/Forest.tscn`
- Dépôt Git privé : `https://github.com/jerome-meyer/olbi` (branche principale `main` + branches thématiques fusionnées en `--no-ff`).
