# Pre-release history of the macOS app

This file is a record kept in the repository. It is not a changelog for a release: no release
notes, appcast or GitHub release is made from it.

The macOS app started from Melvynx's Agent Burn for macOS, version 0.1.13, a working app. This
file lists what changed from that app before the first AI Usage Radar release for macOS. Work
is on the `macos-app` branch. The aim is to match the Windows app (`apps/windows`), which is
the reference. The app version is still 0.1.13, Melvynx's; the first release's number is not
chosen yet.

Each part covers the work of one day. It has an English block and a French block, like
`apps/windows/CHANGELOG.md`.

## 2026-12-06 · Own identity and the look of the Windows app

#### English

### New
- The app is called AI Usage Radar, with the aquamarine radar icon of the Windows app (app, window, menu bar and About). Its About page links to this repository and says it is based on Agent Burn by Melvynx.
- It has its own identity, apart from Agent Burn: bundle dev.scarlabeboy.aiusageradar (the same as on Windows), data in ~/Library/Application Support/AI Usage Radar, its own background quota agent. Both apps can be installed side by side, and Agent Burn's data is not taken over.
- A test build (./build.sh --test) with its own bundle, settings, data folder and agent, named AI Usage Radar Test.
- Settings › Data › Renew the Claude Code sign-in, off by default as on Windows. While it is off, the app never renews or rewrites the Claude Code token.
- Warnings when the Claude Code or Codex sign-in is about to end or has ended, with the Windows texts and steps.

### Improvements
- The aquamarine of the Windows theme replaces Agent Burn's orange flame colour.
- Same icons as the Windows app: the Overview badge, the robot of By harness and Busiest agents (in both apps, in place of the flame), the card glyphs and their tints, and the official Hermes logo, rounded like the other logos.

### Fixes
- The app builds with the renamed ai-usage-radar-cli, passes it the AI_USAGE_RADAR_* variables, and finds its icon with Xcode 27's build engine.
- A test no longer writes to the real data folder; the quota collector is built for macOS 14 like the app.

### Removed
- Melvynx's logo, website and docs links.
- App updates: Sparkle is turned off until releases exist (the Settings section stays, greyed out).

#### Français

### Nouveautés
- L'app s'appelle AI Usage Radar, avec l'icône radar Aigue-marine de l'app Windows (app, fenêtre, barre des menus et À propos). Sa page À propos renvoie vers ce dépôt et dit qu'elle est basée sur Agent Burn de Melvynx.
- Elle a sa propre identité, séparée d'Agent Burn : identifiant dev.scarlabeboy.aiusageradar (le même que sous Windows), données dans ~/Library/Application Support/AI Usage Radar, son propre agent de quotas en arrière-plan. Les deux apps peuvent être installées côte à côte, et les données d'Agent Burn ne sont pas reprises.
- Une version de test (./build.sh --test) avec son propre identifiant, ses réglages, son dossier de données et son agent, nommée AI Usage Radar Test.
- Réglages › Data › Renouveler la connexion Claude Code, désactivé par défaut comme sous Windows. Tant qu'il est désactivé, l'app ne renouvelle ni ne réécrit jamais le jeton de Claude Code.
- Avertissements quand la connexion Claude Code ou Codex va expirer ou a expiré, avec les textes et la marche à suivre de Windows.

### Améliorations
- L'Aigue-marine du thème Windows remplace l'orange de la flamme d'Agent Burn.
- Mêmes icônes que l'app Windows : le badge de la Vue d'ensemble, le robot de By harness et de Busiest agents (dans les deux apps, à la place de la flamme), les glyphes des cartes et leurs teintes, et le logo officiel de Hermes, arrondi comme les autres logos.

### Corrections
- L'app se construit avec ai-usage-radar-cli renommé, lui passe les variables AI_USAGE_RADAR_*, et trouve son icône avec le moteur de build de Xcode 27.
- Un test n'écrit plus dans le vrai dossier de données ; le collecteur de quotas est construit pour macOS 14 comme l'app.

### Retiré
- Le logo de Melvynx et les liens vers son site et sa documentation.
- Les mises à jour de l'app : Sparkle est coupé tant qu'il n'y a pas de versions publiées (la section des Réglages reste, grisée).

## 2026-12-07 · Pages, quotas, side bar, settings, data files and other devices

#### English

