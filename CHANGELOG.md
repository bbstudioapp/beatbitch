# Changelog

Évolutions notables de BeatBitch. Format inspiré de [Keep a Changelog](https://keepachangelog.com/fr/1.1.0/) ; versionnage type SemVer (`MAJEUR.MINEUR.CORRECTIF`).

## [Non publié]

## [0.7.1] — 2026-12-28

Version de correction : la profondeur ne redescend plus sur un « JE PEUX PAS », les punitions surprises arrivent enfin, et la voix de la coach a de quoi revenir sur les téléphones où elle manquait.

### Ajouté
- **Lécher les boules, un geste à part entière** — une fois débloqué, il revient aussi de temps en temps dans le corps de la séance, et plus seulement pendant une tenue au fond.
- **Le détail des séances dans l'export du profil** — l'app garde sur ton appareil le déroulé de tes 100 dernières séances : consignes, pauses, « JE PEUX PAS », sorties. Rien ne part tout seul : une case à cocher, désactivée par défaut, le joint à l'export de tes données, pour aider à comprendre une séance qui s'est mal passée. Pas disponible sur la version web.

### Modifié
- **Un « JE PEUX PAS » ne fait plus redescendre ta profondeur** — il l'empêche de monter pendant la séance, sans te retirer un cran déjà acquis. Et craquer sur la vitesse ne met plus en cause une profondeur que tu tenais bien.

### Corrigé
- **Les punitions surprises n'arrivaient jamais** — en carrière, chaque coach est censé en glisser en pleine séance, les plus durs bien plus que les autres, mais aucune punition n'était assez courte pour être tirée. Six punitions de 8 à 16 secondes sont là pour ça, et seules sortent celles qui correspondent à tes déblocages et à ce que tu sais tenir.
- **Une profondeur restée bloquée** — des joueuses habituées au fond étaient retenues à la gorge par d'anciens échecs. Leur profil est réparé une fois, au premier démarrage, sans rien perdre de leur progression.
- **La tenue au fond progresse de nouveau** — elle passait toujours après les autres et n'avait presque jamais son tour.
- **Les défis de profondeur** — ils font jouer exactement la profondeur qu'ils valident, et n'en proposent plus une que tu n'as pas débloquée.
- **Mains désactivées** — ni la séance ni les défis ne cherchent plus à faire progresser la main ou la biffle quand tu les as coupées.
- **Profil sans boules** — les nouvelles séances respectent le réglage, y compris en mode Surprise. À l'inverse, gober les boules, une fois débloqué, sort enfin en carrière.
- **Voix introuvable sur certains téléphones Android** — à partir d'Android 11, le système pouvait cacher à l'app le moteur vocal du téléphone : aucune voix proposée, et une coach qui pouvait rester muette. L'app demande maintenant explicitement à y accéder, sans autorisation supplémentaire.

## [0.7.0] — 2026-10-30

La séance prend vie : des fonds animés qui suivent ce que tu fais, une musique de fin propre à chaque coach, des tenues qui bougent, de nouveaux sons, un écran de séance redessiné et des pauses vraiment mises en scène. Et pour Halloween, une coach de passage : Lilith.

### Ajouté
- **Lilith, coach de passage** — une coach éphémère, disponible du 27 octobre au 8 novembre, avec ses phrases dans les quatre langues et son badge « Sabbat » pour les séances terminées avec elle. Sa fenêtre passée, elle se retire d'elle-même.
- **Des fonds animés qui suivent la séance** — chaque coach a ses propres scènes, et ne montre que les siennes : son intro pendant le décompte, son jeu selon la position et la profondeur, sa punition quand tu es punie, sa fin de séance. Chaque coach se dévêt palier par palier au fil de la séance.
- **Les scènes de la joueuse** — une fois sur trois, entre deux gestes de la coach, c'est toi qu'on voit, avec 32 nouvelles scènes de gorge profonde.
- **Marc a ses fonds animés** — dans son loft, habillé, puis torse nu, puis nu, avec une chemise qui se déboutonne entre les deux ; ses scènes de sexe et sa jouissance n'arrivent qu'une fois nu.
- **Une musique de fin par coach** — la montée finale est portée par un morceau propre à chaque coach, dont le sommet tombe sur le final.
- **Des tenues qui bougent** — à partir du niveau 5, une tenue n'est plus forcément immobile : petits allers-retours, rafales de micro-mouvements annoncées à la voix, et coups de langue sur les boules pendant une tenue au fond, dessinés à l'écran par une seconde courbe bleue.
- **Un battement inégal** — le geste rythmé peut s'attarder sur une position au lieu de partager le temps à parts égales. La carrière s'en sert sur certains passages et au final ; l'éditeur de séance personnalisée permet de le régler.
- **Des sons repensés** — des bips plus sourds et cohérents d'une position à l'autre, un son de léchage par position, une tenue qui résonne plus longtemps, une bouffée d'air libératrice à la reprise du souffle.
- **Ambiances voix homme et voix femme** — l'ambiance se concentre sur les bruitages, avec des variantes tirées au hasard selon la profondeur ; les gémissements sont gardés pour le climax. Le pack choisi et les volumes sont retenus d'un lancement à l'autre.
- **Des badges illustrés** — chaque famille de badges a son médaillon, dans le Profil et sur l'écran de fin de séance.
- **Passer une pause scénarisée** — un bouton pour reprendre tout de suite.
- **Ta plus longue tenue en « Utilise-moi »** — une nouvelle ligne dans le Profil.

### Modifié
- **Un écran de séance redessiné** — plein écran, boutons sur une seule ligne, réglages repliés dans un panneau qui ne bloque pas la séance, une courbe qui se dessine sur une piste en forme de verge, aux profondeurs plus lisibles. « JE PEUX PAS » reste entier et facile à toucher, même sur un écran bas.
- **Des pauses et des changements de position mieux dosés** — un premier changement de position entre 4 et 7 minutes, puis une pause toutes les 7 à 12 minutes selon ton endurance. Le changement est annoncé dès le début de la pause, le temps de pause ne compte plus comme temps d'effort, et la durée annoncée l'inclut. Pendant une pause, les boutons d'action s'effacent ; pendant un changement de position, la courbe aussi.
- **« Utilise-moi » se mérite** — en séance, il ne s'offre qu'après 2 minutes de jeu sans craquer, et un « JE PEUX PAS » y met fin : la séance normale reprend pour le temps restant.
- **Tous les défis se jouent au tap** — plus aucun bouton à maintenir.
- **Une progression plus juste** — un « JE PEUX PAS » ne fait baisser que ce qui a vraiment lâché, et jamais de plus de 15 %. « Utilise-moi » fait progresser ton rythme à proportion du temps tenu, sans gonfler le reste du profil. Abandonner un défi « sans avaler » baisse ton niveau « sans avaler ».
- **L'écran reste en portrait sur téléphone.**

### Corrigé
- **La courbe ne saute plus** — au retour dans l'appli, après une pause ou pendant une punition, elle se fige et reprend exactement où elle en était.
- **La séance ne part plus sans toi** — passer l'app en arrière-plan pendant le décompte ou à la sortie d'un « JE PEUX PAS » met la séance en attente jusqu'à ton retour.
- **L'ambiance ne s'arrête plus au premier bip** — elle ne dispute plus la sortie audio aux bips.
- **Après un défi, la séance garde son fil** — la suite reprend les paliers pas encore joués, garde les pauses et changements de position prévus, et n'interrompt plus une escalade « Utilise-moi » en cours.
- **Les séances enchaînées** — à la séance de plus, la coach garde sa voix et ce qu'elle porte, et la séance suivante ne reprend plus le fond de la précédente.
- **Le mode Surprise** — une coach tirée au hasard arrive bien avec sa voix, ses phrases et ses fonds.
- **La voix et les bips** — les bips attendent la fin de la phrase de reprise, et les consignes en retard ne débordent plus sur le final.

## [0.6.2] — 2026-08-20

Version de correction née d'un retour d'utilisation de la 0.6.1 : des séances beaucoup plus longues qu'annoncé, des défis qui disparaissaient ou figeaient la séance, et une fonctionnalité annoncée en 0.6.0 que personne n'a jamais vue. Plus deux nouveautés : régler la voix de chaque coach, et une profondeur qui remonte enfin toute seule.

### Ajouté
- **Les postures imposées et les pauses scénarisées sont enfin actives** — annoncées avec la 0.6.0, elles étaient en réalité restées éteintes derrière un interrupteur caché : personne ne les a vues pendant deux versions. Elles sont désormais actives par défaut, et se coupent depuis le Profil, section « Déroulé de séance ».
- **Le débit et la hauteur de la voix se règlent coach par coach** — les deux curseurs sont posés directement sur la fiche du coach, avec un bouton pour revenir à sa voix d'origine. Le réglage est retenu, et part avec le fichier de voix que tu peux partager.

### Modifié
- **La durée annoncée dit maintenant que le temps des défis s'ajoute** — un défi ne prend rien à la séance, il la rallonge. Une « Moyenne » à trois défis annonçait 25 minutes pour environ 35 minutes vécues. La durée affichée porte désormais la mention « + le temps des défis » quand ils sont activés, et le réglage des défis prévient au moment où on l'active.
- **Le réglage des défis dit combien il en pose** — il annonçait « un défi vers 60 % de la séance » alors qu'il peut en poser jusqu'à quatre, répartis entre 20 % et 80 % de la séance. Faux dans les quatre langues.

### Corrigé
- **Les séances rendaient beaucoup moins de contenu qu'annoncé** — le temps réservé à un défi était retiré deux fois de la séance. Une « Moyenne » d'environ 25 minutes avec trois défis ne rendait plus qu'environ 16 minutes de contenu réel. La séance dure de nouveau le temps demandé, plus le temps des défis.
- **Un défi sur trois disparaissait sans un mot** — le plus long des défis tirés n'entrait jamais dans la séance, faute d'une place que son insertion crée pourtant elle-même. Tous les défis demandés sont désormais posés.
- **Des défis interminables** — un défi de tenue n'avait aucune limite de durée et grandissait indéfiniment avec la pratique : sur un profil avancé, une « Bâclée » annoncée 6 minutes en durait 15, et rien ne bornait la suite. La durée d'un défi est désormais proportionnée au format de séance choisi ; l'ensemble des défis ne peut plus dépasser la moitié de la durée annoncée.
- **Le temps passé en défi ne comptait pour rien** — l'écran de fin l'ignorait, et il n'était crédité ni aux statistiques, ni aux points de spécialisation, ni aux déblocages de coach, ni aux badges d'endurance. Un défi de dix minutes ne rapportait rien. Le temps réellement joué est maintenant compté partout.
- **Un « JE PEUX PAS » pouvait faire perdre un défi** — quand il tombait juste au moment où un défi allait s'annoncer, la reprise passait par-dessus et le défi disparaissait : quatre défis demandés, trois joués.
- **Une séance pouvait se figer ou planter à cause d'un défi** — quand un défi avait été écarté, les repères internes se décalaient et la séance se bloquait ou s'arrêtait net. Et si un décalage devait réapparaître, il laisse maintenant une trace au lieu de disparaître en silence.
- **Une séance restait gelée après une pause scénarisée** — la demande de se mettre en position ne se levait pas sur plusieurs chemins : un « JE PEUX PAS » pendant la pause, une escalade « Utilise-moi », une reprise après un défi. La séance semblait tourner, mais plus rien n'avançait pendant une minute et demie. Le blocage est désormais déduit de la scène qui l'a ordonné, et non plus levé chemin par chemin.
- **L'ordre de se mettre en position et l'annonce d'un défi tombaient au même instant** — les deux visaient le milieu de la séance sans se voir. Les pauses cèdent maintenant le passage aux défis, sans que les horaires de défi bougent.
- **La mise en scène disparaissait après un défi** — dès qu'un défi s'était joué, toutes les pauses scénarisées restantes de la séance s'évaporaient.
- **Une posture pouvait réveiller un écran de fin** — la sécurité de mise en place continuait de courir après l'arrêt d'une séance et se déclenchait une minute et demie plus tard, dans le vide.
- **La profondeur restait bloquée au palier du dessous** — l'app savait qu'une joueuse avait déjà tenu un palier, et ne le lui reproposait plus jamais en rythme pulsé, sauf si elle réclamait elle-même une escalade. Ce qui a été perdu se regagne maintenant en deux séances de réussite. Les profils déjà faussés se réparent d'eux-mêmes, sans rien perdre.
- **Le débit et la hauteur réglés dans le Profil étaient perdus** — les deux curseurs agissaient sur le moment mais n'étaient jamais enregistrés : perdus à la fermeture de l'app, et remplacés par les valeurs d'usine dès qu'une séance de carrière rendait la main.

## [0.6.1] — 2026-08-08

Version de correction, née d'un retour d'utilisation de la 0.6.0 : des séances qui se figeaient sur la première consigne, des autorisations demandées pour rien, un défi de vitesse devenu injouable. Plus une nouveauté : choisir soi-même la voix de chaque coach.

### Ajouté
- **Une voix au choix pour chaque coach** — les répliques des coachs sont écrites pour le français. Sur un téléphone configuré dans une autre langue, l'app piochait une voix au hasard parmi celles installées, et plus aucun coach ne sonnait comme il devrait. Chaque coach peut désormais recevoir la voix que tu lui choisis, avec un aperçu pour l'écouter avant de valider. Le réglage est retenu langue par langue : une voix pour Marc quand tu joues en français, une autre quand tu joues en anglais.
- **Partager ses réglages de voix** — les voix choisies partent avec l'export de tes données, et peuvent aussi être exportées seules, dans un fichier qui ne contient rien d'autre : ni ta progression, ni le reste de ton profil. De quoi transmettre une combinaison qui sonne bien sans rien dévoiler de plus.

### Modifié
- **Le réglage de voix se trouve là où tu choisis ton coach** — la voix de chaque coach s'affiche sur sa carte, et se change directement de là. Le Profil reste un chemin possible, ce n'est plus le seul.

### Corrigé
- **Des séances qui restaient bloquées sur la première consigne** — la séance avait l'air de tourner, mais le temps n'avançait plus et rien ne la débloquait ; le bouton stop lui-même pouvait rester sans effet. L'app attendait une réponse de la synthèse vocale ou du son du téléphone, réponse qui ne venait jamais. Neuf endroits ont été repris pour que cette attente ait toujours une fin — dont un qui pouvait empêcher une séance de démarrer du tout, écran figé sans bouton pour lancer. Au pire, désormais, une phrase est coupée ou l'ambiance reste muette ; la séance, elle, continue.
- **Cinq autorisations demandées sans raison** — l'app réclamait l'accès au réseau, au micro et au stockage du téléphone. BeatBitch est bien 100 % hors ligne : ces autorisations ne correspondaient à aucun usage réel, elles étaient déclarées par des composants tiers embarqués dans l'app (les briques toutes faites qui servent à l'appareil photo et à l'enregistrement de fichiers), pour leur propre compte. Elles ont été retirées et n'apparaissent plus à l'installation.
- **La cible du défi de vitesse montait sans fin** — au fil des défis réussis, l'objectif affiché grimpait au-delà de tout ce qui est jouable — des centaines, puis des milliers de battements par minute — et tirait le reste de la séance avec lui. La progression est de nouveau bornée au domaine jouable, et les profils déjà partis en vrille sont réparés automatiquement au premier démarrage, sans remise à zéro ni perte de progression.
- **Marc introuvable chez les joueuses et joueurs les plus avancés** — le coach masculin arrivé en 0.6.0 se débloque à un palier de temps de jeu. Qui avait déjà dépassé ce palier avant sa sortie ne repassait jamais par là, et Marc restait verrouillé définitivement. Le catalogue des coachs est désormais revu en entier au démarrage : Marc apparaît chez tous ceux qui y ont droit.
- **Le choix de la voix par défaut n'était pas retenu** — la voix sélectionnée dans les réglages s'appliquait sur le moment, mais n'était jamais enregistrée : à la fermeture de l'app, elle laissait la place au choix automatique. Elle est maintenant conservée.

## [0.6.0] — 2026-08-06

Grosse mise à jour de contenu : une quatrième langue, un premier coach masculin, des postures imposées pendant les pauses scénarisées, un mode d'escalade non-stop et des durées de séance surprises.

### Ajouté
- **Espagnol — 4ᵉ langue livrée** — l'app est désormais traduite en espagnol péninsulaire complet : UI (ARB), phrases coach système, banque carrière, 6 coachs (Lina/Hélène/Jade/Morgan/Victoria/Nyx avec persona respecté), 30 milestones, 4 sessions intégrées, surnoms, punitions, commentaires aléatoires, packs d'ambiance. Sélecteur de langue, repli système→EN et offre « Disponible en español » s'adaptent automatiquement.
- **Voix TTS espagnoles préférées** — table de fallback `es-es-x-eef-local` / `ana` / `esc` / `es-us-x-sfb-local` dans `TtsService`, avec repli `gender=female` puis première voix dispo.
- **Marc — premier coach masculin** — un coach dominateur brutal, placé au tier 3 (entre Hélène et Jade), avec son point de vue masculin, sa persona, ses surnoms, punitions et commentaires. Voix masculine best-effort selon les voix TTS disponibles sur l'appareil.
- **Postures imposées et pauses scénarisées** — les breaks de séance deviennent des moments de mise en scène : le coach impose une posture (icône + libellé à l'écran) et te maintient en place, avec une validation « je suis en place » avant de reprendre. Les postures se débloquent au fil des paliers de carrière.
- **Mode « Utilise-moi »** — escalade non-stop qui remplace le bouton d'appoint en séance carrière : plus aucun répit, montée continue du rythme jusqu'à un final tenu à fond. Opt-in, réservé aux profils qui l'ont débloqué.
- **Durée de séance « surprise »** — nouveau palier de durée qui tire une longueur aléatoire, pour ne plus anticiper la fin de la séance.

### Modifié
- **Loaders robustifiés avec cascade `_<lang>.json → _en.json → _fr.json`** — `PunishmentLoader`, `RandomCommentsLoader` et `PhraseBankLoader` ne crashent plus quand un asset éditorial manque pour une locale donnée. Permet d'ajouter une langue (UI traduite) avant d'avoir traduit le contenu, l'app reste utilisable avec un repli anglais transparent.

## [0.5.3] — 2026-05-31

Correctif de progression carrière : le tutoriel pouvait revenir alors qu'il était déjà fait.

### Corrigé
- **Le tutoriel d'introduction revenait à la séance suivante** — quand un défi validait une compétence en cours de première séance (ex. tenir la gorge), il consolidait les paliers qui en dépendent mais pas le palier d'introduction lui-même, resté « à faire ». Résultat : la séance d'après reproposait le tutoriel déjà accompli, sans jamais pouvoir s'en débarrasser. Les paliers-prérequis sont désormais consolidés avec leurs enfants, et un rattrapage au démarrage répare les profils déjà touchés (sans remise à zéro).

## [0.5.2] — 2026-05-31

Correctifs ciblés sur les **défis intra-séance** (deux retours iOS) plus un nouveau geste d'input pour les défis dynamiques.

### Ajouté
- **Input « tap GO / STOP » pour les défis dynamiques** — les défis rythmés, de franchissement de gorge, de biffle et d'endurance ne demandent plus de garder le doigt collé à l'écran toute la durée (épuisant quand le geste entre en compétition avec l'acte). On tape **DÉMARRE** pour lancer, le défi tourne seul, et un bouton **STOP** plein écran sert à abandonner (en cours) ou à valider (au seuil). Les holds statiques (gorge, fond, apnée) gardent la tenue du doigt, qui leur reste naturelle.

### Corrigé
- **Défi de franchissement de gorge qui ne se terminait jamais** — sur les axes « franchissement gorge », le compteur de passages restait figé à 0 (position cible non définie côté contrôleur), donc le seuil de fin n'était jamais atteint et le défi s'enchaînait indéfiniment (deepthroat rapide sans fin visible). Position cible recâblée → le défi se conclut au nombre de franchissements annoncé.
- **Démarrage bloqué sur iOS** — après le décompte de mise en place, la séance pouvait rester coincée sur l'écran « PRÊT » sans bouton pour commencer (uniquement les sliders de volume). Un init non essentiel (wakelock / audio) qui échouait sur Safari/PWA interrompait `start()` avant le passage en lecture. Ces inits deviennent best-effort : la séance démarre toujours, au pire sans wakelock.

## [0.5.1] — 2026-05-26

Itération de calibration et de polish autour des **défis intra-séance** introduits en 0.5.0 : refonte mécanique des builders en mode streaming (un builder par axe), banners et verdicts plus lisibles, gating profondeur/amplitude resserré, et plusieurs correctifs de progression (acquittement, anti-répétition, redondances). Plus une montée d'intensité visible sur les Supplier / Encore et un calibrage du `throat_pulse`.

### Ajouté
- **Refonte des défis en streaming (Phase B.1)** — la mécanique monolithique d'origine est remplacée par un **builder par axe**, qui émet ses steps au fil de l'eau et permet de raisonner sur chaque axe indépendamment. Six PRs livrées : squelette streaming + 4 builders monolithiques (B.1.a), builders rythme BPM avec choix d'amplitude (B.1.b), endurance + biffle (B.1.c), modèle gorge (B.1.d), franchissements gorge (B.1.e), noswallow + `swallowMode` auto (B.1.f). Comportement utilisateur inchangé en façade, mais le système est désormais extensible axe par axe et beaucoup plus testable.
- **Bump d'intensité visible sur Supplier et Encore** — quand la joueuse réclame un Supplier ou un Encore, la phase finish reprend avec un palier de BPM boost plus haut. Le sprint final ne retombe plus dans la même plage que la séance initiale.

### Modifié
- **Dépendances transitives** — bump via `pub upgrade` (rien de cassant, juste maintenir les transitives à jour).

### Corrigé
- **Calibrage `throat_pulse`** — la milestone et le cap de pulses étaient désalignés (la séquence pédagogique poussait au-delà du cap effectif). Recalibrés ensemble pour rester cohérents avec ce que le profil de capacités encaisse.
- **Acquittement défi inclut les session unlocks** — après une régénération post-défi (Supplier / retry), certains `sessionUnlocks` accumulés pendant le défi n'étaient pas propagés à l'acquittement final → le palier était joué mais jamais consommé. La régen embarque désormais les session unlocks dans le payload.
- **Final `hold_head` redondant après final `mid`** — le générateur pouvait émettre un final `hold_head` juste après un final `mid`, alors que le `mid` couvre déjà la zone. Garde-fou pour éviter l'enchaînement.
- **Gate de candidature vs acquittement silencieux** — les sous-titres des boutons d'unlock n'étaient pas alignés sur le gate effectif (un bouton pouvait afficher « disponible » alors que la candidature était bloquée silencieusement). Séparation explicite des deux concepts → sous-titres corrects.
- **Cadre noir du défi tuto épuré à l'objectif seul** — la banner du défi tuto affichait un cadre noir trop chargé qui débordait sur les éléments adjacents. Réduit à l'objectif seul, plus lisible sur petits écrans.
- **`thresholdReached` différé jusqu'à consommation du segment** — sur les défis monolithiques, l'événement `thresholdReached` se déclenchait avant la consommation du segment courant, ce qui pouvait clore le défi un beat trop tôt. Désormais on attend la fin du segment avant de lever le flag.
- **Banner défi explicite par axe** — chaque axe a sa banner dédiée + gating des unlocks `gorgeApnee` / `Engagement` resserré pour ne pas s'auto-déclencher hors fenêtre prévue.
- **Gating profondeur + dégradation amplitude des axes endurance** — les axes endurance pouvaient demander une profondeur supérieure à `rhythm.depth_max.comfort` quand la séance était poussée. Clamp + dégradation d'amplitude propre quand la profondeur cible est trop haute.
- **Anti-répétition inter-sessions sur les axes de défi** — empêche qu'un même axe soit tiré deux séances d'affilée (sauf si c'est le seul candidat). Plus de variété entre séances.
- **Wording verdict `netSuccess` + dédup défis hold throat** — le verdict de succès net était parfois ambigu (« réussi » mais avec un drift en fin de tenue). Reformulé. + déduplication des défis hold throat qui pouvaient s'enchaîner deux fois sur le même axe.

## [0.5.0] — 2026-05-24

### Ajouté
- **Showcase d'un point spé fraîchement attribué** — chaque appel à `SpecializationService.invest` empile la branche dans une file FIFO persistée. Au démarrage de la séance suivante, `career_screen._start` peek la tête et la passe à `MilestoneService.pendingForList(showcaseBranch:)`, qui boost massivement (`+1000`) toute milestone candidate touchant cette branche dans son `sortScore`. Si une milestone effectivement insérée matche la branche, la tête est consommée ; sinon la dette reste pour la prochaine séance. Objectif : rendre immédiatement visible l'effet d'un point dépensé — finis les 5 pts d'une joueuse expérimentée qui s'évaporent dans le bruit de l'aging. La règle *overdue* reste prioritaire (rattrapage système avant nice-to-have UX), et `respec()` / `resetAll()` vident la file. Sert aussi de levier d'orientation pour le système de défis (cf. cascade `ChallengeService`).

### Modifié
- **Hand obligatoire piloté par la milestone, plus par le coach** — l'ancien flag `Coach.requirements.requiresHands` (qui bloquait Jade tier 3 si le toggle hand était off, et qui était bypassé par `FreeTrainingBanner.onSwitchToPrincipal`) est retiré. La source de vérité devient `LevelMilestone.requiresHands` (déjà câblée dans `career_screen._start:287`) : si une milestone insérée dans la prochaine session implique biffle/hand, le toggle est forcé à true. Le coach ne dicte plus rien. `CoachSelectionStatus.blockedRequiresHands` supprimé, `coachService.evaluate(handsEnabled:)` ignore désormais le paramètre (gardé pour rétrocompat des call sites). `FreeTrainingBanner.onSwitchToPrincipal` passe désormais par `coachService.evaluate` pour respecter `lockedTier` / `minPlayerSeconds`. Clés ARB `coachErrorRequiresHands` et `coachRequiresHands` retirées des 3 locales. Le champ JSON `requirements.requiresHands` reste accepté silencieusement par `CoachRequirement.fromJson` pour les overrides legacy mais est ignoré.
- **Refonte du système d'unlocks — capability-only** — un unlock est désormais binaire (« autorise l'action »), la durée/BPM tenable est entièrement bornée par le `CapabilityProfile` (axes `hold.<pos>.streak`, `biffle.bpm_max`, `motion_streak.comfort`, etc.), jamais par un palier d'unlock. Disparition des unlocks scalaires `throat_hold_long` / `full_hold_long` / `biffle_fast` / `rhythm_extreme` / `rhythm_head_mid_sustained`. Renommage de `throat_hold_short` → `throat_hold`, `full_hold_short` → `full_hold`, `hold_mid_short` → `hold_mid`. Milestones correspondantes renommées (`intro_hold_throat_short` → `intro_hold_throat`, `intro_hold_full_short` → `intro_hold_full`) et leur séquence pédagogique raccourcie à 6 s max par hold (au lieu de 10 s). Migration one-time dans `MilestoneService.ensureLoaded` (`career.milestones_migrated_0_5_0`) qui réécrit silencieusement les acquittements existants vers les nouveaux ids ; `UnlockKey.fromString` mappe les anciennes chaînes (`throat_hold_long → throatHold`, etc.) pour ne perdre aucun unlock. Les joueuses qui avaient `*Long` ont déjà la durée prouvée dans leurs capacités, donc aucune régression. Test `milestone_unlock_invariants_test` adapté : plus de seuil `mustReach`, juste un garde-fou contre la réintroduction des unlocks retirés.

### Corrigé
- **Supplier perdait les `milestoneId` de la session → niveau bloqué** — `SessionController.requestUpgrade` reconstruisait `_session` sans propager les 6 champs `milestoneId/milestoneStartTime/milestoneDurationSeconds` (+ `second*`). À `_finish`, `markIfPresent` recevait `null` → la body milestone jouée avant le Supplier n'était jamais `markCompleted`, et `sessionMilestoneUnlocks` restait vide → `canLevelUp` retournait `false` indéfiniment quand le pool n'était pas vide (cas joueur stefsub bloqué niveau 22 sur 28 sessions / 21 level-ups). Extraction de la logique de fusion en helper statique testable `SessionController.buildUpgradedSession` qui : (a) conserve les body milestones de l'ancienne session UNIQUEMENT si leur fenêtre `[start, start+dur]` est entièrement passée à l'instant du Supplier (sinon abandon — sinon `_finish` acquitterait une milestone non jouée) ; (b) ajoute les body milestones de `upcomingSession` décalées de `start + begDuration` (cas retry milestone) ; (c) prend le `finalMilestoneId` de `upcomingSession` (Supplier remplace le final, comme `finalStepTime`/`silentFinishStartTime`). Au passage : les champs `bpmEnd`, `chainAction`, `swallowMode`, `background` des steps de `upcomingSession` étaient perdus dans la copie — désormais propagés. Test de régression dédié (12 cas) dans `test/session_controller_supplier_test.dart`.
- **Milestones « palier scalaire » recalibrées** — pour chaque unlock qui ouvre une durée ou un BPM (`throat_hold_short/long`, `full_hold_short/long`, `hold_mid_short`, `biffle_basic`), la séquence de la milestone qui l'accorde fait désormais effectivement atteindre (ou dépasser) le seuil que l'unlock débloque. Avant : `intro_hold_throat_long` allait à 8 s alors que l'unlock « long » est censé ouvrir > 10 s — la joueuse débloquait quelque chose qu'elle n'avait jamais éprouvé. Garde-fou structurel ajouté (`test/milestone_unlock_invariants_test.dart`) qui casse le build si un unlock scalaire ne matche plus son seuil.
- **Hold mid borné à 10 s tant que throat n'est pas débloqué** — `intro_hold_mid` n'a pas de palier `long` séparé, et la cascade `tryDegrade` ne pouvait pas borner mid comme elle borne throat/full > 10 s. Le générateur tirait jusqu'à 30 s en hold mid avec juste `hold_mid_short` acquis, alors que la milestone ne montre que jusqu'à 10 s. Cap explicite dans `HoldRules.build` : au-delà il faut tenir throat, pas mid.

## [0.4.2] — 2026-05-21

Nouvel export diagnostic du profil pour faciliter le support à distance.

### Ajouté
- **Export diagnostic du profil** — bouton « Exporter mes données » dans l'écran Profil qui produit un JSON contenant l'état complet de progression (milestones acquittées, capacités, scores humil/obed, niveau, badges, retries). Permet de joindre cet export à un bug report pour diagnostiquer un blocage de progression sans avoir à reproduire le contexte du joueur. Inclut un checksum SHA-256 d'intégrité, et un script CLI `tools/verify_export.dart` pour valider un export reçu.

### Corrigé
- **Sauvegarde de l'export sur desktop Linux / Windows / macOS** — `file_saver.saveAs` n'est pas implémenté hors Android (jette `UnimplementedError` sur Linux). Le bouton « Exporter mes données » passe désormais par `file_selector.getSaveLocation` + `XFile.saveTo` pour les save dialogs desktop, ce qui ouvre une vraie fenêtre native de sélection de destination.

## [0.4.1] — 2026-05-17

Correctif ciblé d'un blocage de progression carrière apparu après l'update v0.4.0.

### Corrigé
- **Bloqué au niveau 9 en boucle (post-update v0.4.0)** — pour les joueuses sans la zone `balls` (`hasBalls=false`) et qui n'ont pas consolidé `biffle.streak ≥ 10`, le calcul de fin de séance de `hasPendingAtCurrentLevel` n'appliquait pas le filtre anatomy alors que le calcul de début de séance le faisait. Conséquence : la milestone `intro_balls_lick` (niveau 9) restait fantôme dans le pool « pending » au moment du check level-up, bloquant le passage au niveau 10 indéfiniment alors que la séance se jouait sans contenu de palier insérable. `session_screen._recordCareerCompletion` propage désormais `anatomy` à `MilestoneService.pendingFor` pour rester cohérent avec le start ; test de régression dédié + garde-fou statique contre régression silencieuse.

## [0.4.0] — 2026-05-16

Nouvelle plateforme **Web / PWA installable iOS** (canal officiel iOS, App Store hors-jeu), introduction de la 6ᵉ position `balls` avec son anatomie associée, nouveau mode bouche **`suckle`** (aspirer / téter), TTS Linux passé au neuronal Piper, et une vague de fixes audio + voix + UI Custom.

### Ajouté
- **Plateforme Web (PWA installable iOS)** — la version web est désormais le canal officiel d'install iOS (l'App Store est hors-jeu pour ce contenu). PWA installable depuis Safari iOS, déploiement automatique sur `beatbitch.pages.dev` via GitHub Actions (workflow `web-deploy.yml`) sur push `main`. Guides d'installation iOS multilingues FR/EN/DE intégrés au repo (`docs/`).
- **Position `balls`** — 6ᵉ niveau de profondeur (zone latérale, pas un cran de profondeur supplémentaire) accompagnée d'un `AnatomyProfile` qui filtre le contenu selon l'anatomie du partenaire. Le ladder visuel passe à 6 lignes, les fonds reconnaissent `balls` comme tag de position.
- **Milestones `balls`** — nouveau jeu de milestones carrière dédiées à la position balls, avec révélation progressive du ladder hors-carrière dès que l'anatomie le permet.
- **Mode `suckle` (aspirer / téter)** — 3ᵉ mode bouche dédié à côté de rhythm/lick/hold. Chaîne pédagogique : `hold_head` débloque `suckle_head`, et `suckle_balls` ne dépend que de `hold_balls` (pas de prérequis profondeur — c'est de la stimulation locale).
- **Pool de phrases coach `suckle`** FR/EN/DE pour les steps gobe (tous les coachs concernés).
- **TTS Linux neuronal** — `piper` (modèles neuronaux locaux) en priorité, repli sur `spd-say` (Speech Dispatcher) si Piper n'est pas dispo. Qualité de voix nettement meilleure que `espeak-ng` sur les distros qui ont Piper installé.

### Modifié
- **Branches `balls` retirées de l'axe profondeur** — `balls` est traitée comme une zone latérale, pas comme un cran de profondeur plus grand que `full`. Les milestones balls ne consomment plus le levier profondeur du profil de capacités.

### Corrigé
- **Throat beep manqué après resume** — sur les samples longs (throat / full), `seek(0)` est désormais appelé avant `resume()` pour garantir que le bip rejoue depuis le début même quand le sample précédent n'est pas complètement terminé.
- **Boutons de session Custom peu réactifs sous Linux** (issue #85) — les boutons play/stop répondent maintenant immédiatement sur la version desktop Linux.
- **Mode Custom — suckle / balls / fallback** — le mode `suckle` est désormais correctement tiré par `_mapDifficultyToStep` avec clamp de profondeur balls et fallback safe ; la position est tenue correctement entre les steps, la révélation balls fonctionne hors carrière, et la couleur du mode est distincte des autres.
- **TTS vitesse / langue** — la vitesse TTS est normalisée par plateforme (Android / Windows / Linux ont des baselines différentes) et `setLocale` est désormais partagé entre la voix par défaut et les coachs.
- **Sélecteur de voix dans le Profil** — le dropdown des voix se rafraîchit immédiatement au changement de langue (au lieu de garder l'ancienne liste).
- **Milestones — overrides de langue ignorés pour la langue native** — les overrides texte des milestones étaient appliqués même quand la langue cible est la langue native du JSON source, ce qui pouvait écraser une variante locale par sa version anglaise. Le merge skip désormais quand `lang == native`.
- **« Tester la voix » lit toujours la phrase de test** (closes #75) — le bouton ne se contentait plus de lancer un sample générique : la phrase de test localisée est désormais lue à chaque appui. Bonus : la résolution du prénom dans la phrase est déterministe.
- **`_TrajectoryPainter` respecte `rowCount`** — l'alignement vertical du curseur restait calé sur 5 lignes même après l'ajout de la 6ᵉ position. Corrigé pour tout `rowCount` arbitraire.
- **CI release-linux** — passe sur `ubuntu-24.04` (au lieu de `ubuntu-22.04` EOL) et est désormais retriggerable manuellement via `workflow_dispatch` pour rejouer un build Linux/Windows raté sans rebump de version.

### Plateformes
- Android (APK signé, side-load) + Windows desktop (zip portable) + Linux desktop (tar.gz portable) + **Web / PWA installable iOS (nouveau, `beatbitch.pages.dev`)**.

## [0.3.0] — 2026-05-14

Nouvelle plateforme Linux, refonte de la progression carrière (capabilities, milestones overdue/aging/level-gated, deux body milestones sur les séances longues), horloge de séance et une grosse vague de polish sur le mode Custom.

### Ajouté
- **Build Linux x64 portable** — la release publie maintenant un `tar.gz` Linux à côté de l'APK Android et du zip Windows. Voix TTS via `flutter_tts` sur le moteur du système (`speech-dispatcher`/`espeak-ng`). Caméra des holds et notifications surprise désactivées sur Linux comme sur Windows.
- **Horloge de séance optionnelle** — un compteur de temps restant peut désormais s'afficher pendant la séance, togglable depuis les réglages. Format adaptatif `mm:ss` / `h:mm:ss`.
- **Tags dans les noms de fichiers de fonds** — le sélecteur de background lit des tags suffixés dans le nom (`bg_xxx__mode-hand_phase-warmup.jpg`) et priorise les fonds qui matchent le contexte courant de la séance. Sans tag, fallback identique à avant.
- **Bornes BPM et hold dans l'éditeur Custom** — l'éditeur de config Custom affiche et applique des plafonds clairs pour BPM cible et durée de hold, alignés avec le runtime.
- **Gating des milestones par profil de capacités** (passe 2) — les milestones de mi-/fin de carrière (rythme soutenu, holds gorge/full, gorge en mouvement, tempo extrême, supplique throat/full, biffle rapide…) ne tombent plus que si la joueuse a *prouvé* la capacité physique correspondante (hold throat tenu N s, biffle tenu N s, BPM franchi en throat…). Le `level` reste comme plancher mou, c'est la télémétrie qui pilote l'apparition.
- **Level-up gaté par acquittement de milestone** — la montée de niveau attend que la dernière milestone soit reconnue par la joueuse, pour éviter de sauter par-dessus une étape clé.
- **Milestones overdue priorisées** — quand une milestone tarde anormalement à tomber, le sélecteur la pousse en haut de file pour rattraper le retard de progression.
- **Deux body milestones par séance ≥ 18 min** — les séances longues n'oubliaient plus d'insérer assez de jalons « corporels » ; double dose sur les longues sessions.
- **Tri milestone avec vieillissement de candidature** — à match équivalent, les milestones candidates depuis longtemps remontent dans la file.
- **Tri « branche-la-plus-basse »** — à match spé égal, le sélecteur de milestone favorise désormais celle dont la branche la moins investie chez la joueuse est plus basse, pour étaler la progression au lieu d'empiler dans un seul couloir.
- **Notifications surprises** — l'icône qui ouvre les réglages des notifs surprise (Android) est maintenant débloquée par une milestone dédiée `intro_surprise_notifs` au lieu d'un palier de niveau brut.

### Modifié
- **Caps statiques relâchés en finale** — les plafonds en fin de séance ne bornent plus artificiellement le runtime ; c'est désormais le profil de confort qui pilote, ce qui permet aux séances d'aller plus loin quand la joueuse encaisse, et de redescendre proprement sinon.
- **Nettoyage des déblocages carrière** — chaque milestone débloque désormais exactement une chose, et chaque déblocage a un effet concret (gate d'action, comportement, ou commentaire coach). Conséquences :
  - La branche de spécialisation **Résilience** est retirée (l'Endurance couvre déjà « tenir quand c'est dur »). Les points investis dans Résilience par les joueuses existantes sont automatiquement reversés au pool libre à réattribuer. Les mini-punitions inopinées en cours de séance ne dépendent plus d'une branche de spé mais de la **personnalité du coach** (un coach brutal/sans pitié en glisse beaucoup plus qu'une coach bienveillante).
  - Les milestones « couleur » sloppy `intro_sloppy_loud_suck`, `intro_sloppy_overflow` et `intro_sloppy_spit` débloquent maintenant chacune un sous-pool de commentaires coach dédié (« fais du bruit », « laisse déborder », « crache sur ma queue ») — ces deux derniers ne sortant que quand la bouche est effectivement pleine de salive.
  - 4 milestones Résilience et la milestone `intro_combo_hold_full` (combos pas encore implémentés) sont retirées du pool de carrière.
  - La milestone tutoriel `intro_basics` débloque une clé `basics` unique, prérequis des milestones de premier palier de chaque piste ; les actions de base (main, lick superficiel, rythme tip→head, holds tip/head) sont ouvertes par défaut sans clé.

### Corrigé
- **Phrases coach incohérentes après le chime / pendant un hold** — les phrases qui pouvaient sortir hors-contexte juste après un chime ou en pleine apnée sont désormais filtrées correctement.
- **Désync voix / texte / action** — synchronisation des trois canaux durcie en séance.
- **Boosts Custom qui ignoraient la dose hand** — les boosts respectent maintenant le réglage de dose `hand` choisi dans la config.
- **Mode Custom — save & launch silencieux** — un `setState` recevait un `Future`, ce qui faisait silencieusement échouer la sauvegarde et le lancement d'une config. Les erreurs sont maintenant visibles et la cause racine est corrigée.
- **Compteur de throatfucks** — les retours en bouche depuis la gorge ne sont plus comptés comme un throatfuck supplémentaire dans les stats.
- **Custom — dose `none` exclut vraiment le mode** — choisir `none` sur un mode dans Custom n'aboutissait pas toujours à 0 occurrence ; le scénario généré respecte désormais strictement le choix.
- **Custom — apothéose Extrême retombait sur « branler »** — l'apothéose du palier Extrême en Custom pouvait tomber sur de la main au lieu du hold attendu.
- **Halo final sur Phase 2 de carrière** — le halo de fin de séance restait monté sur le panel Phase 2 et nuisait à la lisibilité.
- **Milestone `intro_biffle` à 45 BPM** — démarre plus lentement, pour laisser le temps d'apprendre le geste avant d'accélérer.
- **`intro_fake_breath` requiert `throat_pulse`** — le faux souffle, qui s'appuie sur un rythme throat, ne peut plus se débloquer sans la milestone rythme throat correspondante.
- **« tiens / hold / halten » hors pools hold** — les phrases « tiens » dans `randomComments` et `branchPhrases.endurance` étaient lues hors pool hold et pouvaient donner un ordre de hold en plein rythme. Reformulées en « encaisse / endure / keep going / durchhalten ».

### Plateformes
- Android (APK signé, side-load) + Windows desktop (zip portable) + **Linux desktop (tar.gz portable, nouveau)**.

## [0.2.1] — 2026-05-12

Ajout de l'allemand (3ᵉ langue) et regroupement des réglages perso dans l'écran Profil.

### Ajouté
- **Localisation allemande complète** — l'app est désormais livrée en FR + EN + DE : UI (`app_de.arb`), phrases coach système, contenu éditorial (surnoms, punitions, commentaires aléatoires, ambiances), banque de phrases carrière, overrides texte des 37 milestones, les 6 packs de coachs et les 4 sessions scénario. `de` ajouté à `kSupportedLocales` + voix TTS allemandes préférées. Le sélecteur de langue, le repli système et l'offre « disponible en X » s'adaptent automatiquement.

### Modifié
- Le sélecteur de langue et les réglages de la voix par défaut (voix TTS, vitesse, hauteur, bouton « Tester ») sont passés de l'écran SONS à l'écran Profil — regroupés avec le prénom et les surnoms, plus accessibles. L'écran SONS garde les démos de bips, le pack d'ambiance et la section Debug.

### Corrigé
- Le sélecteur de langue affichait « DE » au lieu de « Deutsch » (table de libellés dupliquée et incomplète dans le dropdown).

## [0.2.0] — 2026-05-12

Grosse mise à jour du mode carrière : nouvelle enveloppe de difficulté, nouveau mode de jeu, voix des coachs étoffée.

### Ajouté
- **Profil de capacités (mode carrière)** — une 2ᵉ enveloppe de difficulté, orthogonale à l'humiliation/obéissance : des compteurs par pratique (profondeur, apnée, franchissement de gorge, vitesse, salive, souffle…) mesurent ce que la joueuse a *prouvé* tenir et adaptent la séance axe par axe. Le générateur cible la zone de confort prouvée, surcharge **un seul axe** par séance pour faire progresser, et borne tout le reste. Un « je peux pas » plafonne désormais la suite de la séance (pas de re-fail sur la même limite). Panneau « Capacités » dans le profil (les exploits, pas les réglages). Punitions carrière générées qui maximisent l'humiliation dans l'enveloppe prouvée. Phrases de progression rares chez certains coachs (tentative / record / abandon reconnu comme limite légitime).
- **Mode de jeu « Custom »** — 3ᵉ carte aux côtés de Carrière et Scénario : compose une séance paramétrable (durée ou non-stop, difficulté progressive, difficulté globale, dosage par mode, profondeur max, coach), éditeur de configs sauvegardées, halo de finale. Mode bac à sable : tout débloqué, aucune écriture de stats lifetime, pas de gating de capacités. Boutons « Termine-moi » (sprint final à la demande) et enchaînement automatique en non-stop.
- **Portraits des coachs** — un portrait par coach dans le sélecteur (Carrière + Custom) et sur la carte du coach actif ; repli stylisé si l'image n'est pas dans le build.
- Phrases des coachs étoffées : Lina, Hélène, Jade, Morgan, Victoria, Nyx (FR + EN), avec des phrases colorées par branche de spécialisation et les phrases de progression du profil de capacités.

### Modifié
- Animation de la séance : glissement smooth entre positions + courbe d'anticipation des beats, curseur calé exactement sur le bip (plus de drift visible en haut du spectre BPM), crossfade entre modes et pulse de bordure synchro.
- Tuning carrière : moins de `lick` dans la pondération ; `hand` retiré des finales normales dès le niveau 4 (reste fallback ultime).

### Corrigé
- Curseur d'animation calé sur le 1ᵉʳ bip du step (et non plus en avance) ; pool de bips élargi pour les steps qui combinent deux samples.
- Pitch TTS de Jade ramené (1.76 → 1.38) et retrait des `~` parasites de ses phrases.

### Plateformes
- Android (APK signé, side-load) + Windows desktop (zip portable). Inchangé depuis v0.1.3.

## [0.1.3] — 2026-05-10
- Build desktop Windows (zip portable, voix Microsoft Julie via SAPI). Caméra des holds et notifications surprise désactivées sur Windows.
- Doc multi-plateforme (`docs/DEVELOPMENT.md`), durcissement de l'analyse statique, workflow CI (format / analyze / validation des assets / tests + jobs sécurité).

## [0.1.2] — 2026-05-09
- Premiers fonds visuels animés, livrés via le bucket R2 (assets binaires hors dépôt).
- Section « Mises à jour automatiques (Obtainium) » dans le README, note de provenance des assets visuels.

## [0.1.1] — 2026-05-08
- Correctifs i18n : pack d'ambiance, streak quotidien, surnoms qui suivent la locale.

## [0.1.0] — 2026-05-08
- Premier release public : coach vocal rythmique hors-ligne pour Android, adult gate 18+, onboarding, mode carrière + scénarios, badges, profil/réputation.

[Non publié]: https://github.com/bbstudioapp/beatbitch/compare/v0.7.1...develop
[0.7.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.7.1
[0.7.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.7.0
[0.6.2]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.6.2
[0.6.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.6.1
[0.6.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.6.0
[0.5.3]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.5.3
[0.5.2]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.5.2
[0.5.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.5.1
[0.5.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.5.0
[0.4.2]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.4.2
[0.4.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.4.1
[0.4.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.4.0
[0.3.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.3.0
[0.2.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.2.1
[0.2.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.2.0
[0.1.3]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.1.3
[0.1.2]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.1.2
[0.1.1]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.1.1
[0.1.0]: https://github.com/bbstudioapp/beatbitch/releases/tag/v0.1.0
