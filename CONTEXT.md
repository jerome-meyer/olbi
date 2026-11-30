# CONTEXT.md — Architecture, État Actuel & Conventions (OLBI)

> **Guide de reprise pour toute nouvelle session** : Lis `CONTEXT.md`, `WORLD.md` et `TODO.md` avant toute modification.
> **Point d'arrêt actuel** : **`v1.1` complète, corrigée après playtest et installée localement** — Les 6 biomes complets d'OLBI + la séquence de transition Viaduc / Renard Guide / Wagon de voyageurs + le **mini-film narratif de fin en 6 actes** (`EndingFilm.tscn`, Pure-ASCII temps réel ~65s, 2 dénouements H/F), le **Journal Intime complet (6 pages H/F)** et le menu **`SOUVENIRS`** sont jouables de bout en bout, avec **Passe Confort Visuel & Repos de l'œil** respectée sur les **20 scènes (0 erreur, 850 assertions PASS)**. Dépôt Git privé : `github.com/jerome-meyer/olbi`.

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
├── project.godot                     # Godot 4.7, Forward Mobile, VSync Mailbox, HDR 2D, InputMap Clavier (ZQSD/Flèches) + Manette Xbox/SDL (stick, D-Pad, A/B/X/Y/View/Start)
├── CONTEXT.md                        # Ce fichier (mémoire technique complète & état de reprise)
├── WORLD.md                          # Scénario « La Nuit de 23h42 », 3 règles anti-spoil & réseau des 6 biomes
├── TODO.md                           # Feuille de route détaillée des 6 biomes & prochaines étapes
├── README.md                         # Présentation, contrôles complets et lancement Linux/Windows
├── jouer.bat                         # Lanceur direct Windows
├── .gitignore                        # Ignore .godot/* (sauf global_script_class_cache.cfg) et *.import
├── .godot/global_script_class_cache.cfg # Conservé pour lancer `godot --path` directement sans ouvrir l'éditeur
├── assets/
│   ├── audio/ambient.ogg             # Musique de fond douce 15 min (conservée intacte, lecture continue sur bus Music)
│   ├── audio/sfx/*.wav               # 30 bruitages courts & normalisés (pas par surface, énigmes, échos, UI, horloge, jappement renard & aiguillage) générés via tools/generate_sfx.py
│   ├── branding/olbi_logo.jpeg       # Logo officiel source (exclu du .pck final, utilisé pour générer les icônes)
│   ├── icons/                        # olbi_256.png, olbi_512.png, olbi.ico (6 tailles 16..256 px)
│   └── fonts/neo_ascii_font.tres     # SystemFont monospace (JetBrains Mono / Cascadia Mono / Consolas)
├── default_bus_layout.tres           # 3 bus audio : Master, Music (+ LowPass cocon intérieurs), SFX (+ Reverb CrystalCaves & BellTowerSanctuary)
├── export_presets.cfg                # Presets Godot 4 Release autonome (embed_pck=true) : Linux x86_64 & Windows Desktop x86_64
├── packaging/
│   ├── linux/                        # installer_template.sh (kdialog/zenity/CLI, sans sudo) & build_linux_installer.sh
│   └── windows/olbi.nsi              # Installateur Windows 64-bit NSIS MUI2 français (RequestExecutionLevel user)
├── tools/
│   ├── generate_sfx.py               # Générateur Python stdlib des 28 SFX WAV dans assets/audio/sfx/
│   ├── prepare_icons.py              # Génère assets/icons/olbi.{ico,_256.png,_512.png} (recadrage carré centré)
│   └── build_installers.sh           # Build unifié --linux / --windows / --all [--version 1.1] -> dist/OLBI-v<ver>-*
├── data/
│   └── dialogues.json                # Textes d'inspection centralisés (3 lignes max, variantes H/F) + Journal Intime complet (complete_diary, 6 pages H/F)
├── autoload/
│   ├── GameState.gd                  # Sauvegarde JSON user://save.json (incl. unlocked_endings & last_ending_type), settings.cfg live, flags, dialogues.json, lecteur Music continu
│   ├── AudioManager.gd               # Pool SFX (8 lecteurs bus SFX), chargement WAV Windows-safe, pas par surface, réverb/cocon par zone & ducking cinématique
│   ├── InputHelper.gd                # Détection live clavier/manette (anti-drift 0.25), prompts dynamiques [E]<->[A], anti-répétition stick menu & micro-vibrations
│   ├── SceneManager.gd               # Transitions fondu au noir + repositionnement exact du joueur
│   ├── PauseOverlay.gd               # Menu pause + Options graphiques/audio/vibrations en direct (Échap / Start, couche 90)
│   └── ExplorationOverlays.gd        # Carte de la Vallée (M / Y / View), Carnet (Tab / X, défilement stick, bascule LB/RB) & Mini-carte 15×7 100% opaque optionnelle (couche 35)
├── scenes/
│   ├── MainMenu.tscn                 # [ CONTINUER ], [ NOUVELLE PARTIE ] (Homme/Femme), [ SOUVENIRS ] (dès 1 fin débloquée), [ OPTIONS ], [ QUITTER ]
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
│   ├── CrystalCaves.tscn             # Biome 4 : Les Grottes de Cristal & Galerie (voûte rocheuse/stalactites, sol sombre, rails, cascade/écho, 3 cristaux harmoniques -> grille Est -> DeadWoods)
│   ├── ErmineHollow.tscn             # Intérieur Biome 4 : Niche des Hermines (source chaude, vapeur, 2 hermines, indice Ambre II, ermine_tablet & ermine_note)
│   ├── DeadWoods.tscn                # Biome 5 : Le Bois Mort & Vieux Clocher (ciel violet/ardoise 38%, bouleaux nus, scierie/écho, Vieux Clocher, 3 carillons -> Pont Suspendu -> ViaductApproach)
│   ├── BellTowerSanctuary.tscn       # Intérieur Biome 5 : Sanctuaire des Oiseaux (charpente, panorama Col, harfang + 2 oiseaux d'hiver, poutre Grande->Petite->Moyenne, pages & cahier)
│   ├── ViaductApproach.tscn          # Transition 5b : Approche du Viaduc & Voie de Triage (Renard Guide avec empreintes ambre + jappements, aiguillage gelé ThermalTarget, wagon de triage -> TrainCarInterior, signal Est -> SummitStation)
│   ├── TrainCarInterior.tscn         # Intérieur 5b : Wagon de Voyageurs vide à 23h42 (couloir, banquettes, fenêtres givrées, porte-bagages, lampe vacillante, bagages, billets 06h15, feuille de service chef de train, Écho & souvenir H/F)
│   ├── SummitStation.tscn            # Biome 6 : L'Ascension & La Gare du Col (blizzard maîtrisé -50% torche, gare/horloge 23:42/wagon, bassin reflet net, socle, révélation & 2 fins -> EndingFilm)
│   ├── StationWaitingRoom.tscn       # Intérieur Biome 6 : Salle d'Attente (guichet fermé, valises, tableau 06:15, horloge 23:42, dernier Écho, station_last_note H/F)
│   ├── EndingFilm.tscn               # Mini-film narratif de fin en 6 actes Pure-ASCII TrueColor temps réel (~65s, lettrebox, sous-titres H/F, Fin I Aube / Fin II Nuit, skip discret)
│   ├── EndingCredits.tscn            # Générique de fin Pure-ASCII (FIN I / FIN II, [R]/[Y] Revoir le film, [J]/[X] Journal Intime complet, retour MainMenu sans écraser la sauvegarde)
│   └── ui/
│       ├── DialogueBox.tscn          # Boîte terminal (couche 20) pour lecture des indices
│       └── InteractPrompt.tscn       # Petit indicateur discret [E] (couche 20)
└── scripts/
    ├── BiomeProfiles.gd              # Profils des 6 biomes (sky_mode, palettes nuit calmes, météo, render_sky_backdrop + lune voilée + cave_ceiling)
    ├── CinematicManager.gd           # Autoload cinématiques in-engine ASCII (couche 40, lettrebox, pan caméra, sous-titres)
    ├── EndingFilmController.gd       # Contrôleur du mini-film de fin en 6 actes (AsciiGridCanvas, fondus 0.8s, 2 fins, accords H/F, skip maintien [Entrée]/[A]/[Échap]/[B])
    ├── puzzles/
    │   ├── ThermalTarget.gd          # Objet pris dans le givre qui fond à la chaleur de la lanterne -> flag GameState
    │   ├── CrystalRelay.gd           # Cristal harmonique interactif [E] à 3 états (CYAN / EMERAUDE / AMBRE) avec persistance GameState
    │   ├── ResonanceChime.gd         # Carillon/cloche en bronze suspendue [E] (small / medium / large) avec ondes concentriques Pure-ASCII
    │   ├── LockablePassage.gd        # Portail conditionné par flag/inventaire avec feedback immersif sans tutoriel
    │   └── EchoSilhouette.gd         # Silhouette ASCII instable qui se dissipe en neige/poussière à l'approche
    ├── core/
    │   ├── AsciiGridCanvas.gd        # Grille Pure-ASCII TrueColor GPU 1 draw call + couche flottante sous-pixel + halo 1 cellule + Y-Sort
    │   ├── AsciiPalette.gd           # Constantes couleurs & polices UI
    │   └── WinterfallSprites.gd      # Sprites + masques + flip_x (Homme/Femme 9 lignes contrastés, renard, lapins, castors, hermines, harfang, oiseaux d'hiver, hibou vol, chalets, silhouette)
    ├── entities/
    │   ├── Player.gd                 # Déplacement 8 dir 165 Hz, visée torche, cycle 6 frames, signal step_taken, interactions
    │   ├── Interactable.gd           # Base Area2D + projection écran du prompt [E] sur couche 20
    │   └── Portal.gd                 # Transition scène + sauvegarde position de retour
    ├── ui/
    │   ├── MainMenu.gd               # Menu principal complet (Continuer / Nouvelle Partie / Souvenirs / Options / Quitter)
    │   ├── IntroCutscene.gd          # Cinématique d'ouverture accordée Homme/Femme -> lance Forest.tscn
    │   ├── EndingCredits.gd          # Générique de fin Pure-ASCII (FIN I / FIN II, [R]/[Y] film, [J]/[X] Journal Intime, retour MainMenu)
    │   ├── CompleteDiaryOverlay.gd   # Overlay terminal Pure-ASCII navigable page par page (6 pages H/F) partagé entre EndingCredits et SOUVENIRS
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
        ├── CrystalCavesAsciiWorld.gd # Biome 4 (Grottes de Cristal & Galerie) : cave_ceiling ~34%, sol pierre humide 15-20%, rails rouillés, gouttes/ondes/spores, wagonnet, cascade/écho, 3 CrystalRelay (I=EMERAUDE, II=AMBRE, III=CYAN) & grille Est -> DeadWoods
        ├── ErmineHollowAsciiWorld.gd # Intérieur Biome 4 : cocon rocheux chaud, source chaude + vapeur, 2 hermines (#eef4ff / queue #1b212e), indice Ambre + II, ermine_tablet & ermine_note
        ├── DeadWoodsAsciiWorld.gd    # Biome 5 (Bois Mort & Vieux Clocher) : ciel violet/ardoise 38%, lune voilée, bouleaux nus, neige oblique (-35% torche), scierie gelée & Écho, Vieux Clocher, 3 ResonanceChime (Grande->Petite->Moyenne) & Pont Suspendu -> SummitStation
        ├── BellTowerSanctuaryAsciiWorld.gd # Intérieur Biome 5 : charpente boisée, panorama cimes du Col, harfang + 2 oiseaux d'hiver, poutre gravée Grande->Petite->Moyenne, sanctuary_nest_pages & sanctuary_bellkeeper_note
        ├── ViaductApproachAsciiWorld.gd # Transition 5b (Viaduc & Voie de Triage) : Renard Guide (bonds, attente, jappement sfx_fox_yap, empreintes ambre temporaires, fox_guide_completed), aiguillage gelé (ThermalTarget viaduct_switch_thawed), wagon de triage & passage Est -> SummitStation
        ├── TrainCarInteriorAsciiWorld.gd # Intérieur 5b (Wagon de Voyageurs, 23h42) : totalement vide de voyageurs, couloir/banquettes/fenêtres givrées/porte-bagages/lampe vacillante, train_luggage, train_tickets, train_conductor_log, train_window_memory H/F & TrainCarEcho
        ├── SummitStationAsciiWorld.gd # Biome 6 (L'Ascension & La Gare du Col) : pics alpins, blizzard (-50% torche), rails droits, gare/horloge 23:42/wagon, bassin reflet net, socle, cinématique révélation & 2 fins (Aube / Nuit 23:42)
        ├── StationWaitingRoomAsciiWorld.gd # Intérieur Biome 6 : bancs, guichet fermé, valises, poêle, tableau 06:15, horloge 23:42, dernier Écho & station_last_note H/F
        └── SnowParallax.gd           # Neige ASCII animée utilisée par MainMenu.tscn et EndingCredits.tscn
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
  - **Forêt de Givre** : `PLAYABLE_MIN = (-920, 8)`, `PLAYABLE_MAX = (920, 390)`, `DEFAULT_SPAWN = (0, 200)`, `FIRST_PEBBLE_POS = (86, 218)` (Easter egg discret `first_pebble_gag` + `DialogueBox`), `BURROW_WORLD_POS = (360, 24)`, passage Est `y ∈ [82, 258]`, passage Sud `x ∈ [-105, 105]` verrouillé par congères/branches givrées (`forest_south_locked`) jusqu'à `hamlet_workshop_unlocked` (rétro-compatible `has_visited_zone("mirror_lake")`).
  - **Le Hameau Endormi** : `PLAYABLE_MIN = (-1860, 96)`, `PLAYABLE_MAX = (1860, 440)`, `DEFAULT_SPAWN = (-1740, 220)`, `WARREN_WORLD_POS = (-780, 118)`, 3 chalets en `y = 104..122` (chalet Ouest `x = 220` condamné `hamlet_boarded_house`, chalet central `x = 840` visitable, chalet Est `x = 1440` = Ancien Atelier déverrouillé par 2 braseros givrés à `x = 380` et `x = 1305`, `heat_radius = 70 px`).
  - **Le Lac Miroir & Marais Gelés** : `PLAYABLE_MIN = (-2100, 92)`, `PLAYABLE_MAX = (2100, 440)`, `DEFAULT_SPAWN = (-1835, 148)` (arrivée Ouest + panneau d'orientation), `HORIZON_WORLD_Y = 54`, retour Nord-Ouest `x ∈ [-1940, -1730]`, ponton Ouest `x ∈ [-1920, -1345]` (`lake_pier_note`, `EchoSilhouette`, poteau `~ = 1`, barque), `LODGE_WORLD_POS = (-40, 122)` (indice `^ = 2` devant le bassin), 3 braseros `( ~ )`/`( ^ )`/`( o )` (`x = -1210, 290, 860`, `heat_radius = 76 px`), plaque de fer & barrière de givre `x = 1040`, îlot central `x = 1590` (`islet_stele` + portail arche souterraine -> `CrystalCaves.tscn`).
  - **Les Grottes de Cristal & Galerie** : `PLAYABLE_MIN = (-2040, 114)`, `PLAYABLE_MAX = (2040, 420)`, `DEFAULT_SPAWN = (-1815, 255)`, `HORIZON_WORLD_Y = 30` (voûte rocheuse/stalactites ~34 %), escalier Ouest (`x = -1930` -> retour exact sur l'îlot de `MirrorLake`), wagonnet déraillé (`x = -1430`, `cave_cart_note`), indice silencieux Émeraude `I` (`x = -1285`), cascade (`x = -185`), indice silencieux Cyan `III` (`x = -36`), `EchoSilhouette` (`x = -108`, `seen_cave_echo`), alcôve tiède `ERMINE_ALCOVE_POS = (360, 134)` (-> `ErmineHollow.tscn` avec indice silencieux Ambre `II`), 3 `CrystalRelay` (`x = -880, 640, 1180`, solution `EMERAUDE / AMBRE / CYAN`, persistance `cave_crystal_0..2` + `cave_crystals_solved`), stèle (`x = 1535`, `cave_gate_stele`), grille Est (`x = 1715`) & portail escalier Est (`x = 1920` -> `DeadWoods.tscn`).
  - **Le Bois Mort & Vieux Clocher** : `PLAYABLE_MIN = (-2040, 108)`, `PLAYABLE_MAX = (2040, 430)`, `DEFAULT_SPAWN = (-1820, 240)`, `HORIZON_WORLD_Y = 54` (~38 % ciel violet/ardoise + lune voilée), escalier Ouest (`x = -1935` -> retour exact dans `CrystalCaves`), scierie gelée (`x = -720`, `sawmill_note`, `EchoSilhouette` `seen_sawmill_echo`, panneau d'indice aux 3 silhouettes de cloches `x = -490`), Vieux Clocher (`x = 520`, socle extérieur aux 3 encoches `Grande->Petite->Moyenne`, indicateur discret à points neutres blanc/givre au-dessus du clocher avec reset 0.6s sur erreur / 45s d'inactivité + bruit sourd/grave -> `BellTowerSanctuary.tscn` avec poutre `Grande->Petite->Moyenne`, harfang + 2 oiseaux, `sanctuary_nest_pages` & `sanctuary_bellkeeper_note`), 3 `ResonanceChime` très différenciés en taille (`Petite 3×2 x = -1460`, `Grande 11×6 x = -270`, `Moyenne 5×4 x = 790`, solution `Grande -> Petite -> Moyenne` -> `dead_woods_chimes_solved`), panneau (`x = 1515`, `bridge_sign`), Pont Suspendu Est (`x = 1695`, portail `x = 1915` -> `SummitStation.tscn`).
  - **Approche du Viaduc & Voie de Triage (`ViaductApproach.tscn` + `TrainCarInterior.tscn`)** : `PLAYABLE_MIN = (-2120, 114)`, `PLAYABLE_MAX = (2060, 430)`, `DEFAULT_SPAWN = (-1940, 255)`, retour Ouest (`x = -2060` -> `DeadWoods.tscn`), Renard Guide (5 repères `-1680..-480..+665` -> repos `FOX_REST_POS = (612, 206)`, flag `fox_guide_completed`, empreintes ambre temporaires 8.5s, `sfx_fox_yap`, `fox_guide_observe`), aiguillage gelé `SWITCH_POS = (785, 262)` (`ThermalTarget` `viaduct_switch_thawed`, `sfx_switch_clank`), wagon stationné `TRAIN_CAR_POS = (1240, 198)` -> `TrainCarInterior.tscn` (vide à 23h42 : `train_luggage`, `train_tickets`, `train_conductor_log`, `train_window_memory` H/F, `seen_train_car_echo`), passage Est `x = 1940` -> `SummitStation.tscn` (rétro-compatible sauvegardes v1.0 déjà arrivées au Col).
  - **L'Ascension & La Gare du Col** : `PLAYABLE_MIN = (-2360, 114)`, `PLAYABLE_MAX = (2260, 430)`, `DEFAULT_SPAWN = (-2160, 260)`, `HORIZON_WORLD_Y = 54` (~38 % ciel bleu-ardoise + pics alpins), retour Ouest (`x = -2280` -> `ViaductApproach.tscn`), plaque d'altitude (`x = -1550`, `summit_sign`), Gare du Col (`x = -80`, grande horloge `23:42` -> `StationWaitingRoom.tscn` [`station_board`, `station_last_note` H/F, `seen_station_echo`]), wagon figé (`x = 230`), Terrasse du Socle (`x >= 1340`), bassin d'eau calme à reflet net (`x = 1590`) & socle (`x = 1795`, sauvegarde `PEDESTAL_SAVE_POS = (1660, 268)`), cinématique de révélation (`seen_summit_revelation`), choix terminal & **2 fins** (`ending_dawn_seen` / `ending_eternal_night_seen`) -> `EndingFilm.tscn` -> `EndingCredits.tscn`.
- **Compatibilité Windows, exports `.pck` & partage** :
  - Polices Windows en fallback (`Cascadia Mono`, `Consolas`, `Courier New`), et `.godot/global_script_class_cache.cfg` conservé dans le dépôt.
  - **Piège `.pck` exporté (résolu)** : dans un binaire Godot 4 exporté, les ressources importées (`ambient.ogg`, `.wav`) existent via `ResourceLoader.exists()` (et non `FileAccess.file_exists()`). `GameState.gd` et `AudioManager.gd` vérifient donc systématiquement `ResourceLoader.exists()` en priorité avant tout repli `FileAccess`.
  - **NSIS 64-bit sur Fedora (`mingw64-nsis`)** : `tools/build_installers.sh` gère automatiquement l'initialisation `NSISDIR` lorsque `zlib-x86-unicode` est absent pour compiler un véritable installateur natif `amd64-unicode`.
- **Glow (`WorldEnvironment`)** : `BG_CANVAS`, `hdr_2d = true`, seuil `glow_hdr_threshold = 1.02` piloté dynamiquement par `GameState.glow_mode` (`off` / `subtle` / `intense`).

## 4. Flux de jeu actuel & État v1.1
- **Jeu complet `v1.1` jouable et distribuable (6 biomes, Viaduc + Renard Guide + Wagon, 2 fins + mini-film 6 actes, Journal Intime complet, SOUVENIRS, manette, audio/SFX, installateurs Linux & Windows)** :
  `MainMenu.tscn` (+ `SOUVENIRS` dès 1 fin débloquée) → `IntroCutscene.tscn` → `Forest.tscn` (⇄ `FoxBurrow.tscn`) ⇄ `Hamlet.tscn` (⇄ `RabbitWarren.tscn`, `HamletHouse.tscn`, `HamletWorkshop.tscn`) et ⇄ `MirrorLake.tscn` (⇄ `BeaverLodge.tscn`) ⇄ `CrystalCaves.tscn` (⇄ `ErmineHollow.tscn`) ⇄ `DeadWoods.tscn` (⇄ `BellTowerSanctuary.tscn`) ⇄ `ViaductApproach.tscn` (Renard Guide, aiguillage gelé, ⇄ `TrainCarInterior.tscn`) ⇄ `SummitStation.tscn` (⇄ `StationWaitingRoom.tscn`, révélation devant le bassin d'eau claire, choix final au socle : **Fin I — L'Aube du 24 Décembre** ou **Fin II — La Nuit de 23h42**) → **`EndingFilm.tscn`** (mini-film narratif 6 actes ~65s) → `EndingCredits.tscn` (`[R]/[Y]` film, `[J]/[X]` Journal Intime) → `MainMenu.tscn` (`[ CONTINUER ]` ramène devant le socle pour découvrir l'autre fin).
- **Installateurs locaux (`dist/`, non trackés Git)** : `./tools/build_installers.sh --all --version 1.1` génère `dist/OLBI-v1.1-Linux-Installer.sh` et `dist/OLBI-v1.1-Windows-Setup.exe` (PE32+ x86-64).

## 5. Commandes de test & Workflow Git
- Lancer le jeu : `godot --path /home/jerome/Documents/olbi`
- Construire les 2 installateurs `v1.1` : `./tools/build_installers.sh --all --version 1.1`
- Réindexer & valider sans fenêtre :
  `godot --headless --import --quit --path /home/jerome/Documents/olbi`
  `godot --headless --path /home/jerome/Documents/olbi res://tests/full_playthrough_test.tscn` (suite end-to-end complète : 20 scènes, 32 spawns aller-retour, 4 énigmes + Renard Guide + aiguillage gelé & wagon de voyageurs, verrou Sud Forêt -> Lac jusqu'au Hameau, interactions `first_pebble_gag` & `hamlet_boarded_house`, sauvegardes/rechargements & rétro-compatibilité v1.0, 2 genres, Carte, Carnet, presets graphiques, 2 fins, **mini-film 6 actes × 2 fins × 2 genres**, **Journal Intime complet 6 pages H/F**, **menu SOUVENIRS**, support manette & intégrité audio/30 SFX — 850 assertions)
- Dépôt Git privé : `https://github.com/jerome-meyer/olbi` (branche principale `main` + branches thématiques fusionnées en `--no-ff`).
