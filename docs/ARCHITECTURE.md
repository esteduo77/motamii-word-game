# Architecture initiale de Motamii

> Document de cadrage évolutif. Cette architecture décrit une direction et des sujets à valider, pas une infrastructure déjà construite ni une capacité garantie.

## 1. Contraintes confirmées

- Jeu en 3D.
- Cibles : PC, mobiles et consoles.
- Style graphique confirmé : 3D en blocs (univers voxel).
- Caméra confirmée : troisième personne.
- Monde social persistant avec îles flottantes personnalisables.
- Météo, régions climatiques et cycle jour/nuit.
- Ambition : 4 milliards de comptes inscrits et étude d'une capacité allant jusqu'à 4 milliards de connexions simultanées.

Les consoles impliquent des kits de développement, des validations éditeur et des contraintes de publication spécifiques. La prise en charge de chaque plateforme devra être vérifiée séparément.

## 2. Principe fondamental : ne pas créer un serveur géant

Aucun serveur unique ne peut raisonnablement simuler et transmettre l'état d'un monde contenant tous les joueurs. Motamii devra répartir le travail entre services et instances de jeu indépendants.

Vue logique :

```text
Clients PC / mobile / console
            |
     Passerelle régionale
            |
  Authentification et services de compte
            |
  Répertoire des mondes et des îles
            |
  Répartition vers régions / mondes / zones
            |
  Serveurs de simulation autoritaires
            |
  Persistance, événements et stockage
```

## 3. Composants envisagés

- **Client 3D** : rendu, interface, commandes et prédiction visuelle. Le client ne décide jamais seul des résultats importants.
- **Authentification et comptes** : identité, sessions, sécurité et paramètres.
- **Service social** : amis, groupes, invitations et présence.
- **Répertoire des îles** : propriétaire, membres, emplacement logique et état persistant.
- **Simulation de jeu** : serveurs autoritaires qui valident les déplacements, constructions et interactions.
- **Routage régional** : connecte le joueur à la région et à l'instance adaptées.
- **Persistance** : sauvegarde des îles, inventaires et progression.
- **Services de contenu** : catalogue d'objets, blocs, matériaux et versions de contenu.
- **Observabilité** : métriques, journaux, alertes et outils d'administration.

Ces composants peuvent commencer comme un petit nombre de services simples. Il ne faut pas construire une architecture complexe de microservices avant d'en avoir besoin.

## 4. Répartition du monde

La planète sera organisée en régions logiques. Chaque région pourra contenir plusieurs mondes ou grappes d'îles, elles-mêmes réparties en zones de simulation.

- Un **monde** regroupe un ensemble cohérent d'îles et de joueurs.
- Une **zone** ne simule que les entités pertinentes dans son périmètre.
- La **gestion d'intérêt** limite les mises à jour réseau aux objets utiles pour chaque joueur.
- Les **îles persistantes** peuvent être chargées dans une instance lorsqu'elles sont visitées, puis sauvegardées et déchargées.
- Les passages entre zones et régions devront être gérés sans perdre la session du joueur.

La dérive et les collisions d'îles seront d'abord simulées dans un petit espace de jeu contrôlé. Les règles de propriété, de consentement et de protection des constructions devront être définies avant d'autoriser des collisions entre îles de joueurs.

## 5. Direction visuelle et caméra

Le jeu adopte une esthétique **3D en blocs / voxel**. Le monde, les îles, les bâtiments et les objets utiliseront une géométrie construite à partir de volumes cubiques ou d'éléments modulaires compatibles avec cette esthétique.

La caméra sera en **troisième personne** : le personnage reste visible pendant les déplacements et les activités de construction et d'exploration.

Points à prototyper avant de figer les règles graphiques :
- taille d'un bloc et unités du monde ;
- niveau de détail et distance d'affichage ;
- palette et lisibilité des matériaux ;
- proportions du personnage et animations ;
- comportement de la caméra (distance, rotation, obstacles et contrôles tactiles).

## 6. Choix technologiques à évaluer

**Moteur 3D candidat : Unreal Engine 5.** Il offre des outils 3D avancés et des possibilités multi-plateformes, mais son coût de performance sur mobiles, la taille des builds et les exigences des consoles doivent être testés. Godot et Unity restent des alternatives à comparer sur un prototype minimal si les contraintes multiplateformes l'exigent.

**Serveur :** simulation autoritaire indépendante du rendu client. Le langage, le moteur serveur et le protocole réseau seront choisis après un test technique.

**Données :** base relationnelle pour les données transactionnelles, stockage objet pour les sauvegardes volumineuses et cache pour les données temporaires. Le choix des produits précis attendra les besoins mesurés.

**Infrastructure :** déploiement multi-région à terme, automatisation, supervision et capacité à ajouter ou retirer des instances. Aucun fournisseur cloud n'est choisi à ce stade.

## 7. Échelle : objectifs et réalité

Il faut distinguer :
- **Comptes inscrits** : nombre total de comptes enregistrés au fil du temps.
- **Joueurs simultanés** : nombre de personnes connectées au même moment.
- **Joueurs par zone** : nombre de personnes qu'une instance peut simuler avec une qualité acceptable.

La capacité réelle dépendra de la densité de joueurs, de la fréquence des mises à jour, des objets visibles, du trafic réseau, des sauvegardes, de la sécurité et du budget. Les chiffres seront établis par des tests de charge progressifs, pas par une estimation théorique seule.

## 8. Sécurité et fiabilité dès le départ

- Validation côté serveur des actions importantes.
- Limitation de débit et protections contre les abus.
- Autorisations pour visiter et modifier une île.
- Sauvegardes et procédures de restauration.
- Journaux et alertes sans exposer de données personnelles.
- Modération et outils de signalement adaptés à un jeu social.

## 9. Étapes techniques

1. **Cadrage** : confirmer la boucle de jeu, le style visuel et les plateformes prioritaires pour le premier prototype.
2. **Prototype local 3D** : planète simple, une île, caméra et déplacement.
3. **Construction** : placer, retirer et sauvegarder quelques blocs.
4. **Multijoueur de laboratoire** : deux à quelques joueurs sur un serveur autoritaire.
5. **Persistance et social** : comptes de test, îles sauvegardées, invitations.
6. **Simulation à zones** : chargement/déchargement, visibilité et transitions.
7. **Ambiances** : régions, météo et cycle jour/nuit.
8. **Adaptation plateformes** : commandes, interface, performances et validations.
9. **Montée en charge** : tests reproductibles à chaque palier, puis expansion régionale.

## 10. Décisions encore ouvertes

- Taille d'une session de jeu initiale.
- Règles de propriété, de partage et de collision des îles.
- Plateforme cible du tout premier prototype.
- Moteur final et technologies serveur, après comparaison pratique.