### New
- Each model's pricing badge, the models table, the spend chart and the token breakdown, laid out like Windows.
- The Overview lists the detected plans (Codex and Claude Code, with the Windows names and prices) and shows the quota pills.
- The Daily use of the weekly quota charts for Codex and Claude Code, with the Windows colours, legend and tooltips. Codex's page has its two charts and its Subscription blocks.
- ‹ › in the 5-hour session and weekly panels to go back through past quota cycles. The collector also records Codex's 5-hour session.
- Codex Free (monthly quota, no session) and Claude Ultra (no session) are handled with the Windows rules.
- The side bar is rebuilt like Windows, with the page logo in the top bar and the harness logo on the quota card.
- Harnesses can be turned on and off, as on Windows.
- The menu bar shows the quota you choose, like the Windows tray icon.
- Settings laid out like the Windows app: Background, Data and the other tabs in its order. Offline mode, quota reading settings, and extra Claude Code and Codex folders, as on Windows. The collector can be paused from the app's settings.
- The app keeps the data files of the Windows app (daily-metrics.json, report-cache.json, with the source mac), so that a Windows PC can read this Mac as another device once the Windows app accepts that source.
- Other devices: the app shows the usage and cost of other computers from copies of their files put in a folder, like Windows 0.10.0: a Windows PC running AI Usage Radar, or a Hermes server or VM from a copy of its database. Side bar with All devices, Other devices and This Mac.

### Improvements
- The Windows tooltip everywhere.
- Reset to date works as on Windows: it starts at the current quota window, from the reset day, and is recomputed after the first quota reading.
- The quota banners, the idle session and the sign-in warnings (in yellow) match Windows.
- The quota rules of Windows: over-counts at the end of every cycle are dropped, forecasts wait for enough data (Cursor keeps its own rule).
- The CLI reads the Claude plan past a generic account tier, word by word, and accepts Ultra; plans are named as in the Windows app.

### Fixes
- The real SDK is stamped in the app, so macOS shows the current window style.
- The side bar keeps a fixed width.
- An old session meter is ignored in the session panel; a never-used harness has no side bar amount.
- One Overview report per period is kept.
- The full scan and the shared files stay sound when reads are forced or files are set aside; a file set aside is repaired.
- Device files: every token count is checked, links to this Mac's own files are refused, and files are checked when a device is set up.

### Removed
- The toolbar quota menu and the live check buttons.
- The Subscription economics block from Agent Burn, which was never finished (hidden, code kept).

#### Français

### Nouveautés
- Le badge de tarif de chaque modèle, le tableau des modèles, le graphique des dépenses et la répartition des tokens, disposés comme sous Windows.
- La Vue d'ensemble liste les forfaits détectés (Codex et Claude Code, avec les noms et prix de Windows) et affiche les pastilles de quota.
- Les graphiques Daily use of the weekly quota pour Codex et Claude Code, avec les couleurs, la légende et les bulles de Windows. La page Codex a ses deux graphiques et ses blocs Subscription.
- ‹ › dans les panneaux session 5 h et semaine pour revenir sur les cycles de quota passés. Le collecteur enregistre aussi la session 5 h de Codex.
- Codex Free (quota mensuel, sans session) et Claude Ultra (sans session) sont gérés avec les règles de Windows.
- La barre latérale est refaite comme sous Windows, avec le logo de la page dans la barre du haut et le logo du harness sur la carte de quota.
- Les harness peuvent être activés et désactivés, comme sous Windows.
- La barre des menus affiche le quota choisi, comme l'icône de la zone de notification de Windows.
- Réglages disposés comme dans l'app Windows : Background, Data et les autres onglets dans son ordre. Mode hors ligne, réglages de lecture des quotas, et dossiers Claude Code et Codex supplémentaires, comme sous Windows. Le collecteur peut être mis en pause depuis les réglages de l'app.
- L'app tient les fichiers de données de l'app Windows (daily-metrics.json, report-cache.json, avec la source mac), pour qu'un PC Windows puisse lire ce Mac comme un autre appareil, une fois que l'app Windows acceptera cette source.
- Autres appareils : l'app affiche l'usage et le coût d'autres ordinateurs à partir de copies de leurs fichiers déposées dans un dossier, comme Windows 0.10.0 : un PC Windows avec AI Usage Radar, ou un serveur ou une VM Hermes à partir d'une copie de sa base. Barre latérale avec All devices, Other devices et This Mac.

