# Motamii

Motamii est un jeu social multijoueur en 3D construit autour d'une planète composée de grandes régions climatiques et d'îles flottantes personnalisables. Les joueurs pourront créer une île avec leurs amis, construire avec des blocs et des objets, explorer, rencontrer d'autres joueurs et découvrir un monde dont la météo et la lumière évoluent.

## Vision

- **Monde 3D partagé** : planète sans relief marqué, divisée en régions Nord, Sud, Est et Ouest.
- **Îles flottantes vivantes** : îles personnalisables qui dérivent et peuvent se rapprocher ou entrer en collision selon des règles de jeu sûres.
- **Construction créative** : blocs de terrain, bâtiments, mobilier, végétation, décorations et matériaux.
- **Ambiance dynamique** : climats régionaux, météo, saisons éventuelles et cycle jour/nuit.
- **Jeu social** : amis, visites, activités et interactions entre joueurs et îles.
- **Multi-plateforme** : PC, mobiles et consoles.

## Direction artistique confirmée

- **Style graphique** : 3D en blocs (univers voxel).
- **Caméra** : troisième personne, permettant de voir le personnage dans le monde.
- **Direction à affiner** : formes, palette de couleurs, proportions des personnages et niveau de détail seront définis avec le prototype.

## Ambition en matière d'échelle

La vision à long terme vise jusqu'à **4 milliards de comptes inscrits** et étudie une capacité théorique pouvant aller jusqu'à **4 milliards de connexions simultanées**. Ce sont deux objectifs différents. Le second n'est ni une capacité disponible aujourd'hui ni une promesse : il nécessiterait une infrastructure mondiale massive, des années d'ingénierie, des tests et des moyens considérables.

Motamii sera développé progressivement : une petite expérience jouable, puis des tests multijoueurs limités, avant toute montée en charge. L'architecture devra permettre le partitionnement par régions, mondes et zones, sans supposer qu'un serveur unique héberge tous les joueurs.

## Développement

Le projet avance par étapes documentées.

1. Vision, périmètre et architecture initiale.
2. Direction artistique et choix de caméra. **Choix confirmés : 3D en blocs et troisième personne.**
3. Prototype 3D jouable sur une plateforme de développement.
4. Première île : déplacement, caméra et environnement.
5. Construction avec quelques blocs et objets.
6. Sauvegarde et chargement d'une île.
7. Première session multijoueur limitée.
8. Régions, météo et cycle jour/nuit.
9. Social, catalogue et outils de création.
10. Adaptation mobile et consoles, puis optimisation.
11. Tests de charge et déploiement progressif.

## Prototype web et compte Motamii

Une scène 3D jouable est disponible dans `index.html` : île flottante en blocs, personnage à la troisième personne, caméra orientable au toucher, joystick virtuel et bouton de saut. Le prototype utilise Three.js chargé depuis un CDN et vise notamment Safari sur iPad.

Le prototype intègre désormais un compte Supabase Auth sur le projet central Motamii :
- création de compte par pseudonyme, e-mail et mot de passe ;
- connexion et déconnexion ;
- restauration de session ;
- demande de réinitialisation et choix d'un nouveau mot de passe ;
- lecture et modification du profil partagé `motamii_profiles` (après application de la migration centrale) ;
- salons multijoueurs et sauvegarde d'île liés à l'identifiant Auth.

La connexion utilise le même projet Supabase central que Studio. Le profil commun dépend de la migration `motamii_profiles` préparée dans le dépôt Studio ; tant qu'elle n'est pas appliquée, l'interface indique que la synchronisation du profil n'est pas encore disponible. Le partage du même compte ne fournit pas à lui seul un SSO automatique entre domaines.

Pour l'essayer, ouvre le dépôt sur GitHub et lance la page via un hébergement statique compatible (par exemple GitHub Pages, après activation dans les paramètres du dépôt). Une connexion Internet est nécessaire pour charger Three.js et Supabase.

## Documentation

- [Architecture initiale](docs/ARCHITECTURE.md)
- [Catalogue de blocs](docs/BLOCK_CATALOG.md)
- [Base de données Supabase](docs/DATABASE.md) et migration `supabase/migrations/`

## État actuel

**Prototype web jouable (`index.html`)** : île 3D en blocs, construction, inventaire, météo réelle via les routes `api/` (`global-weather`, `storm-forecast`, `boat-weather`), bateau, compte Supabase, salons multijoueurs, monde partagé, carte des îles, amis, invitations, chat protégé (phrases rapides, filtre, signalement) et modération (sanctions, contestations).

Fait dans cette passe : migration SQL complète du jeu, correction de la porte coulissante (matériau inexistant qui faisait planter la pose), signalement par liste de motifs au lieu d'une saisie libre, variable de météo déclarée explicitement, identifiant HTML dupliqué corrigé.

Reste à faire :
- appliquer la migration sur un projet Supabase de test et jouer un parcours complet à deux comptes ;
- fournir le processus de validation de l'accord parental (`consent_status = 'approved'`) ;
- tester et optimiser sur iPad ;
- les ambitions de la feuille de route (moteur natif, consoles, très grande échelle) restent des étapes futures.
