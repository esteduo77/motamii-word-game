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

## Documentation

- [Architecture initiale](docs/ARCHITECTURE.md)

## État actuel

**Étape 2 — direction artistique :** style voxel 3D et caméra troisième personne confirmés. Le moteur et la plateforme du premier prototype restent à choisir après validation des contraintes.