### Améliorations
- L'infobulle de Windows partout.
- Reset to date fonctionne comme sous Windows : il part de la fenêtre de quota actuelle, depuis le jour du reset, et est recalculé après la première lecture des quotas.
- Les bandeaux de quota, la session au repos et les avertissements de connexion (en jaune) sont ceux de Windows.
- Les règles de quota de Windows : les sur-comptages en fin de chaque cycle sont retirés, les prévisions attendent assez de données (Cursor garde sa propre règle).
- Le CLI lit le forfait Claude au-delà d'un palier de compte générique, mot par mot, et accepte Ultra ; les forfaits sont nommés comme dans l'app Windows.

### Corrections
- Le vrai SDK est inscrit dans l'app, pour que macOS affiche le style de fenêtre actuel.
- La barre latérale garde une largeur fixe.
- Un ancien compteur de session est ignoré dans le panneau session ; un harness jamais utilisé n'a pas de montant dans la barre latérale.
- Un seul rapport de Vue d'ensemble est gardé par période.
- Le scan complet et les fichiers partagés restent cohérents quand une lecture est forcée ou qu'un fichier est mis de côté ; un fichier mis de côté est réparé.
- Fichiers des appareils : chaque nombre de tokens est vérifié, les liens vers les propres fichiers de ce Mac sont refusés, et les fichiers sont vérifiés à l'ajout d'un appareil.

### Retiré
- Le menu de quota de la barre d'outils et les boutons de lecture en direct.
- Le bloc Subscription economics d'Agent Burn, jamais terminé (masqué, code gardé).

## 2026-12-08 · Page notices, Hermes reads, window layout, status bar, theme and language

#### English

### New
- Settings › General › Theme, as on Windows: System (the default, which follows macOS), Dark or Light, for every window of the app.
- Settings › General › Colors: the six colour themes of the Windows app (Aquamarine, the default, Amber, Emerald, Amethyst, Ruby and Graphite), each shown by its logo. The theme colours the accent, the chosen page and device, the title icons of the spend, chart and By harness cards, the pricing badges, the first and fourth series of the Codex weekly quota chart, the daily chart outside a harness page, the Overview badge, the icons of the Settings tabs, and the GitHub repository button (filled, as on Windows) and links of About, in light and dark mode. It applies at once, without losing what is chosen on the page.
- Settings › General › Language, as on Windows: Français or English, macOS's language until one is chosen. Amounts, dates, percentages and token counts follow it at once ("4 719,80 $US", "11,88 Md", "94 %" in French), except in the menu bar, which keeps "28%" to save room.
- Settings in French: every tab, with the Windows app's French texts where the English is the same.
- The side bar, the toolbar and its periods, the page title, the status bar, the menu bar and its popover frame, the Usage menu and "Check for Updates…" in French. The app declares French, so macOS's own menus (About, Settings…, Edit, Window, Help…) are in French on a Mac in French: they follow macOS's language, not the app's.
- The pages in French: the Overview, the harness pages and the menu bar's tabs, with their cards, the models table, the pricing badges and the spend chart's controls. Then the quotas: the quota cards and their verdicts, the subscription card, the Claude Code, Codex and Cursor account cards, the sign-in alerts (notices and side bar), the device copy notices, the quota chart's range menu, and durations in days written "5 j 6 h" as on Windows. Then the charts (the quota chart's labels, series and help, the daily use of the weekly quota with its surfaces as on Windows) and the app's error messages, which follow a language change at once. Messages from macOS or from the CLI that the app does not know stay as they come.
- The app's logo takes the colour theme's colour, as on Windows: in the Dock while the app runs, the menu bar, the menu bar popover and About. The Finder and Launchpad keep the Aquamarine icon, as the exe keeps its blue one on Windows.
- Page notices like Windows: device copy problems in orange, the Claude Code and Codex sign-in alerts at the top of the page, report errors in red.
- A device's copy notice is shown on the pages of its harnesses, and on the Overview.

### Improvements
- The window cannot be made narrower than its content, and the side bar is narrower (Mac only).
- By harness is laid out as on Windows, with a thin scroll bar; the side bar has the same thin bar. The page keeps the standard macOS scroll bar.
- Chart legends wrap onto several lines and cut names that are too long, as on Windows.
- The status bar works as on Windows: a dot for the state of the reading, "Updated at … · … ago (next in … min)" or the failed read in red, an Offline tag, and the version. The menu bar popover shows the same and keeps its ⟳; a text too long for it ends with "…" and is shown whole in its tooltip.
- ⟳ in the toolbar shows "…" and is greyed out while usage is read, and ⌘R does nothing until the reading ends; ⇧⌘R still reads the quotas.
- The app has its own version, 0.9.0, shown without a build number ("v0.9.0"); macOS and update checks read the same number.
- The release build is for Apple Silicon only and signed ad hoc, without an Apple Developer ID or notarization.
- Updates are wired again, with the app's own signing key: Sparkle reads the signed feed of the GitHub releases, checks each update's signature before opening it, checks automatically by default as on Windows, and checks nothing in offline mode. No version is published yet; the test app has no feed.
- `release.sh` publishes a version for this repository: its GitHub release, never marked latest, and the signed feed, with the notes of `CHANGELOG.md` in English and French. A test update of the test app from a local feed went through: notes in the app's language, then the update installed and the app relaunched in the new version.
- A language chosen in Settings is also the app's preferred language: update notes come in it, and macOS's own menus follow it from the next launch. Until one is chosen, a language set for the app in System Settings is kept.

