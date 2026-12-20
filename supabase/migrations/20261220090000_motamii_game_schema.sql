-- =====================================================================
-- Motamii (jeu 3D) : schéma Supabase du prototype web
--
-- Reconstitué à partir des appels de index.html (tables, colonnes, RPC,
-- canaux Realtime). Le script est idempotent : il peut être relancé sans
-- erreur. Il NE crée PAS public.motamii_profiles (migration du dépôt
-- Studio, projet Supabase central partagé).
--
-- Avant de l'appliquer sur une base qui contient déjà des tables
-- motamii_*, comparer avec le schéma existant (voir docs/DATABASE.md).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------

-- Âge déclaré et accord parental. Les comptes mineurs restent verrouillés
-- (aucune fonction sociale) tant que consent_status n'est pas 'approved'.
create table if not exists public.motamii_safety_profiles (
  user_id        uuid primary key references auth.users(id) on delete cascade,
  age_band       text not null check (age_band in ('under_13','13_15','16_17','18_plus')),
  consent_status text not null default 'pending'
                 check (consent_status in ('not_required','pending','approved','rejected')),
  parent_email   text check (parent_email is null or length(parent_email) <= 254),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint motamii_safety_consent_matches_age check (
    (age_band <> '18_plus' and consent_status in ('pending','approved','rejected'))
    or (age_band = '18_plus' and consent_status = 'not_required' and parent_email is null)
  )
);

create table if not exists public.motamii_moderators (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  role       text not null default 'moderator',
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.motamii_friendships (
  id           uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending','accepted')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  check (requester_id <> addressee_id)
);
create unique index if not exists motamii_friendships_pair_uq
  on public.motamii_friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));
create index if not exists motamii_friendships_addressee_idx
  on public.motamii_friendships (addressee_id, status);

create table if not exists public.motamii_user_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table if not exists public.motamii_game_rooms (
  id          uuid primary key default gen_random_uuid(),
  app_id      text not null check (length(app_id) between 1 and 64),
  room_code   text not null unique check (room_code ~ '^[A-Z0-9]{6}$'),
  room_name   text not null check (length(room_name) between 1 and 40),
  owner_id    uuid not null references auth.users(id) on delete cascade,
  max_players integer not null default 8 check (max_players between 2 and 16),
  created_at  timestamptz not null default now()
);

create table if not exists public.motamii_game_room_members (
  room_id   uuid not null references public.motamii_game_rooms(id) on delete cascade,
  user_id   uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  left_at   timestamptz,
  primary key (room_id, user_id)
);
create index if not exists motamii_room_members_user_idx
  on public.motamii_game_room_members (user_id) where left_at is null;

-- Journal d'événements d'un salon. Aujourd'hui : instantanés 'world_snapshot'
-- (payload = {snapshot, revision, sender_id}).
create table if not exists public.motamii_game_room_events (
  id         bigint generated always as identity primary key,
  room_id    uuid not null references public.motamii_game_rooms(id) on delete cascade,
  user_id    uuid references auth.users(id) on delete set null,
  event_name text not null check (length(event_name) between 1 and 64),
  payload    jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default clock_timestamp()
);
create index if not exists motamii_room_events_latest_idx
  on public.motamii_game_room_events (room_id, event_name, id desc);

