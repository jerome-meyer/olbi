# TODO.md — Feuille de route du projet OLBI (Jeu long 1h30–2h · 6 Biomes)

> **État au point d'arrêt actuel** : **Les 6 biomes complets d'OLBI + la séquence v1.1 Renard Guide & Wagon de Voyageurs sont jouables de bout en bout** (9 intérieurs, 26 indices narratifs, 4 énigmes majeures + aiguillage gelé, 5 cinématiques in-engine dont la révélation devant le bassin d'eau claire, 6 `EchoSilhouette`, **2 fins jouables** + générique Pure-ASCII `EndingCredits.tscn`), **Passe Confort Visuel & Repos de l'œil respectée** (0 erreur sur les 19 scènes, 713 assertions PASS).
> **Prochaine étape possible** : polish final, équilibrage audio/rythme éventuel et export du package Windows (`olbi-windows.zip`) après validation en jeu.

## Fondations Techniques du Jeu Long — TERMINÉ
- [x] Architecture narrative complète en **6 biomes interconnectés** documentée dans `WORLD.md` (progression lente « La Nuit de 23h42 », 3 règles anti-spoil, 2 fins)
- [x] Moteur Pure-ASCII TrueColor GPU 1 draw call (atlas 2× supersamplé `TextServer`, couche flottante sous-pixel, interpolation 165 Hz, `Forward Mobile` + `VSync Mailbox`)
- [x] 2 personnages humains réalistes et distincts **Homme / Femme** (9 lignes × 13 cols, idle + 6 frames + miroir `flip_x`) + faune (`renard`, `lapins snow/fawn`) & chalets alpins
- [x] Système `BiomeProfile` (`scripts/BiomeProfiles.gd`) : 6 profils complets prêts à l'emploi (`sky_mode`, `palette`, `weather`, rendu ciel/lune/aurore/blizzard/voûte rocheuse/brume réutilisable)
- [x] `GameState.gd` étendu : `flags`, `inventory`, `visited_zones`, `clues_found`, sauvegarde/chargement JSON automatique (`user://save.json`), dialogues JSON centralisés (`data/dialogues.json`)
- [x] Options graphiques & audio en direct (`user://settings.cfg`) via `PauseOverlay.gd` (`Échap`) et `MainMenu.gd` : Densité ASCII (`Fin` / `Standard` / `Rétro`), Fond (`Nuit Polaire` / `AMOLED #000000`), Glow (`Désactivé` / `Subtil` / `Intense`), Densité météo (`Faible` / `Normale` / `Dense`), Mini-carte en coin (`Désactivée` / `Discrète`), Volumes Musique & Ambiance
- [x] Menu principal étendu (`MainMenu.gd`) : `[ CONTINUER ]` (si sauvegarde présente), `[ NOUVELLE PARTIE ]` (Homme/Femme), `[ OPTIONS ]`, `[ QUITTER ]`
- [x] Carte ASCII plein écran (`M`), Carnet minimaliste (`Tab`, notes + objets, zéro marqueur de quête) et Mini-carte discrète `15×7` (`autoload/ExplorationOverlays.gd`)
- [x] Moteur de cinématiques in-engine (`scripts/CinematicManager.gd`, bandes lettrebox, pan caméra, sous-titres calmes) + micro-cinématique d'intro (5s) au réveil dans la Forêt
- [x] Composants d'énigmes environnementales sans texte d'aide (`scripts/puzzles/ThermalTarget.gd`, `LockablePassage.gd`, `EchoSilhouette.gd`)

## Passe Confort Visuel, Lisibilité & Repos de l'Œil — TERMINÉ
- [x] Rétablir la respiration du ciel (`horizon_y` à **36–40 %** de l'écran dans `Forest` et `Hamlet`) + lune Pure-ASCII au-dessus des cimes, étoiles fines et aurore adoucie
- [x] Calmer radicalement le sol enneigé : densité **20–26 % max**, glyphes doux (`.`, `,`, rares `-`/`~` en longues congères ancrées en `(int(wx), int(wy))`), sentier dégagé (~12 %), tons bleu-gris nuit (`#1e2d47` → `#3b5278`)
- [x] Supprimer tout clignotement dans les halos lumineux : zéro génération dynamique de caractères dans les halos (teinte chaude uniquement sur les glyphes existants)
- [x] Séparation figure / fond : marge propre de **1 cellule vide** autour du joueur (`AsciiGridCanvas.emit_floating_sprite_halo`) dans les 5 scènes jouables, intérieur nettoyé des lapins/renard/chalets, contraste Homme/Femme rehaussé, sapins vert-bleu nuit apaisants
- [x] Anti-tremblement & calme : deadzone caméra (`Player.tscn`), flocons ralentis et réduits de ~30 % (`125` en mode Normale), mini-carte **100 % opaque** (`#050916` / `#000000`) à intérieur vide (`|             |`), fond `ThoughtOverlay` renforcé

## Biome 1 — Forêt de Givre (Hub central) — TERMINÉ (extensions passages à relier)
- [x] Forêt aérée, horizon bas 37 %, sol calme, lanterne vacillante, grande tanière extérieure, silhouette sombre rare, neige 3 couches flottante (~35 % ralentissement autour de la flamme), micro-cinématique de réveil
- [x] Intérieur : Tanière du renard (`FoxBurrow.tscn`) + indices `fox_scarf` et `fox_note`
- [x] Passage Est ouvert vers Biome 2 (`Hamlet.tscn`) et passage Sud ouvert vers Biome 3 (`MirrorLake.tscn`)
- [ ] Ouvrir le passage Nord-Ouest vers Biome 5 (`DeadWoods.tscn`)

## Biome 2 — Le Hameau Endormi (Est) — TERMINÉ
- [x] Extérieur large 3+ écrans (`Hamlet.tscn`) : horizon bas 37 %, ciel étoilé, lune & aurore boréale, sol calme, 4 lapins (`snow`/`fawn`), 3 chalets enneigés, fumées calmes, 4 lanternes oscillantes
- [x] Intérieurs : **Terrier des lapins** (`RabbitWarren.tscn` : `rabbit_watch` 23h42, `rabbit_ticket` 24 déc.) & **Chalet Silencieux** (`HamletHouse.tscn` : cheminée, `hamlet_table`, `hamlet_diary`, horloge `23:42`, fenêtre givrée)
- [x] Énigme thermique locale (`ThermalTarget` × 2 braseros givrés + `LockablePassage`) déverrouillant l'**Ancien Atelier** (`HamletWorkshop.tscn`) : rendu chaleureux/poussiéreux, poêle en fonte, établi, râtelier d'outils, horloge `23:42`, premier `EchoSilhouette` près de la fenêtre, indices `workshop_plans` (passage sous le Lac Miroir au Sud) & `workshop_ledger` (piste du « Veilleur »)

## Biome 3 — Le Lac Miroir & Marais Gelés (Sud) — TERMINÉ
- [x] Créer `scenes/MirrorLake.tscn` + `scripts/world/MirrorLakeAsciiWorld.gd` (`misty_lake`, horizon ~38 %, croissant de lune net, aurore cyan/émeraude, glace sombre lisse 15–20 %, reflets lune/étoiles/braseros + reflet joueur strictement brouillé/givré anti-spoil, roseaux givrés, saules nus, brume basse, vieux ponton brisé & barque)
- [x] Cinématique d'arrivée 6s (`seen_lake_intro`, hibou lointain) & Écho sur le ponton (`EchoSilhouette`, `seen_lake_pier_echo` avec valise et bribe)
- [x] Intérieur : **Hutte des Castors** (`scenes/BeaverLodge.tscn` + `scripts/world/BeaverLodgeAsciiWorld.gd`, parois bois/pierres, mousse/copeaux ocre, bassin d'eau sombre libre de glace, 2 castors Pure-ASCII avec masques & `flip_x`, pierre gravée `^ = 2` bien visible devant le bassin, indices `beaver_compass` & `beaver_note`)
- [x] Énigme environnementale des **3 braseros** (`~ -> ^ -> o` avec 2 indices dispersés `~ = 1` au ponton & `^ = 2` dans la hutte + plaque de fer devant la barrière, flamme bleu glacial + nuage gris en mauvais ordre, micro-pan caméra sans texte brisant la barrière vers l'îlot central) + arrivée Ouest avec panneau d'orientation, `lake_pier_note`, `islet_stele` & arche souterraine prête pour les Grottes de Cristal

## Biome 4 — Les Grottes de Cristal & Galerie (Sous-sol) — TERMINÉ
- [x] Connecter l'arche souterraine sur l'îlot central de `MirrorLake.tscn` à `scenes/CrystalCaves.tscn` (retour exact sur l'îlot par l'escalier Ouest, sauvegarde auto `user://save.json`, mise à jour `BiomeProfiles.gd` & `ExplorationOverlays.gd` avec carte `M` vers Bois Mort)
- [x] Créer `scenes/CrystalCaves.tscn` + `scripts/world/CrystalCavesAsciiWorld.gd` (`sky_mode="cave_ceiling"`, zéro ciel/neige, voûte rocheuse `#0c1220`–`#182438` + stalactites ~34 % écran, sol pierre humide 15–20 % déterministe, vieux rails rouillés, cristaux bioluminescents turquoise/émeraude/ambre, gouttes d'eau + ondes `o -> ~` dans les flaques, spores lumineuses, wagonnet `cave_cart_note`, cascade souterraine, grille Est `LockablePassage`)
- [x] Cinématique d'arrivée 6s (`seen_caves_intro`) & Écho souterrain près de la cascade (`EchoSilhouette`, `seen_cave_echo`, lanterne de verre soulevée)
- [x] Intérieur : **Niche des Hermines** (`scenes/ErmineHollow.tscn` + `scripts/world/ErmineHollowAsciiWorld.gd`, source chaude + vapeur tiède, mousse sèche, 2 hermines Pure-ASCII `#eef4ff` + bout de queue `#1b212e` avec masques & `flip_x`, indice silencieux Ambre + `II` au-dessus de la source, `ermine_tablet` & `ermine_note`)
- [x] Composant réutilisable `CrystalRelay` (`scripts/puzzles/CrystalRelay.gd`) & énigme silencieuse des **3 cristaux harmoniques** (`I = EMERAUDE`, `II = AMBRE`, `III = CYAN` avec persistance dans `user://save.json`, micro-pan caméra sans texte 2–3s brisant les veines de cristal de la grille Est, `cave_gate_stele` et escalier Nord prêt pour Biome 5)

## Biome 5 — Le Bois Mort & Vieux Clocher (Nord-Ouest) — TERMINÉ
- [x] Connecter l'escalier Est de `CrystalCaves.tscn` à l'entrée Ouest de `scenes/DeadWoods.tscn` (retour exact dans la galerie des Grottes, sauvegarde auto `user://save.json`, mise à jour `BiomeProfiles.gd` & `ExplorationOverlays.gd` avec carte `M` vers la Gare du Col)
- [x] Créer `scenes/DeadWoods.tscn` + `scripts/world/DeadWoodsAsciiWorld.gd` (`sky_mode="dead_woods"`, ciel violet nuit/ardoise `#090714`–`#181329` à ~38 %, lune pâle voilée, neige sèche gris-argenté 15–20 % déterministe, vent oblique avec ralentissement ~35 % autour de la lanterne, bouleaux blancs dénudés, vieille scierie gelée + roue à aubes figée + `sawmill_note`, base du Vieux Clocher, panneau `bridge_sign` & Pont Suspendu `LockablePassage`)
- [x] Cinématique d'arrivée 6s (`seen_dead_woods_intro`, vol silencieux d'oiseau vers le clocher) & Écho de la scierie (`EchoSilhouette`, `seen_sawmill_echo`)
- [x] Intérieur : **Sanctuaire des Oiseaux** (`scenes/BellTowerSanctuary.tscn` + `scripts/world/BellTowerSanctuaryAsciiWorld.gd`, charpente boisée, panorama violet sur les cimes du Col, harfang des neiges + 2 oiseaux d'hiver en Pure-ASCII avec masques & `flip_x`, poutre gravée `Grande -> Petite -> Moyenne` sans texte, `sanctuary_nest_pages` & `sanctuary_bellkeeper_note`)
- [x] Composant réutilisable `ResonanceChime` (`scripts/puzzles/ResonanceChime.gd`) & énigme silencieuse des **3 carillons de résonance** (`Grande -> Petite -> Moyenne`, ondes concentriques Pure-ASCII + son bronze synthétisé, reset silencieux gris-bleu en mauvais ordre, flag `dead_woods_chimes_solved` persisté dans `user://save.json` + micro-pan caméra 2–3s brisant le givre du Pont Suspendu Est prêt pour Biome 6)

## Biome 6 — L'Ascension & La Gare du Col (Sommet — Finale) — TERMINÉ
- [x] Connecter le Pont Suspendu Est de `DeadWoods.tscn` à `scenes/SummitStation.tscn` (fondu au noir, sauvegarde auto `user://save.json`, retour Ouest possible tant que le choix final n'est pas validé, `BiomeProfiles.gd` & `ExplorationOverlays.gd` mis à jour pour `summit_station` et `station_waiting_room`)
- [x] Créer `scenes/SummitStation.tscn` + `scripts/world/SummitStationAsciiWorld.gd` (`sky_mode="blizzard"`, ciel bleu-ardoise `#060a16`–`#141c30` à ~38 %, pics alpins acérés, blizzard maîtrisé avec anomalie amplifiée à -50 % dans le rayon de la lanterne, rails ferrés droits, plaque `summit_sign`, Gare du Col + grande horloge `23:42` + vieux wagon figé, Terrasse du Socle avec traces en boucle et **bassin d'eau calme** affichant l'unique reflet net du joueur)
- [x] Intérieur : **Salle d'Attente de la Gare** (`scenes/StationWaitingRoom.tscn` + `scripts/world/StationWaitingRoomAsciiWorld.gd`, bancs, guichet fermé, valises abandonnées, poêle presque éteint, tableau `06:15 — VALLEE -> SUD — EN ATTENTE` [`station_board`], horloge `23:42`, dernier Écho `seen_station_echo` & `station_last_note` accordé Homme/Femme)
- [x] Séquence de **révélation finale** (~12s via `CinematicManager`, flag `seen_summit_revelation`, 3 répliques `revelation_lines` accordées Homme/Femme, sauvegarde auto devant le socle) + choix minimaliste terminal au socle & **2 fins jouables** (~12s chacune : Fin A *L'Aube du 24 Décembre* avec transition palette nuit -> indigo -> rose -> or, horloge `23:42 -> 23:43 -> 06:15` et wagon illuminé ; Fin B *La Nuit de 23:42* avec blizzard apaisé, hibou/renard et retour vers la forêt)
- [x] Générique de fin Pure-ASCII (`scenes/EndingCredits.tscn` + `scripts/ui/EndingCredits.gd`) avec logo Pure-ASCII, récapitulatif discret, enregistrement de `ending_dawn_seen` / `ending_eternal_night_seen` sans écraser la sauvegarde devant le socle, et retour propre au `MainMenu`

### Phase 8 — Audit QA, Anti-Softlock & Cohérence Narrative (`fix/qa-narrative-audit`)
- [x] Nettoyage intégral de `data/dialogues.json` (suppression des 3 clés mortes `lake_caves_arch`, `cave_north_stairs`, `dead_woods_bridge_open` + handlers morts associés ; simplification de `hamlet_closed_door`)
- [x] Corrections d'accords Homme/Femme & orthographe française (Fin B `Seul/Seule`, écho neutre scierie `autour de sa flamme`, accents français sur `EndingCredits.gd`, harmonisation `23h42`)
- [x] Fiabilisation des sauvegardes & transitions : téléportation joueur avant `GameState.set_current_zone()` dans les 14 scènes jouables, retours frontaliers déterministes `Hamlet/MirrorLake -> Forest`, correction de la Carte de la Vallée `M` (suppression du faux lien vertical `Forêt <-> Bois Mort` et ouverture immédiate du lien `Lac -> Grottes` dès `lake_braziers_solved`), ajout de `CinematicManager.cancel()`
- [x] Suite de test automatisée headless (`tests/full_playthrough_test.gd` + `tests/full_playthrough_test.tscn`) : 527/527 assertions PASS (0 erreur)

### Phase 9 — Support Complet des Manettes Xbox / SDL (`feat/gamepad-support`)
- [x] `project.godot` InputMap complet (`deadzone = 0.2`) : stick gauche + D-Pad (`move_*`), `A` (`interact`/`ui_accept`), `B` (`ui_cancel`), `Start` (`pause`), `View`/`Y` (`toggle_map`), `X` (`toggle_journal`) tout en conservant 100 % du clavier ZQSD/Flèches
- [x] Autoload `autoload/InputHelper.gd` : bascule auto clavier/manette avec filtre anti-drift (`0.25`), `get_prompt_label()` & `format_prompt_text()` en direct, debounce stick menu (`is_menu_nav_pressed`) et micro-vibrations haptiques (`rumble_pulse` 0.15s / `rumble_unlock` 0.25s)
- [x] Mouvement analogique fluide dans `Player.gd` (`Input.get_vector()`, cadence de marche proportionnelle à l'inclinaison du stick, arrêt propre en zone morte)
- [x] Navigation 100 % manette + légendes dynamiques sur toutes les interfaces (`InteractPrompt`, `DialogueBox`, `MainMenu`, `IntroCutscene`, `PauseOverlay` + option `Vibrations manette`, `ExplorationOverlays` avec scroll stick + bascule `LB`/`RB`, choix final au Socle et `EndingCredits`)
- [x] Tests automatisés manette ajoutés dans `tests/full_playthrough_test.gd` (InputMap, anti-drift, prompts dynamiques, vibrations)

### Phase 10 — Passe Audio & Bruitages SFX (`feat/audio-sfx-polish`)
- [x] Piste musicale existante `assets/audio/ambient.ogg` (15 min) conservée strictement intacte, routée en continu sur le bus `Music` (zéro musique synthétique)
- [x] Script stdlib `tools/generate_sfx.py` générant 28 WAV doux, normalisés et sans clic dans `assets/audio/sfx/` (pas neige/glace/pierre/bois ×3, dégel/brasero/échec, 3 cristaux, 3 carillons, ouverture passage, écho, UI, pages, tic horloge `23:42 -> 23:43`)
- [x] `default_bus_layout.tres` (`Master`, `Music` + LowPass cocon intérieurs, `SFX` + Reverb `CrystalCaves` & `BellTowerSanctuary`) + autoload `autoload/AudioManager.gd` (pool 8 lecteurs, fallback WAV Windows-safe, `play_sfx` avec jitter de pitch, `duck_music`/`unduck_music`)
- [x] Sliders Options `Volume Musique` et `Volume Effets / SFX` branchés en direct sur `AudioServer.set_bus_volume_db()` (`user://settings.cfg`)
- [x] Intégration complète : pas synchronisés sur `Player.gd` (surface par biome + cadence analogique), puzzles (`ThermalTarget`, `CrystalRelay`, `ResonanceChime`, `LockablePassage`), `EchoSilhouette`, menus/overlays, ducking pendant la révélation Biome 6, tic horloge Fin A et `EndingCredits`
- [x] Vérification automatisée audio ajoutée à `tests/full_playthrough_test.gd` (intégrité `ambient.ogg`, 3 bus, 28/28 WAV, acoustique par zone, sliders temps réel)

### Phase 11 — Export Godot 4 & Installateurs v1.0 Linux + Windows (`feat/packaging-installers`)
- [x] Export Templates Godot `4.7.2.stable` installés dans `~/.local/share/godot/export_templates/4.7.2.stable/`
- [x] Logo officiel (`assets/branding/olbi_logo.jpeg`) & générateur `tools/prepare_icons.py` (recadrage carré centré sans déformation -> `assets/icons/olbi_256.png`, `olbi_512.png`, `olbi.ico` 6 tailles + `application/config/icon` dans `project.godot`)
- [x] `export_presets.cfg` configuré avec `binary_format/embed_pck=true` pour `"Linux"` (`build/linux/OLBI.x86_64`) et `"Windows Desktop"` (`build/windows/OLBI.exe`)
- [x] Installateur Linux 1-fichier (`packaging/linux/installer_template.sh` + `build_linux_installer.sh`) : `kdialog` (KDE Plasma) → `zenity` → terminal, sans `sudo`, icônes `hicolor`, entrée `.desktop`, rafraîchissement Plasma (`update-desktop-database` + `kbuildsycoca6`), `uninstall.sh`
- [x] Installateur Windows 64-bit NSIS MUI2 (`packaging/windows/olbi.nsi`) : français, `RequestExecutionLevel user` (`$LOCALAPPDATA\OLBI`), raccourcis Menu Démarrer + Bureau optionnel, désinstalleur `HKCU` + `Uninstall.exe`
- [x] Orchestrateur unifié `tools/build_installers.sh` (`--linux` / `--windows` / `--all` / menu interactif) + `build/` & `dist/` dans `.gitignore`
- [x] Génération et validation des 2 installateurs finaux dans `dist/` (`OLBI-v1.0-Linux-Installer.sh` & `OLBI-v1.0-Windows-Setup.exe`)
- [x] Correctif chargement `ambient.ogg` via `ResourceLoader.exists()` prioritaire en binaire `.pck` exporté + validation directe du binaire `OLBI.x86_64` et des 573 assertions headless
- [x] Documentation (`README.md`, `CONTEXT.md`, `WORLD.md`, `TODO.md`) synchronisée sur l'état `v1.0` et poussée sur `main`

### Phase 12 — Retours Playtest v1.0 : Polish & Easter Eggs (`feat/v1.1-polish-and-easter-eggs`)
- [x] **Cloches du Bois Mort (`ResonanceChime.gd` / `DeadWoodsAsciiWorld.gd` / `BellTowerSanctuaryAsciiWorld.gd`)** : différence visuelle nettement accentuée entre Petite (`3×2`, potence basse `5`), Moyenne (`5×4`, potence `8`) et Grande (`11×6`, potence double massive `12`)
- [x] **Indices environnementaux du Bois Mort** : ajout de 3 encoches gravées de tailles distinctes (`|||` / `|` / `||`) sur un socle au pied extérieur du Vieux Clocher + refonte du panneau d'indice (et de la poutre intérieure) avec les 3 silhouettes de cloches fidèles en ASCII dans l'ordre attendu (`Grande -> Petite -> Moyenne`)
- [x] **Indicateur discret de séquence & reset (zéro texte, zéro code couleur)** : rien affiché à `0`, puis `·` / `· ·` / `· · ·` neutres blanc/givre au-dessus du clocher ; maintien `0.6s` sur mauvaise combinaison de 3 coups puis disparition simultanée avec coup sourd/grave de réinitialisation (même reset automatique après `8s` d'inactivité)
- [x] **Chalet Ouest du Hameau (`HamletAsciiWorld.gd`)** : interaction `[E] / [A]` dédiée (`hamlet_boarded_house` dans `data/dialogues.json`) sur le chalet fermé décoratif à l'Ouest
- [x] **Easter egg du premier caillou (`ForestAsciiWorld.gd` / `Forest.tscn`)** : ajout de `DialogueBox` dans `Forest.tscn` et d'une interaction `[E] / [A]` discrète (`first_pebble_gag`) sur le tout premier caillou givré près du départ
- [x] **Validation headless** : `godot --headless --import --quit`, smoke-tests des scènes modifiées et `tests/full_playthrough_test.tscn` enrichi (reset cloches `0.6s`/`8s`, `first_pebble_gag`, `hamlet_boarded_house` — 596/596 assertions PASS)

### Phase 13 — Séquence du Renard Guide, Aiguillage Gelé & Wagon de Voyageurs (`feat/v1.1-fox-guide-and-train-car`)
- [x] **Nouveaux sprites & bruitages** : ajout des postures Pure-ASCII du Renard Guide (`hop` 4f / `wait` 2f / `sit` 2f + masques & `flip_x`) dans `WinterfallSprites.gd` + 2 nouveaux SFX normalisés (`sfx_fox_yap.wav`, `sfx_switch_clank.wav`) via `tools/generate_sfx.py` (30 SFX chargés par `AudioManager`)
- [x] **Zone de transition `ViaductApproach.tscn` + `ViaductApproachAsciiWorld.gd`** : relie le Pont Suspendu du Bois Mort à la Gare du Col (avec rétro-compatibilité pour les sauvegardes v1.0 déjà arrivées au Col), parapets de pierre, voie ferrée principale & bifurcation de triage, neige oblique (-42 % près de la lanterne)
- [x] **Séquence du Renard Guide** : petit renard roux apparaissant à l'entrée du viaduc, jappant doucement (`sfx_fox_yap`), bondissant sur 5 repères avec **empreintes dorées/ambre temporaires** dans la neige, attendant le joueur (en se retournant vers lui s'il reste loin), puis s'asseyant calmement près de l'aiguillage (`fox_guide_completed`, `fox_guide_observe`)
- [x] **Aiguillage ferroviaire gelé** : `ThermalTarget` (`visual_kind="lever"`, `viaduct_switch_thawed`) à dégeler à la chaleur de la lanterne (+ examen `[E]` `viaduct_switch_frozen` / `viaduct_switch_thawed`), activant les signaux vers le Col et déverrouillant la portière givrée du wagon (`LockablePassage`)
- [x] **Intérieur visitable du Wagon (`TrainCarInterior.tscn` + `TrainCarInteriorAsciiWorld.gd`)** : cohérence temporelle stricte (`23h42`, wagon totalement vide de voyageurs avant le départ de `06h15`), couloir central boisé, banquettes en vis-à-vis, fenêtres givrées donnant sur la nuit enneigée, porte-bagages chargés, lampe de plafond vacillante, 4 interactions `[E] / [A]` (`train_luggage`, `train_tickets`, `train_conductor_log`, `train_window_memory` H/F) + `TrainCarEcho` (`seen_train_car_echo`)
- [x] **Validation headless complète** : `godot --headless --import --quit`, smoke-tests sur `DeadWoods`, `ViaductApproach`, `TrainCarInterior`, `SummitStation`, et `tests/full_playthrough_test.tscn` étendu (19 scènes, 32 spawns, 26 indices, 30 SFX — 713/713 assertions PASS)