### Fixes
- A refused Claude sign-in is said in the menu bar popover too, and the alert ends once a newer quota reading is collected.
- Reads of a removed device are dropped; a Hermes read that is no longer wanted does not run the CLI; old Hermes copies are swept after 24 hours.
- The spend chart is computed once per frame, so it no longer lags with All devices.
- Codex Free's monthly quota is shown as monthly, not weekly, in the menu bar popover, on the dashboard and in the quota tooltips.
- When macOS refuses the background quota collection switch, the error names that switch, not launch at login.
- The window's minimum width is 1,077 pt in every language, so the Overview in French is no longer cut on both sides at that width.
- The share bars of the models table all start at the same place, whatever the percentage beside them.
- The side bar's device names take the room up to their spend: "Tous les appareils" and "Autres appareils" are no longer cut.
- The background quota agent is off until turned on in Settings › Background, like Launch at login: it is no longer registered at first launch.
- The test app keeps the CLI's cache apart from the installed app's.
- Claude plan: when a Claude Code profile is signed in to an account without a plan (Team), its plan is no longer taken from another profile's account.

#### Français

### Nouveautés
- Réglages › Général › Thème, comme sous Windows : Système (par défaut, qui suit macOS), Sombre ou Clair, pour toutes les fenêtres de l'app.
- Réglages › Général › Couleurs : les six thèmes de couleur de l'app Windows (Aigue-marine, par défaut, Ambre, Émeraude, Améthyste, Rubis et Graphite), chacun montré par son logo. Le thème colore l'accent, la page et l'appareil choisis, les icônes de titre des cartes de dépenses, de graphique et Par harness, les badges de tarif, la 1re et la 4e série du graphique du quota hebdomadaire de Codex, le graphique quotidien hors page de harness, le badge de la Vue d'ensemble, les icônes des onglets des Réglages, ainsi que le bouton Dépôt GitHub (plein, comme sous Windows) et les liens de À propos, en clair et en sombre. Il s'applique tout de suite, sans perdre ce qui est choisi sur la page.
- Réglages › Général › Langue, comme sous Windows : Français ou English, la langue de macOS tant qu'aucune n'est choisie. Les montants, dates, pourcentages et nombres de tokens la suivent tout de suite (« 4 719,80 $US », « 11,88 Md », « 94 % » en français), sauf la barre des menus, qui garde « 28% » pour gagner de la place.
- Les Réglages en français : tous les onglets, avec les textes français de l'app Windows là où l'anglais est le même.
- La barre latérale, la barre d'outils et ses périodes, le titre de page, la barre d'état, la barre des menus et le cadre de sa fenêtre, le menu Usage et « Rechercher les mises à jour… » en français. L'app déclare le français : les menus de macOS (À propos, Réglages…, Édition, Fenêtre, Aide…) sont en français sur un Mac en français ; ils suivent la langue de macOS, pas celle de l'app.
- Les pages en français : la Vue d'ensemble, les pages des harness et les onglets de la fenêtre de la barre des menus, avec leurs cartes, le tableau des modèles, les badges de tarif et les commandes du graphique des dépenses. Puis les quotas : les cartes de quota et leurs verdicts, la carte d'abonnement, les cartes de compte de Claude Code, Codex et Cursor, les alertes de connexion (bandeaux et barre latérale), les bandeaux de copie des appareils, le menu de plage du graphique de quota, et les durées en jours écrites « 5 j 6 h » comme sous Windows. Puis les graphiques (libellés, séries et aide du graphique de quota, utilisation quotidienne du quota hebdomadaire avec ses surfaces comme sous Windows) et les messages d'erreur de l'app, qui suivent tout de suite un changement de langue. Les messages de macOS ou du CLI que l'app ne connaît pas restent tels quels.
- Le logo de l'app prend la couleur du thème, comme sous Windows : dans le Dock pendant que l'app tourne, la barre des menus, la fenêtre de la barre des menus et À propos. Le Finder et le Launchpad gardent l'icône Aigue-marine, comme l'exe garde son icône bleue sous Windows.
- Bandeaux de page comme sous Windows : problèmes de copie d'un appareil en orange, alertes de connexion Claude Code et Codex en haut de la page, erreurs de rapport en rouge.
- Le bandeau de copie d'un appareil s'affiche sur les pages de ses harness, et sur la Vue d'ensemble.