-- Île personnelle d'un joueur (une par compte).
create table if not exists public.motamii_player_islands (
  user_id         uuid primary key references auth.users(id) on delete cascade,
  room_id         uuid references public.motamii_game_rooms(id) on delete set null,
  latitude        double precision check (latitude is null or latitude between -1.5708 and 1.5708),
  longitude       double precision check (longitude is null or longitude between 0 and 6.2832),
  island_snapshot jsonb not null check (pg_column_size(island_snapshot) <= 4194304),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

-- Carte publique des îles (alimentée par trigger depuis motamii_player_islands).
create table if not exists public.motamii_world_island_directory (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid not null unique references auth.users(id) on delete cascade,
  nickname     text not null default 'Joueur Motamii',
  latitude     double precision not null,
  longitude    double precision not null,
  island_build jsonb,
  updated_at   timestamptz not null default now(),
  last_seen_at timestamptz
);

create table if not exists public.motamii_chat_messages (
  id           uuid primary key default gen_random_uuid(),
  room_id      uuid not null references public.motamii_game_rooms(id) on delete cascade,
  sender_id    uuid not null references auth.users(id) on delete cascade,
  sender_name  text not null default 'Joueur Motamii',
  message_type text not null check (message_type in ('quick','free')),
  phrase_key   text check (phrase_key is null or length(phrase_key) <= 40),
  recipient_id uuid references auth.users(id) on delete cascade,
  body         text check (body is null or length(body) between 1 and 300),
  created_at   timestamptz not null default clock_timestamp(),
  constraint motamii_chat_shape check (
    (message_type = 'quick' and phrase_key is not null and recipient_id is null and body is null)
    or (message_type = 'free' and body is not null and recipient_id is not null and phrase_key is null)
  )
);
create index if not exists motamii_chat_room_idx on public.motamii_chat_messages (room_id, created_at);
create index if not exists motamii_chat_sender_idx on public.motamii_chat_messages (sender_id, created_at desc);

create table if not exists public.motamii_chat_reports (
  id               uuid primary key default gen_random_uuid(),
  reporter_id      uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid not null references auth.users(id) on delete cascade,
  room_id          uuid references public.motamii_game_rooms(id) on delete set null,
  reason           text not null check (reason in ('insult','harassment','spam','personal_info','other')),
  excerpt          text check (excerpt is null or length(excerpt) <= 180),
  status           text not null default 'pending'
                   check (status in ('pending','under_review','action_taken','dismissed')),
  resolution       text check (resolution is null or resolution in
                   ('warning','temporary_restriction','account_suspension','no_violation')),
  moderator_note   text check (moderator_note is null or length(moderator_note) <= 1000),
  moderator_id     uuid references auth.users(id) on delete set null,
  created_at       timestamptz not null default now(),
  reviewed_at      timestamptz,
  check (reporter_id <> reported_user_id)
);
create index if not exists motamii_chat_reports_status_idx on public.motamii_chat_reports (status, created_at desc);

create table if not exists public.motamii_user_sanctions (
  id               uuid primary key default gen_random_uuid(),
  user_id          uuid not null references auth.users(id) on delete cascade,
  sanction_type    text not null check (sanction_type in ('warning','chat_restriction','account_suspension')),
  reason           text,
  active           boolean not null default true,
  starts_at        timestamptz not null default now(),
  expires_at       timestamptz,
  created_by       uuid references auth.users(id) on delete set null,
  source_report_id uuid references public.motamii_chat_reports(id) on delete set null,
  created_at       timestamptz not null default now()
);
create index if not exists motamii_sanctions_user_idx on public.motamii_user_sanctions (user_id) where active;

-- Une seule contestation par sanction (le client gère l'erreur 23505).
create table if not exists public.motamii_sanction_appeals (
  id             uuid primary key default gen_random_uuid(),
  sanction_id    uuid not null unique references public.motamii_user_sanctions(id) on delete cascade,
  user_id        uuid not null references auth.users(id) on delete cascade,
  message        text not null check (length(message) between 10 and 1000),
  status         text not null default 'pending'
                 check (status in ('pending','under_review','accepted','rejected')),
  moderator_note text check (moderator_note is null or length(moderator_note) <= 1000),
  reviewed_by    uuid references auth.users(id) on delete set null,
  reviewed_at    timestamptz,
  created_at     timestamptz not null default now()
);

create table if not exists public.motamii_room_invitations (
  id           uuid primary key default gen_random_uuid(),
  room_id      uuid not null references public.motamii_game_rooms(id) on delete cascade,
  sender_id    uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending','accepted','rejected')),
  room_code    text not null,
  room_name    text not null,
  sender_name  text not null default 'Joueur Motamii',
  created_at   timestamptz not null default now(),
  responded_at timestamptz,
  check (sender_id <> recipient_id)
);
create unique index if not exists motamii_room_invitations_pending_uq
  on public.motamii_room_invitations (room_id, recipient_id) where status = 'pending';
create index if not exists motamii_room_invitations_recipient_idx
  on public.motamii_room_invitations (recipient_id, status);

-- ---------------------------------------------------------------------
-- 2. Fonctions utilitaires (SECURITY DEFINER : utilisables dans les RLS)
-- ---------------------------------------------------------------------

create or replace function public.motamii_display_name(p_uid uuid)
returns text language sql stable security definer set search_path = public as $$
  select coalesce(
    (select left(coalesce(nullif(u.raw_user_meta_data->>'display_name',''),
                          nullif(u.raw_user_meta_data->>'nickname','')), 30)
       from auth.users u where u.id = p_uid),
    'Joueur Motamii');
$$;

create or replace function public.motamii_is_moderator(p_uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.motamii_moderators m where m.user_id = p_uid and m.active);
$$;

create or replace function public.motamii_has_active_sanction(p_uid uuid, p_types text[])
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.motamii_user_sanctions s
    where s.user_id = p_uid and s.active and s.sanction_type = any (p_types)
      and s.starts_at <= now() and (s.expires_at is null or s.expires_at > now()));
$$;

-- Fonctions sociales (salons, amis, chat) : adulte, ou mineur avec accord
-- parental approuvé, et compte non suspendu.
create or replace function public.motamii_social_allowed(p_uid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_uid is not null
     and exists (select 1 from public.motamii_safety_profiles sp
                 where sp.user_id = p_uid
                   and (sp.age_band = '18_plus' or sp.consent_status = 'approved'))
     and not public.motamii_has_active_sanction(p_uid, array['account_suspension']);
$$;

create or replace function public.motamii_is_blocked_between(p_a uuid, p_b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.motamii_user_blocks b
                 where (b.blocker_id = p_a and b.blocked_id = p_b)
                    or (b.blocker_id = p_b and b.blocked_id = p_a));
$$;

create or replace function public.motamii_are_friends(p_a uuid, p_b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.motamii_friendships f
                 where f.status = 'accepted'
                   and ((f.requester_id = p_a and f.addressee_id = p_b)
                     or (f.requester_id = p_b and f.addressee_id = p_a)));
$$;

create or replace function public.motamii_is_room_member(p_room uuid, p_uid uuid default auth.uid())
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.motamii_game_room_members m
                 where m.room_id = p_room and m.user_id = p_uid and m.left_at is null);
$$;

-- Extrait l'identifiant de salon d'un sujet Realtime « motamii-room:<uuid> ».
create or replace function public.motamii_room_id_from_topic(p_topic text)
returns uuid language sql immutable set search_path = public as $$
  select case
    when p_topic ~ '^motamii-room:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    then substring(p_topic from 14)::uuid end;
$$;

create or replace function public.motamii_new_room_code()
returns text language plpgsql volatile set search_path = public as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';  -- 32 signes, sans I ni O
  bytes bytea;
  code  text;
  i     integer;
begin
  loop
    bytes := decode(replace(gen_random_uuid()::text, '-', ''), 'hex');
    code := '';
    for i in 0..5 loop
      code := code || substr(alphabet, 1 + (get_byte(bytes, i) % 32), 1);
    end loop;
    exit when not exists (select 1 from public.motamii_game_rooms r where r.room_code = code);
  end loop;
  return code;
end;
$$;

create or replace function public.motamii_room_json(r public.motamii_game_rooms)
returns jsonb language sql immutable as $$
  select jsonb_build_object('room_id', r.id, 'room_code', r.room_code, 'room_name', r.room_name,
                            'max_players', r.max_players, 'app_id', r.app_id);
$$;

-- ---------------------------------------------------------------------
-- 3. RPC appelées par le client
-- ---------------------------------------------------------------------

create or replace function public.motamii_create_game_room(
  p_app_id text, p_room_name text default 'Mon monde Motamii', p_max_players integer default 8)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r   public.motamii_game_rooms;
begin
  if uid is null then raise exception 'Connexion requise.' using errcode = '28000'; end if;
  if not public.motamii_social_allowed(uid) then
    raise exception 'Les salons ne sont pas disponibles pour ce compte.' using errcode = '42501';
  end if;
  if p_app_id is null or length(trim(p_app_id)) not between 1 and 64 then
    raise exception 'Application invalide.' using errcode = '22023';
  end if;
  -- Un joueur n'occupe qu'un salon à la fois (évite les présences fantômes).
  update public.motamii_game_room_members set left_at = now() where user_id = uid and left_at is null;
  insert into public.motamii_game_rooms (app_id, room_code, room_name, owner_id, max_players)
  values (trim(p_app_id), public.motamii_new_room_code(),
          left(coalesce(nullif(trim(p_room_name), ''), 'Mon monde Motamii'), 40), uid,
          greatest(2, least(coalesce(p_max_players, 8), 16)))
  returning * into r;
  insert into public.motamii_game_room_members (room_id, user_id) values (r.id, uid);
  return public.motamii_room_json(r);
end;
$$;

create or replace function public.motamii_join_game_room(p_room_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  uid        uuid := auth.uid();
  r          public.motamii_game_rooms;
  already    boolean;
  active_cnt integer;
begin
  if uid is null then raise exception 'Connexion requise.' using errcode = '28000'; end if;
  if not public.motamii_social_allowed(uid) then
    raise exception 'Les salons ne sont pas disponibles pour ce compte.' using errcode = '42501';
  end if;
  select * into r from public.motamii_game_rooms
   where room_code = upper(trim(coalesce(p_room_code, ''))) for update;
  if not found then raise exception 'Code de salon invalide.' using errcode = 'P0002'; end if;
  if public.motamii_is_blocked_between(uid, r.owner_id) then
    raise exception 'Impossible de rejoindre ce salon.' using errcode = '42501';
  end if;
  already := public.motamii_is_room_member(r.id, uid);
  if not already then
    select count(*) into active_cnt from public.motamii_game_room_members
     where room_id = r.id and left_at is null;
    if active_cnt >= r.max_players then
      raise exception 'Ce salon est complet.' using errcode = '53400';
    end if;
  end if;
  update public.motamii_game_room_members set left_at = now()
   where user_id = uid and left_at is null and room_id <> r.id;
  insert into public.motamii_game_room_members (room_id, user_id) values (r.id, uid)
  on conflict (room_id, user_id) do update
    set left_at = null,
        joined_at = case when public.motamii_game_room_members.left_at is null
                         then public.motamii_game_room_members.joined_at else now() end;
  return public.motamii_room_json(r);
end;
$$;

create or replace function public.motamii_leave_game_room(p_room_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.' using errcode = '28000'; end if;
  update public.motamii_game_room_members set left_at = now()
   where room_id = p_room_id and user_id = auth.uid() and left_at is null;
end;
$$;

-- Publication du monde partagé avec contrôle de révision (verrou optimiste).
-- Réponse : {accepted:true, revision} ou {accepted:false, revision, snapshot}.
create or replace function public.motamii_publish_room_snapshot(
  p_room_id uuid, p_expected_revision integer, p_snapshot jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  uid          uuid := auth.uid();
  cur_revision integer := 0;
  cur_snapshot jsonb;
begin
  if uid is null then raise exception 'Connexion requise.' using errcode = '28000'; end if;
  if not public.motamii_is_room_member(p_room_id, uid) then
    raise exception 'Tu ne fais pas partie de ce salon.' using errcode = '42501';
  end if;
  if p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object'
     or p_snapshot->>'version' is distinct from '1'
     or jsonb_typeof(p_snapshot->'placedObjects') is distinct from 'array' then
    raise exception 'Instantané du monde invalide.' using errcode = '22023';
  end if;
  if pg_column_size(p_snapshot) > 2097152 then
    raise exception 'Le monde partagé est trop volumineux.' using errcode = '54000';
  end if;

  perform 1 from public.motamii_game_rooms where id = p_room_id for update;  -- sérialise les écritures

  select coalesce((e.payload->>'revision')::integer, 0), e.payload->'snapshot'
    into cur_revision, cur_snapshot
    from public.motamii_game_room_events e
   where e.room_id = p_room_id and e.event_name = 'world_snapshot'
   order by e.id desc limit 1;
  if not found then cur_revision := 0; cur_snapshot := null; end if;

  if coalesce(p_expected_revision, 0) <> cur_revision then
    return jsonb_build_object('accepted', false, 'revision', cur_revision, 'snapshot', cur_snapshot);
  end if;

  insert into public.motamii_game_room_events (room_id, user_id, event_name, payload)
  values (p_room_id, uid, 'world_snapshot',
          jsonb_build_object('snapshot', p_snapshot, 'revision', cur_revision + 1, 'sender_id', uid));

  -- Ne conserve que les 5 derniers instantanés du salon.
  delete from public.motamii_game_room_events
   where room_id = p_room_id and event_name = 'world_snapshot'
     and id not in (select id from public.motamii_game_room_events
                     where room_id = p_room_id and event_name = 'world_snapshot'
                     order by id desc limit 5);

  return jsonb_build_object('accepted', true, 'revision', cur_revision + 1);
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Triggers
-- ---------------------------------------------------------------------

-- Carte des îles : recopie la position et la construction à chaque sauvegarde.
create or replace function public.motamii_sync_island_directory()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.latitude is null or new.longitude is null then return new; end if;
  insert into public.motamii_world_island_directory (owner_id, nickname, latitude, longitude, island_build, updated_at)
  values (new.user_id, public.motamii_display_name(new.user_id), new.latitude, new.longitude,
          new.island_snapshot->'world', now())
  on conflict (owner_id) do update
    set nickname = excluded.nickname, latitude = excluded.latitude, longitude = excluded.longitude,
        island_build = excluded.island_build, updated_at = now();
  return new;
end;
$$;
drop trigger if exists motamii_player_islands_directory on public.motamii_player_islands;
create trigger motamii_player_islands_directory
  after insert or update of latitude, longitude, island_snapshot on public.motamii_player_islands
  for each row execute function public.motamii_sync_island_directory();

-- Chat : nom d'expéditeur imposé par le serveur + limite de débit (2 s mini).
-- Le client reconnaît le message « chat_rate_limited ».
create or replace function public.motamii_chat_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  new.sender_name := public.motamii_display_name(new.sender_id);
  if exists (select 1 from public.motamii_chat_messages m
             where m.sender_id = new.sender_id and m.created_at > clock_timestamp() - interval '2 seconds') then
    raise exception 'chat_rate_limited' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
drop trigger if exists motamii_chat_before_insert on public.motamii_chat_messages;
create trigger motamii_chat_before_insert before insert on public.motamii_chat_messages
  for each row execute function public.motamii_chat_before_insert();

-- Amitiés : seule la colonne status peut changer.
create or replace function public.motamii_friendship_guard()
returns trigger language plpgsql as $$
begin
  if new.requester_id <> old.requester_id or new.addressee_id <> old.addressee_id then
    raise exception 'Les joueurs d''une amitié ne peuvent pas être modifiés.' using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists motamii_friendship_guard on public.motamii_friendships;
create trigger motamii_friendship_guard before update on public.motamii_friendships
  for each row execute function public.motamii_friendship_guard();

-- Blocage : supprime l'amitié et les invitations en attente entre les deux joueurs.
create or replace function public.motamii_block_cleanup()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from public.motamii_friendships
   where (requester_id = new.blocker_id and addressee_id = new.blocked_id)
      or (requester_id = new.blocked_id and addressee_id = new.blocker_id);
  delete from public.motamii_room_invitations
   where status = 'pending'
     and ((sender_id = new.blocker_id and recipient_id = new.blocked_id)
       or (sender_id = new.blocked_id and recipient_id = new.blocker_id));
  return new;
end;
$$;
drop trigger if exists motamii_block_cleanup on public.motamii_user_blocks;
create trigger motamii_block_cleanup after insert on public.motamii_user_blocks
  for each row execute function public.motamii_block_cleanup();

-- Invitations : code, nom du salon et expéditeur imposés par le serveur.
create or replace function public.motamii_invitation_before_insert()
returns trigger language plpgsql security definer set search_path = public as $$
declare r public.motamii_game_rooms;
begin
  select * into r from public.motamii_game_rooms where id = new.room_id;
  if not found then raise exception 'Salon introuvable.' using errcode = 'P0002'; end if;
  new.room_code := r.room_code;
  new.room_name := r.room_name;
  new.sender_name := public.motamii_display_name(new.sender_id);
  return new;
end;
$$;
drop trigger if exists motamii_invitation_before_insert on public.motamii_room_invitations;
create trigger motamii_invitation_before_insert before insert on public.motamii_room_invitations
  for each row execute function public.motamii_invitation_before_insert();

-- Invitations : le destinataire ne peut changer que le statut.
create or replace function public.motamii_invitation_guard()
returns trigger language plpgsql as $$
begin
  if new.room_id <> old.room_id or new.sender_id <> old.sender_id or new.recipient_id <> old.recipient_id
     or new.room_code <> old.room_code or new.room_name <> old.room_name or new.sender_name <> old.sender_name then
    raise exception 'Seul le statut d''une invitation peut être modifié.' using errcode = '42501';
  end if;
  if new.status <> old.status and new.responded_at is null then new.responded_at := now(); end if;
  return new;
end;
$$;
drop trigger if exists motamii_invitation_guard on public.motamii_room_invitations;
create trigger motamii_invitation_guard before update on public.motamii_room_invitations
  for each row execute function public.motamii_invitation_guard();

-- Signalement traité : crée la sanction correspondante.
-- Durées par défaut (à ajuster selon la politique de modération) :
--   avertissement 7 jours, restriction du chat 24 h, suspension 7 jours.
create or replace function public.motamii_report_apply_resolution()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.motamii_user_sanctions (user_id, sanction_type, reason, expires_at, created_by, source_report_id)
  values (new.reported_user_id,
          case new.resolution when 'warning' then 'warning'
                              when 'temporary_restriction' then 'chat_restriction'
                              else 'account_suspension' end,
          'Signalement : ' || case new.reason when 'insult' then 'insultes'
                                              when 'harassment' then 'harcèlement'
                                              when 'spam' then 'spam'
                                              when 'personal_info' then 'informations personnelles'
                                              else 'autre' end,
          case new.resolution when 'temporary_restriction' then now() + interval '24 hours'
                              else now() + interval '7 days' end,
          new.moderator_id, new.id);
  return new;
end;
$$;
drop trigger if exists motamii_report_apply_resolution on public.motamii_chat_reports;
create trigger motamii_report_apply_resolution
  after update of resolution on public.motamii_chat_reports
  for each row
  when (new.resolution is distinct from old.resolution
        and new.resolution in ('warning','temporary_restriction','account_suspension'))
  execute function public.motamii_report_apply_resolution();

-- Contestation acceptée : la sanction est levée.
create or replace function public.motamii_appeal_apply_decision()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.motamii_user_sanctions set active = false where id = new.sanction_id;
  return new;
end;
$$;
drop trigger if exists motamii_appeal_apply_decision on public.motamii_sanction_appeals;
create trigger motamii_appeal_apply_decision
  after update of status on public.motamii_sanction_appeals
  for each row when (new.status = 'accepted' and old.status is distinct from 'accepted')
  execute function public.motamii_appeal_apply_decision();

-- ---------------------------------------------------------------------
-- 5. Sécurité au niveau des lignes (RLS)
-- ---------------------------------------------------------------------

alter table public.motamii_safety_profiles       enable row level security;
alter table public.motamii_moderators            enable row level security;
alter table public.motamii_friendships           enable row level security;
alter table public.motamii_user_blocks           enable row level security;
alter table public.motamii_game_rooms            enable row level security;
alter table public.motamii_game_room_members     enable row level security;
alter table public.motamii_game_room_events      enable row level security;
alter table public.motamii_player_islands        enable row level security;
alter table public.motamii_world_island_directory enable row level security;
alter table public.motamii_chat_messages         enable row level security;
alter table public.motamii_chat_reports          enable row level security;
alter table public.motamii_user_sanctions        enable row level security;
alter table public.motamii_sanction_appeals      enable row level security;
alter table public.motamii_room_invitations      enable row level security;

-- Profils de sécurité : lecture et création par le joueur ; l'accord parental
-- ne peut être approuvé que par le service (rôle service_role).
drop policy if exists safety_select_own on public.motamii_safety_profiles;
create policy safety_select_own on public.motamii_safety_profiles for select to authenticated
  using (user_id = auth.uid());
drop policy if exists safety_insert_own on public.motamii_safety_profiles;
create policy safety_insert_own on public.motamii_safety_profiles for insert to authenticated
  with check (user_id = auth.uid() and consent_status in ('not_required','pending'));

drop policy if exists moderators_select_own on public.motamii_moderators;
create policy moderators_select_own on public.motamii_moderators for select to authenticated
  using (user_id = auth.uid());

-- Amis
drop policy if exists friendships_select on public.motamii_friendships;
create policy friendships_select on public.motamii_friendships for select to authenticated
  using (requester_id = auth.uid() or addressee_id = auth.uid());
drop policy if exists friendships_insert on public.motamii_friendships;
create policy friendships_insert on public.motamii_friendships for insert to authenticated
  with check (requester_id = auth.uid() and status = 'pending'
              and public.motamii_social_allowed(requester_id)
              and public.motamii_social_allowed(addressee_id)
              and not public.motamii_is_blocked_between(requester_id, addressee_id));
drop policy if exists friendships_accept on public.motamii_friendships;
create policy friendships_accept on public.motamii_friendships for update to authenticated
  using (addressee_id = auth.uid() and status = 'pending')
  with check (addressee_id = auth.uid() and status = 'accepted');
drop policy if exists friendships_delete on public.motamii_friendships;
create policy friendships_delete on public.motamii_friendships for delete to authenticated
  using (requester_id = auth.uid() or addressee_id = auth.uid());

-- Blocages (privés)
drop policy if exists blocks_select_own on public.motamii_user_blocks;
create policy blocks_select_own on public.motamii_user_blocks for select to authenticated
  using (blocker_id = auth.uid());
drop policy if exists blocks_insert_own on public.motamii_user_blocks;
create policy blocks_insert_own on public.motamii_user_blocks for insert to authenticated
  with check (blocker_id = auth.uid());
drop policy if exists blocks_delete_own on public.motamii_user_blocks;
create policy blocks_delete_own on public.motamii_user_blocks for delete to authenticated
  using (blocker_id = auth.uid());

-- Salons : lecture réservée aux membres actifs ; écriture via les RPC.
drop policy if exists rooms_select_member on public.motamii_game_rooms;
create policy rooms_select_member on public.motamii_game_rooms for select to authenticated
  using (public.motamii_is_room_member(id) or owner_id = auth.uid());
drop policy if exists members_select on public.motamii_game_room_members;
create policy members_select on public.motamii_game_room_members for select to authenticated
  using (user_id = auth.uid() or public.motamii_is_room_member(room_id));
drop policy if exists events_select_member on public.motamii_game_room_events;
create policy events_select_member on public.motamii_game_room_events for select to authenticated
  using (public.motamii_is_room_member(room_id));

-- Île personnelle
drop policy if exists islands_select_own on public.motamii_player_islands;
create policy islands_select_own on public.motamii_player_islands for select to authenticated
  using (user_id = auth.uid());
drop policy if exists islands_insert_own on public.motamii_player_islands;
create policy islands_insert_own on public.motamii_player_islands for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists islands_update_own on public.motamii_player_islands;
create policy islands_update_own on public.motamii_player_islands for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Carte des îles : visible par les joueurs connectés ; seul last_seen_at est
-- modifiable par le propriétaire (voir les GRANT plus bas).
drop policy if exists directory_select_all on public.motamii_world_island_directory;
create policy directory_select_all on public.motamii_world_island_directory for select to authenticated
  using (true);
drop policy if exists directory_update_own on public.motamii_world_island_directory;
create policy directory_update_own on public.motamii_world_island_directory for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- Chat
drop policy if exists chat_select on public.motamii_chat_messages;
create policy chat_select on public.motamii_chat_messages for select to authenticated
  using (public.motamii_is_room_member(room_id)
         and (message_type = 'quick' or sender_id = auth.uid() or recipient_id = auth.uid())
         and not exists (select 1 from public.motamii_user_blocks b
                         where b.blocker_id = auth.uid() and b.blocked_id = sender_id));
drop policy if exists chat_insert on public.motamii_chat_messages;
create policy chat_insert on public.motamii_chat_messages for insert to authenticated
  with check (sender_id = auth.uid()
              and public.motamii_is_room_member(room_id)
              and public.motamii_social_allowed(sender_id)
              and not public.motamii_has_active_sanction(sender_id, array['chat_restriction','account_suspension'])
              and (message_type = 'quick'
                   or (public.motamii_are_friends(sender_id, recipient_id)
                       and not public.motamii_is_blocked_between(sender_id, recipient_id))));

-- Signalements
drop policy if exists reports_select on public.motamii_chat_reports;
create policy reports_select on public.motamii_chat_reports for select to authenticated
  using (reporter_id = auth.uid() or public.motamii_is_moderator());
drop policy if exists reports_insert on public.motamii_chat_reports;
create policy reports_insert on public.motamii_chat_reports for insert to authenticated
  with check (reporter_id = auth.uid() and reported_user_id <> auth.uid()
              and status = 'pending' and resolution is null
              and public.motamii_social_allowed(reporter_id));
drop policy if exists reports_moderate on public.motamii_chat_reports;
create policy reports_moderate on public.motamii_chat_reports for update to authenticated
  using (public.motamii_is_moderator())
  with check (public.motamii_is_moderator() and moderator_id = auth.uid());

-- Sanctions
drop policy if exists sanctions_select on public.motamii_user_sanctions;
create policy sanctions_select on public.motamii_user_sanctions for select to authenticated
  using (user_id = auth.uid() or public.motamii_is_moderator());
drop policy if exists sanctions_moderate on public.motamii_user_sanctions;
create policy sanctions_moderate on public.motamii_user_sanctions for all to authenticated
  using (public.motamii_is_moderator()) with check (public.motamii_is_moderator());

-- Contestations
drop policy if exists appeals_select on public.motamii_sanction_appeals;
create policy appeals_select on public.motamii_sanction_appeals for select to authenticated
  using (user_id = auth.uid() or public.motamii_is_moderator());
drop policy if exists appeals_insert on public.motamii_sanction_appeals;
create policy appeals_insert on public.motamii_sanction_appeals for insert to authenticated
  with check (user_id = auth.uid() and status = 'pending'
              and exists (select 1 from public.motamii_user_sanctions s
                          where s.id = sanction_id and s.user_id = auth.uid() and s.active));
drop policy if exists appeals_moderate on public.motamii_sanction_appeals;
create policy appeals_moderate on public.motamii_sanction_appeals for update to authenticated
  using (public.motamii_is_moderator())
  with check (public.motamii_is_moderator() and reviewed_by = auth.uid());

-- Invitations de salon
drop policy if exists invitations_select on public.motamii_room_invitations;
create policy invitations_select on public.motamii_room_invitations for select to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());
drop policy if exists invitations_insert on public.motamii_room_invitations;
create policy invitations_insert on public.motamii_room_invitations for insert to authenticated
  with check (sender_id = auth.uid() and status = 'pending'
              and public.motamii_social_allowed(sender_id)
              and public.motamii_is_room_member(room_id, sender_id)
              and public.motamii_are_friends(sender_id, recipient_id)
              and not public.motamii_is_blocked_between(sender_id, recipient_id));
drop policy if exists invitations_answer on public.motamii_room_invitations;
create policy invitations_answer on public.motamii_room_invitations for update to authenticated
  using (recipient_id = auth.uid() and status = 'pending')
  with check (recipient_id = auth.uid() and status in ('accepted','rejected'));
drop policy if exists invitations_delete on public.motamii_room_invitations;
create policy invitations_delete on public.motamii_room_invitations for delete to authenticated
  using (sender_id = auth.uid() or recipient_id = auth.uid());

-- ---------------------------------------------------------------------
-- 6. Privilèges
-- ---------------------------------------------------------------------

revoke all on table
  public.motamii_safety_profiles, public.motamii_moderators, public.motamii_friendships,
  public.motamii_user_blocks, public.motamii_game_rooms, public.motamii_game_room_members,
  public.motamii_game_room_events, public.motamii_player_islands, public.motamii_world_island_directory,
  public.motamii_chat_messages, public.motamii_chat_reports, public.motamii_user_sanctions,
  public.motamii_sanction_appeals, public.motamii_room_invitations
from anon, authenticated;

grant select, insert                 on public.motamii_safety_profiles        to authenticated;
grant select                         on public.motamii_moderators             to authenticated;
grant select, insert, update, delete on public.motamii_friendships            to authenticated;
grant select, insert, delete         on public.motamii_user_blocks            to authenticated;
grant select                         on public.motamii_game_rooms             to authenticated;
grant select                         on public.motamii_game_room_members      to authenticated;
grant select                         on public.motamii_game_room_events       to authenticated;
grant select, insert, update         on public.motamii_player_islands         to authenticated;
grant select                         on public.motamii_world_island_directory to authenticated;
grant update (last_seen_at)          on public.motamii_world_island_directory to authenticated;
grant select, insert                 on public.motamii_chat_messages          to authenticated;
grant select, insert, update         on public.motamii_chat_reports           to authenticated;
grant select, insert, update, delete on public.motamii_user_sanctions         to authenticated;
grant select, insert, update         on public.motamii_sanction_appeals       to authenticated;
grant select, insert, update, delete on public.motamii_room_invitations       to authenticated;

revoke execute on function
  public.motamii_display_name(uuid), public.motamii_is_moderator(uuid),
  public.motamii_has_active_sanction(uuid, text[]), public.motamii_social_allowed(uuid),
  public.motamii_is_blocked_between(uuid, uuid), public.motamii_are_friends(uuid, uuid),
  public.motamii_is_room_member(uuid, uuid), public.motamii_room_id_from_topic(text),
  public.motamii_new_room_code(), public.motamii_room_json(public.motamii_game_rooms),
  public.motamii_create_game_room(text, text, integer), public.motamii_join_game_room(text),
  public.motamii_leave_game_room(uuid), public.motamii_publish_room_snapshot(uuid, integer, jsonb)
from public, anon;

grant execute on function
  public.motamii_is_moderator(uuid), public.motamii_has_active_sanction(uuid, text[]),
  public.motamii_social_allowed(uuid), public.motamii_is_blocked_between(uuid, uuid),
  public.motamii_are_friends(uuid, uuid), public.motamii_is_room_member(uuid, uuid),
  public.motamii_room_id_from_topic(text),
  public.motamii_create_game_room(text, text, integer), public.motamii_join_game_room(text),
  public.motamii_leave_game_room(uuid), public.motamii_publish_room_snapshot(uuid, integer, jsonb)
to authenticated;

-- ---------------------------------------------------------------------
-- 7. Realtime
-- ---------------------------------------------------------------------

-- Changements de base suivis par le client (postgres_changes).
do $$
declare t text;
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach t in array array['motamii_friendships','motamii_room_invitations','motamii_chat_messages'] loop
      if not exists (select 1 from pg_publication_tables
                      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
        execute format('alter publication supabase_realtime add table public.%I', t);
      end if;
    end loop;
  end if;
end $$;

-- Canal privé « motamii-room:<id> » (présence + broadcast) : réservé aux
-- membres actifs du salon.
do $$
begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists motamii_room_channel_read on realtime.messages';
    execute $p$create policy motamii_room_channel_read on realtime.messages for select to authenticated
      using (extension in ('broadcast','presence')
             and public.motamii_room_id_from_topic(realtime.topic()) is not null
             and public.motamii_is_room_member(public.motamii_room_id_from_topic(realtime.topic())))$p$;
    execute 'drop policy if exists motamii_room_channel_write on realtime.messages';
    execute $p$create policy motamii_room_channel_write on realtime.messages for insert to authenticated
      with check (extension in ('broadcast','presence')
                  and public.motamii_room_id_from_topic(realtime.topic()) is not null
                  and public.motamii_is_room_member(public.motamii_room_id_from_topic(realtime.topic())))$p$;
  end if;
end $$;
