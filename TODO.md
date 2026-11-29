# TODO.md — Feuille de route du projet OLBI (Jeu long 1h30–2h · 6 Biomes)

> **État au point d'arrêt actuel** : Fondations du jeu long terminées, **Biomes 1 & 2 complets et jouables** (4 intérieurs, 8 indices narratifs, énigme thermique des 2 braseros ouvrant l'Ancien Atelier et premier `EchoSilhouette`), **Passe Confort Visuel & Repos de l'œil validée** (0 erreur sur les 8 scènes).
> **Prochaine étape directe à la reprise** : ouvrir le passage Sud dans `Forest.tscn` et construire le **Biome 3 : Le Lac Miroir & Marais Gelés (`MirrorLake.tscn` + `BeaverLodge.tscn`)** avec l'unique accès aux Grottes de Cristal sur l'îlot gelé.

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
- [x] Passage Est ouvert vers Biome 2 (`Hamlet.tscn`)
- [ ] Ouvrir le passage Sud vers Biome 3 (`MirrorLake.tscn`) et Nord-Ouest vers Biome 5 (`DeadWoods.tscn`)

## Biome 2 — Le Hameau Endormi (Est) — TERMINÉ
- [x] Extérieur large 3+ écrans (`Hamlet.tscn`) : horizon bas 37 %, ciel étoilé, lune & aurore boréale, sol calme, 4 lapins (`snow`/`fawn`), 3 chalets enneigés, fumées calmes, 4 lanternes oscillantes
- [x] Intérieurs : **Terrier des lapins** (`RabbitWarren.tscn` : `rabbit_watch` 23h42, `rabbit_ticket` 24 déc.) & **Chalet Silencieux** (`HamletHouse.tscn` : cheminée, `hamlet_table`, `hamlet_diary`, horloge `23:42`, fenêtre givrée)
- [x] Énigme thermique locale (`ThermalTarget` × 2 braseros givrés + `LockablePassage`) déverrouillant l'**Ancien Atelier** (`HamletWorkshop.tscn`) : rendu chaleureux/poussiéreux, poêle en fonte, établi, râtelier d'outils, horloge `23:42`, premier `EchoSilhouette` près de la fenêtre, indices `workshop_plans` (passage sous le Lac Miroir au Sud) & `workshop_ledger` (piste du « Veilleur »)

## Biome 3 — Le Lac Miroir & Marais Gelés (Sud) — À CONSTRUIRE (Prochaine étape)
- [ ] Créer `scenes/MirrorLake.tscn` (`BiomeProfiles.get_profile("mirror_lake")`, `sky_mode="misty_lake"`, glace reflétant le ciel/étoiles, brouillard bas, pontons)
- [ ] Intérieur : **Hutte de castors** (`scenes/BeaverLodge.tscn`) + indices approfondissant la fausse piste du « Veilleur »
- [ ] Placer les **Échos** (`EchoSilhouette`) dans la brume + unique entrée gelée vers les Grottes de Cristal sur l'îlot du lac

## Biome 4 — Les Grottes de Cristal (Sous-sol) — À CONSTRUIRE
- [ ] Créer `scenes/CrystalCaves.tscn` (`sky_mode="cave_ceiling"`, zéro ciel, voûte rocheuse, stalactites, cristaux bioluminescents cyan/émeraude, spores flottantes, vieux rails)
- [ ] Intégrer les énigmes thermiques (`ThermalTarget` + `LockablePassage`) sur les mécanismes miniers givrés et lever le voile sur le mécanisme de la nuit figée

## Biome 5 — Le Bois Mort & Vieux Clocher (Nord-Ouest) — À CONSTRUIRE
- [ ] Créer `scenes/DeadWoods.tscn` (`sky_mode="dead_woods"`, bouleaux nus pâles, scierie gelée, vent fort, cendres/brume)
- [ ] Intérieur : **Sanctuaire d'oiseaux / hiboux** (`scenes/BirdSanctuary.tscn`, nid tissé de pages de carnet)
- [ ] Énigme sonore/visuelle du Vieux Clocher déverrouillant l'accès au Col (`bell_tower_solved`)

## Biome 6 — L'Ascension & La Gare du Col (Sommet — Finale) — À CONSTRUIRE
- [ ] Créer `scenes/ColStation.tscn` (`sky_mode="blizzard"`, rails enneigés, quai désert, horloge `23:42`, traces en boucle)
- [ ] Ajouter le **bassin d'eau calme** (unique reflet clair du jeu) + dernier carnet accordé Homme/Femme
- [ ] Séquence de révélation finale (cinématique `CinematicManager`) + **2 fins** (éteindre ou garder la lanterne) + effets sonores discrets & crédits Pure-ASCII