### Améliorations
- La fenêtre ne peut plus être plus étroite que son contenu, et la barre latérale est plus étroite (Mac seulement).
- Par harness est disposé comme sous Windows, avec une barre de défilement fine ; la barre latérale a la même barre fine. La page garde la barre de défilement standard de macOS.
- Les légendes des graphiques passent à la ligne et coupent les noms trop longs, comme sous Windows.
- La barre d'état fonctionne comme sous Windows : un point pour l'état de la lecture, « Updated at … · … ago (next in … min) » ou la lecture échouée en rouge, une pastille Offline, et la version. La fenêtre de la barre des menus affiche la même chose et garde son ⟳ ; un texte trop long pour elle finit par « … » et s'affiche en entier dans son infobulle.
- ⟳ dans la barre d'outils affiche « … » et est grisé pendant la lecture de l'usage, et ⌘R ne fait rien tant que la lecture n'est pas finie ; ⇧⌘R lit toujours les quotas.
- L'app a sa propre version, 0.9.0, affichée sans numéro de build (« v0.9.0 ») ; macOS et la recherche de mises à jour lisent le même numéro.
- La version publiée est construite pour Apple Silicon seulement et signée localement (ad hoc), sans Developer ID d'Apple ni notarisation.
- Les mises à jour sont rebranchées, avec la clé de signature de l'app : Sparkle lit le flux signé des versions publiées sur GitHub, vérifie la signature de chaque mise à jour avant de l'ouvrir, cherche automatiquement par défaut comme sous Windows, et ne cherche rien en mode hors ligne. Aucune version n'est encore publiée ; l'app de test n'a pas de flux.
- `release.sh` publie une version pour ce dépôt : sa release GitHub, jamais marquée « latest », et le flux signé, avec les notes de `CHANGELOG.md` en anglais et en français. Une mise à jour d'essai de l'app de test depuis un flux local a fonctionné : notes dans la langue de l'app, puis mise à jour installée et app relancée dans la nouvelle version.
- Une langue choisie dans les Réglages est aussi la langue préférée de l'app : les notes de mise à jour arrivent dans cette langue, et les menus de macOS la suivent dès le lancement suivant. Tant qu'aucune n'est choisie, une langue réglée pour l'app dans les Réglages Système est gardée.

### Corrections
- Une connexion Claude refusée est aussi signalée dans la fenêtre de la barre des menus, et l'alerte s'arrête dès qu'une lecture de quota plus récente est collectée.
- Les lectures d'un appareil retiré sont abandonnées ; une lecture Hermes qui n'est plus voulue ne lance pas le CLI ; les anciennes copies Hermes sont effacées après 24 heures.
- Le graphique des dépenses est calculé une fois par image : il ne rame plus avec All devices.
- Le quota mensuel de Codex gratuit apparaît comme mensuel, et non hebdomadaire, dans la fenêtre de la barre des menus, sur le tableau de bord et dans les infobulles du quota.
- Quand macOS refuse l'interrupteur du relevé des quotas en arrière-plan, l'erreur parle de ce relevé, et non de l'ouverture à la connexion.
- La largeur minimale de la fenêtre est de 1 077 pt dans toutes les langues : la Vue d'ensemble en français n'est plus coupée des deux côtés à cette largeur.
- Les barres de part du tableau des modèles commencent toutes au même endroit, quel que soit le pourcentage à côté.
- Les noms des appareils de la barre latérale prennent la place jusqu'à leur montant : « Tous les appareils » et « Autres appareils » ne sont plus coupés.
- L'agent de relevé des quotas en arrière-plan reste désactivé tant qu'il n'est pas activé dans Réglages › Arrière-plan, comme l'ouverture à la connexion : il n'est plus inscrit au premier lancement.
- L'app de test garde le cache du CLI à part de celui de l'app installée.
- Forfait Claude : quand un profil Claude Code est connecté à un compte sans forfait (Team), son forfait n'est plus pris dans le compte d'un autre profil.
