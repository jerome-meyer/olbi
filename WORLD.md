# WORLD.md — Architecture Narrative & 6 Biomes « La Nuit de 23h42 » (OLBI)

## 1. Vision & Ambition (Jeu d'exploration & énigmes de 1h30 à 2h)
**OLBI** est un voyage contemplatif, mélancolique et silencieux en Pure-ASCII TrueColor, sans horreur ni violence : personne ne s'est battu, la vallée s'est simplement figée dans une nuit hivernale éternelle. Le monde forme un **réseau non linéaire de 6 biomes visuellement très distincts**, reliés par des passages naturels et des énigmes environnementales organiques (sans aucun texte d'aide ni marqueur de quête).

## 2. Le Scénario — « La Nuit de 23h42 » & Progression Lente
### La Vérité (indécelable avant le Biome 6)
Le **23 décembre à 23h42**, incapable d'accepter le départ définitif des derniers habitants de la vallée par le train unique du **24 décembre à 06h15**, le protagoniste a activé un ancien mécanisme de lanterne à **La Gare du Col** pour figer cette nuit d'hiver pour toujours. L'accident a doucement effacé toute présence humaine, laissant les feux allumés, les horloges arrêtées à `23:42`, les animaux vivants et le protagoniste amnésique dans la forêt, sa lanterne encore à la main.

### Courbe de révélation lente et continue
1. **Biome 1 (`Forêt de Givre`)** — *Le doute pur* : ne révèle presque rien. Solitude paisible, une lanterne qui attend, une écharpe familière et une note du 23 décembre. Le joueur réalise seulement qu'il y avait des gens ici récemment.
2. **Biomes 2 & 3 (`Le Hameau Endormi`, `Le Lac Miroir & Marais Gelés`)** — *L'enquête & la fausse piste* : maisons encore tièdes, montre figée à `23h42`, billet du 24 décembre, premiers Échos instables dans la brume. Les fragments parlent d'un **« Veilleur »** ou d'une **« lueur descendue du Col »** : le joueur croit enquêter sur une présence extérieure.
3. **Biomes 4 & 5 (`Les Grottes de Cristal`, `Le Bois Mort & Vieux Clocher`)** — *Le mécanisme de la nuit figée* : vieux rails souterrains, cristaux résonants, carnet déchiré dans le sanctuaire d'oiseaux. On comprend *comment* la nuit a été figée, pourquoi les animaux n'ont pas disparu (ils n'appartiennent pas au bruit humain), et que la clé du mécanisme est liée au feu/chaleur qui réveille le givre.
4. **Biome 6 (`L'Ascension & La Gare du Col`)** — *La révélation & les 2 fins* : blizzard, quai enneigé, traces formant une boucle vers la Forêt de Givre, unique bassin d'eau claire du jeu (seul reflet intact) et dernier carnet accordé Homme/Femme. Le joueur comprend que ses micro-anomalies (neige ralentie de ~35 % autour de sa flamme, lanternes vacillantes, animaux qui se figent) sont la signature même de la nuit de 23h42 — **il est l'origine du Silence**.
   - **Fin A (Éteindre la lanterne)** : accepter l'adieu, laisser le givre fondre et l'aube du 24 décembre se lever.
   - **Fin B (Garder la lanterne allumée)** : préserver pour toujours cette nuit paisible et figée, seul avec les animaux et les feux tièdes.

### Les 3 règles anti-spoil non négociables
- **Fausse piste solide** (« Le Veilleur » / lueur du Col) jusqu'au Biome 5.
- **Micro-anomalies déguisées en direction artistique** dès la minute 1, jamais expliquées avant le Biome 6.
- **Zéro miroir intact** dans les Biomes 1 à 5 (fenêtres givrées, glace trouble ou reflétant uniquement le ciel) ; seul le bassin d'eau calme du Biome 6 montre le vrai reflet.

## 3. Réseau des 6 Biomes interconnectés

```text
         [5. Bois Mort & Vieux Clocher] ───────> [6. L'Ascension & La Gare du Col]
                       │                                        ▲
                       │ (NO)                                   │ (rails)
                       ▼                                        │
         [1. Forêt de Givre] ◄──────────────► [2. Le Hameau Endormi]
              (Hub central)          (Est)
                       │                                        │
                       │ (Sud)                                  │
                       ▼                                        │
         [3. Lac Miroir & Marais Gelés] ───────► [4. Les Grottes de Cristal]
                        (îlot gelé)
```

| # | Biome | Statut | `sky_mode` & Identité visuelle | Lieux, Habitats & Énigmes |
| :-: | :--- | :--- | :--- | :--- |
| **1** | **Forêt de Givre** *(Hub central)* | **Terminé** (`Forest`, `FoxBurrow`) | `night_aurora` — Horizon bas 37 %, lune, sapins aérés, neige lente | Tanière du renard (`fox_scarf`, `fox_note`), lanterne du sentier, micro-cinématique de réveil, passage Est (Hameau) ouvert dès le départ, passage Sud (Lac Miroir) verrouillé (`forest_south_locked`) jusqu'à complétion du Hameau (`hamlet_workshop_unlocked`). |
| **2** | **Le Hameau Endormi** *(Est)* | **Terminé** (`Hamlet`, `RabbitWarren`, `HamletHouse`, `HamletWorkshop`) | `night_aurora` — Horizon bas 37 %, aurore boréale, crêtes, 3 chalets enneigés | **Terrier des lapins** (`rabbit_watch`, `rabbit_ticket`), **Chalet Silencieux** (`hamlet_table`, `hamlet_diary`, horloge `23:42`, fenêtre givrée), énigme thermique de 2 braseros givrés (`ThermalTarget` + `LockablePassage`) ouvrant l'**Ancien Atelier** (`workshop_plans`, `workshop_ledger`, premier `EchoSilhouette`). |
| **3** | **Le Lac Miroir & Marais Gelés** *(Sud)* | **Terminé** (`MirrorLake`, `BeaverLodge`) | `misty_lake` — Horizon 38 %, croissant de lune, aurore cyan/émeraude, glace sombre lisse 15–20 %, reflets & brume basse | Cinématique d'arrivée 6s (`seen_lake_intro`, hibou), vieux ponton brisé & barque (`lake_pier_note`, `EchoSilhouette` `seen_lake_pier_echo`), **Hutte des castors** (`beaver_compass`, `beaver_note`, 3 galets `~ ^ o`), énigme silencieuse des 3 braseros (`lake_braziers_solved`) brisant la barrière vers l'**îlot central** (`islet_stele` & arche vers les Grottes de Cristal). |
| **4** | **Les Grottes de Cristal & Galerie** *(Sous-sol)* | **Terminé** (`CrystalCaves`, `ErmineHollow`) | `cave_ceiling` — Zéro ciel/neige, voûte rocheuse sombre + stalactites (~34 %), pierre humide 15–20 %, vieux rails rouillés, bioluminescence turquoise/émeraude/ambre, gouttes d'eau + ondes & spores | Cinématique d'arrivée 6s (`seen_caves_intro`), vieux wagonnet (`cave_cart_note`), cascade souterraine & `EchoSilhouette` (`seen_cave_echo`), **Niche des Hermines** (`ermine_tablet`, `ermine_note`, source chaude, 2 hermines), énigme silencieuse des **3 cristaux harmoniques** (`CrystalRelay`, `I=EMERAUDE / II=AMBRE / III=CYAN`, `cave_crystals_solved`) ouvrant la grille Est (`cave_gate_stele`) vers l'escalier du Bois Mort. |
| **5** | **Le Bois Mort & Vieux Clocher** *(Nord-Ouest)* | **Terminé** (`DeadWoods`, `BellTowerSanctuary`, `ViaductApproach`, `TrainCarInterior`) | `dead_woods` — Ciel violet/ardoise (~38 %), lune pâle voilée, bouleaux blancs nus, neige sèche gris-argenté 15–20 %, vent oblique (-35 %/-42 % près torche) | Cinématique d'arrivée 6s (`seen_dead_woods_intro`), vieille scierie gelée (`sawmill_note`, `EchoSilhouette` `seen_sawmill_echo`), **Sanctuaire des Oiseaux** (`sanctuary_nest_pages`, `sanctuary_bellkeeper_note`), énigme des **3 carillons** (`dead_woods_chimes_solved`) libérant le **Pont Suspendu** (`bridge_sign`) vers l'**Approche du Viaduc & Voie de Triage** (Renard Guide + empreintes ambre, aiguillage gelé `viaduct_switch_thawed`, **Wagon de Voyageurs** vide à `23h42` avec bagages, billets `06h15`, feuille de service du chef de train & Écho) menant à la Gare du Col. |
| **6** | **L'Ascension & La Gare du Col** *(Sommet — Finale)* | **Terminé** (`SummitStation`, `StationWaitingRoom`, `EndingFilm`, `EndingCredits`) | `blizzard` — Ciel bleu-ardoise (~38 %), pics alpins acérés, blizzard maîtrisé (-50 % près lanterne), rails droits, quai enneigé | Plaque `summit_sign`, Gare du Col (horloge `23:42`, wagon figé), **Salle d'Attente** (`station_board`, `station_last_note` H/F, dernier `EchoSilhouette` `seen_station_echo`), Terrasse du Socle (traces en boucle, **bassin d'eau calme** = unique reflet net), cinématique de révélation (`seen_summit_revelation`), choix final, **2 fins jouables** (`ending_dawn_seen` / `ending_eternal_night_seen`), **mini-film narratif en 6 actes** (`EndingFilm.tscn`, ~65s), **Journal Intime complet (6 pages H/F)**, crédits Pure-ASCII & menu `SOUVENIRS`. |

## 4. Indices narratifs déjà implémentés (`data/dialogues.json`)
- **Biome 1 — Forêt & Tanière du renard** : `first_pebble_gag` (Easter egg discret sur le tout premier caillou givré près du départ), `forest_south_locked` (barrière de congères/branches sur le sentier Sud avant complétion du Hameau), `fox_scarf` (écharpe sombre familière), `fox_note` (note du 23 décembre), `fox_observe`.
- **Biome 2 — Terrier des lapins** : `rabbit_watch` (montre figée à `23h42`), `rabbit_ticket` (billet du 24 décembre `06h15`), `rabbit_observe`.
- **Biome 2 — Hameau & Chalet Silencieux** : `hamlet_boarded_house` (chalet condamné à l'Ouest du Hameau), `hamlet_table` (soupe encore tiède), `hamlet_diary` (fausse piste du « Veilleur » descendu du Col), `hamlet_clock` (`23:42`), `hamlet_window` (vitre givrée opaque).
- **Biome 2 — Ancien Atelier** : `hamlet_workshop_locked` (serrure givrée reliée aux braseros), `workshop_plans` (plans signalant l'ancien passage sous le Lac Miroir au Sud via l'îlot gelé), `workshop_ledger` (registre du 23 décembre renforçant la piste du « Veilleur » sans spoil), `workshop_tools`, `workshop_window`.
- **Biome 3 — Lac Miroir & Marais Gelés** : `lake_pier_note` (note du 23 déc. soir sur la prise en glace soudaine), `islet_stele` (stèle rongée par le givre évoquant le Veilleur face à l'escalier souterrain), `lake_direction_sign`, `lake_pier_post` (`~ = 1`), `lake_barrier_sign`.
- **Biome 3 — Hutte des Castors** : `beaver_compass` (boussole en laiton pointant obstinément vers le Col), `beaver_note` (feuillet humide mentionnant la galerie de cristal sous l'îlot), `beaver_pebbles` (`^ = 2`), `beaver_observe`.
- **Biome 4 — Grottes de Cristal & Galerie** : `cave_cart_note` (carnet du 19 déc. sur la grille forcée et la vieille lanterne de verre disparue), `cave_gate_stele` (linteau sombre des trois veines nourrissant la montagne), `cave_gate_locked`.
- **Biome 4 — Niche des Hermines** : `ermine_tablet` (dalle ancienne tiédie sur la flamme de cristal qui fige la nuit), `ermine_note` (fragment de lettre indiquant que la galerie ressort sous le Vieux Clocher au nord-ouest), `ermine_observe`.
- **Biome 5 — Bois Mort & Vieux Clocher** : `sawmill_note` (feuille du 23 déc. 23h35 sur la silhouette qui ralentit la neige en montant au Col), `bridge_sign` (panneau du Pont Suspendu vers la Gare du Col, 24 déc. 06h15), `dead_woods_bridge_locked`.
- **Biome 5 — Sanctuaire des Oiseaux** : `sanctuary_nest_pages` (pages de carnet tissées dans le nid refusant le silence du lendemain), `sanctuary_bellkeeper_note` (cahier du sonneur expliquant pourquoi les bêtes n'ont pas fui), `sanctuary_birds_observe`.
- **Transition 5b — Approche du Viaduc, Renard Guide & Wagon de Voyageurs (`23h42`)** : `fox_guide_observe`, `viaduct_switch_frozen` / `viaduct_switch_thawed`, `viaduct_car_locked`, `viaduct_signal_locked`, `train_luggage` (valises et paquets cadeaux des familles du Hameau chargés d'avance pour le 24 déc.), `train_tickets` (billets réservés pour le départ de `06h15`), `train_conductor_log` (feuille de service du chef de train ayant passé la soirée de Noël au Hameau avant de reprendre son poste tôt pour `06h15`), `train_window_memory` (accordé Homme/Femme, fenêtre givrée vers le Col).
- **Biome 6 — L'Ascension & La Gare du Col** : `summit_sign` (plaque d'altitude 1 840 m — Gare terminale), `revelation_lines` (3 répliques de révélation devant le bassin d'eau claire, accordées Homme/Femme).
- **Biome 6 — Salle d'Attente de la Gare** : `station_board` (panneau des départs 24 décembre 06h15 — EN ATTENTE), `station_last_note` (dernière page du carnet accordée Homme/Femme).
- **Épilogue & Souvenirs (`EndingFilm.tscn`, `EndingCredits.tscn`, `MainMenu` -> `SOUVENIRS`)** : mini-film Pure-ASCII en 6 actes retraçant toute la chronologie (Repas de Noël au Hameau -> Départ & Vol de la Lanterne le 19 déc. -> Ascension du Col à 23h35 -> 23h42 l'Instant Figé -> Errance & Reflet -> Dénouement Fin I Aube ouvrant discrètement sur une suite au sud / Fin II Nuit éternelle avec le renard) + **`complete_diary`** (6 pages du Journal Intime complet accordées Homme/Femme).
