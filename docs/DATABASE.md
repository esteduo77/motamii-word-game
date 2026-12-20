# Base de données Supabase du jeu

Le prototype `index.html` utilise le projet Supabase central Motamii. Le schéma du jeu est dans
`supabase/migrations/20261220090000_motamii_game_schema.sql`. Il a été **reconstitué à partir des appels
du client** (tables, colonnes, RPC, canaux Realtime) puis testé sur un PostgreSQL local avec un scénario
multi-comptes (voir « Vérification »).

## Avant de l'appliquer

- Le script est idempotent (`create ... if not exists`, `drop policy if exists`).
- Il ne crée pas `public.motamii_profiles` : cette table vient de la migration du dépôt Studio.
- Si le projet central contient déjà des tables `motamii_*` créées à la main, **compare d'abord** :
  `create table if not exists` ne corrige pas une table existante, mais les politiques RLS, triggers et
  fonctions seront, eux, remplacés. Applique d'abord sur une branche ou un projet de test.
- Durées de sanction par défaut (à ajuster dans `motamii_report_apply_resolution`) :
  avertissement 7 jours, restriction du chat 24 h, suspension 7 jours.
- Limite de débit du chat côté serveur : 2 secondes minimum (le réglage 2/5/10 s de l'interface est un
  confort côté client).

## Tables

| Table | Rôle |
|---|---|
| `motamii_safety_profiles` | Tranche d'âge et accord parental ; un mineur n'a accès au social qu'avec `consent_status = 'approved'` |
| `motamii_moderators` | Comptes modérateurs |
| `motamii_friendships` | Demandes et amitiés (une paire unique, quel que soit le sens) |
| `motamii_user_blocks` | Blocages (privés) ; un blocage supprime l'amitié et les invitations en attente |
| `motamii_game_rooms` / `_members` | Salons (code de 6 signes) et leurs membres actifs |
| `motamii_game_room_events` | Instantanés `world_snapshot` du monde partagé (5 derniers conservés) |
| `motamii_player_islands` | Sauvegarde privée de l'île d'un joueur |
| `motamii_world_island_directory` | Carte publique des îles, alimentée par trigger |
| `motamii_chat_messages` | Phrases rapides (publiques dans le salon) et messages libres (entre amis) |
| `motamii_chat_reports`, `_user_sanctions`, `_sanction_appeals` | Signalements, sanctions, contestations |
| `motamii_room_invitations` | Invitations de salon entre amis |

## Fonctions RPC

`motamii_create_game_room`, `motamii_join_game_room`, `motamii_leave_game_room`,
`motamii_publish_room_snapshot` (verrou optimiste par révision : réponse `accepted` + `revision`, ou refus
avec l'instantané courant).

## Sécurité

- RLS activée sur toutes les tables ; les écritures sensibles passent par des RPC ou des triggers.
- Le serveur impose le nom d'expéditeur (chat, invitations) : un client ne peut pas usurper un nom.
- Le canal Realtime privé `motamii-room:<id>` est réservé aux membres actifs du salon.
- L'accord parental ne peut pas être auto-approuvé : seule la clé de service peut passer `consent_status`
  à `approved`. **Il reste à fournir le processus de validation parentale** (e-mail ou tableau de bord
  du service), il n'existe pas dans le dépôt.
- Les comptes modérateurs s'ajoutent à la main dans `motamii_moderators` (SQL ou service).

## Vérification

Scénario testé sur PostgreSQL local (rôles `anon`/`authenticated` simulés) : création et capacité des
salons, refus des mineurs sans accord, chat et limite de débit, amitiés et blocages, conflit de révision du
monde partagé, carte des îles, invitations, signalement → sanction → contestation → levée, canal Realtime.
Cet environnement n'est pas Supabase : un essai sur un projet de test reste nécessaire.
