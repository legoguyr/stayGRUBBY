-- Private foundation reference, mirrored by the initial Supabase migration.
-- Apply new changes through supabase/migrations; never reapply this first-install file.
-- No credentials, Auth provider configuration, Storage buckets, or social tables.
begin;
create schema staygrubby;
revoke all on schema staygrubby from public;
grant usage on schema staygrubby to authenticated;

create table staygrubby.accounts (
 id uuid primary key default gen_random_uuid(),
 status text not null default 'active' check (status in ('active','deleting')),
 sync_revision bigint not null default 0 check (sync_revision >= 0),
 created_at timestamptz not null default now()
);
create table staygrubby.auth_account_links (
 auth_user_id uuid primary key references auth.users(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 created_at timestamptz not null default now()
);
create index auth_account_links_account on staygrubby.auth_account_links(account_id);

-- Private lookup: no supplied account ID, no editable user_metadata claims.
create function staygrubby.current_account_id() returns uuid
language sql stable security definer set search_path = '' as $$
 select l.account_id from staygrubby.auth_account_links l
 join staygrubby.accounts a on a.id=l.account_id
 where l.auth_user_id=auth.uid() and a.status='active'
$$;
revoke all on function staygrubby.current_account_id() from public;
grant execute on function staygrubby.current_account_id() to authenticated;

create function staygrubby.stamp_record() returns trigger
language plpgsql set search_path = '' as $$
begin
 if TG_OP='UPDATE' then
  if new.account_id is distinct from old.account_id then raise exception 'Ownership is immutable'; end if;
  if (to_jsonb(new)->'id',to_jsonb(new)->'tag_key',to_jsonb(new)->'library_key',to_jsonb(new)->'operation_id',to_jsonb(new)->'import_id')
   is distinct from (to_jsonb(old)->'id',to_jsonb(old)->'tag_key',to_jsonb(old)->'library_key',to_jsonb(old)->'operation_id',to_jsonb(old)->'import_id')
  then raise exception 'Identity is immutable'; end if;
  new.row_version=old.row_version+1;
 else
  new.row_version=1;
 end if;
 new.server_updated_at=clock_timestamp();
 return new;
end $$;
revoke all on function staygrubby.stamp_record() from public;

create table staygrubby.profiles (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 display_name text not null default '',
 username text,
 primary key(account_id)
);

create table staygrubby.rankings (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 name text not null,
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 role text not null check(role in ('global','historical')),
 engine_version integer,
 cache_graph_hash text,
 primary key(account_id,id)
);

create table staygrubby.account_libraries (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 library_key text not null check(library_key='local'),
 global_ranking_id uuid not null,
 bridge_version integer not null,
 legacy_item_dates jsonb not null default '[]',
 primary key(account_id),
 foreign key(account_id,global_ranking_id) references staygrubby.rankings(account_id,id) deferrable initially deferred
);

create table staygrubby.dishes (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 name text not null,
 default_course_code text not null,
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 source_id uuid,
 primary key(account_id,id)
);

create table staygrubby.dish_sources (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 dish_id uuid not null,
 type_code text not null check(type_code in ('original','cookbook','restaurant','onlineRecipe','socialMedia','friendFamily','other')),
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 updated_at_ref double precision not null check(updated_at_ref > '-Infinity'::double precision and updated_at_ref < 'Infinity'::double precision),
 cookbook_title text,
 cookbook_authors text,
 cookbook_recipe_name text,
 cookbook_page text,
 restaurant_name text,
 restaurant_dish_name text,
 restaurant_location text,
 online_recipe_name text,
 online_website text,
 online_url text,
 social_creator text,
 social_platform text,
 social_url text,
 social_dish_name text,
 friend_name text,
 friend_note text,
 other_name text,
 other_details text,
 primary key(account_id,id),
 unique(account_id,dish_id,id),
 foreign key(account_id,dish_id) references staygrubby.dishes(account_id,id) deferrable initially deferred
);

create table staygrubby.ranked_items (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 ranking_id uuid not null,
 name text not null,
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 strength double precision not null check(strength > '-Infinity'::double precision and strength < 'Infinity'::double precision),
 uncertainty double precision not null check(uncertainty>=0 and uncertainty<'Infinity'::double precision),
 session_diagnostics bytea,
 primary key(account_id,id),
 unique(account_id,ranking_id,id),
 foreign key(account_id,ranking_id) references staygrubby.rankings(account_id,id) deferrable initially deferred
);

create table staygrubby.cooking_attempts (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 dish_id uuid not null,
 ranked_item_id uuid not null,
 cooked_at_ref double precision check(cooked_at_ref > '-Infinity'::double precision and cooked_at_ref < 'Infinity'::double precision),
 version_title text,
 notes text,
 course_code text not null,
 sequence_number integer not null check(sequence_number>0),
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 updated_at_ref double precision not null check(updated_at_ref > '-Infinity'::double precision and updated_at_ref < 'Infinity'::double precision),
 is_legacy_import boolean not null,
 primary key(account_id,id),
 unique(account_id,ranked_item_id),
 foreign key(account_id,dish_id) references staygrubby.dishes(account_id,id) deferrable initially deferred,
 foreign key(account_id,ranked_item_id) references staygrubby.ranked_items(account_id,id) deferrable initially deferred
);

create table staygrubby.comparisons (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 ranking_id uuid not null,
 first_item_id uuid not null,
 second_item_id uuid not null,
 preferred_item_id uuid,
 is_tie boolean not null,
 timestamp_ref double precision not null check(timestamp_ref > '-Infinity'::double precision and timestamp_ref < 'Infinity'::double precision),
 primary key(account_id,id),
 check(first_item_id<>second_item_id),
 check((is_tie and preferred_item_id is null) or (not is_tie and preferred_item_id is not null and preferred_item_id in (first_item_id,second_item_id))),
 foreign key(account_id,ranking_id) references staygrubby.rankings(account_id,id) deferrable initially deferred,
 foreign key(account_id,ranking_id,first_item_id) references staygrubby.ranked_items(account_id,ranking_id,id) deferrable initially deferred,
 foreign key(account_id,ranking_id,second_item_id) references staygrubby.ranked_items(account_id,ranking_id,id) deferrable initially deferred
);

create table staygrubby.tags (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 tag_key text not null,
 kind_code text not null check(kind_code in ('dietary','allergy','contains','custom')),
 value text not null,
 label text not null,
 primary key(account_id,tag_key),
 check(tag_key=kind_code || ':' || value)
);

create table staygrubby.attempt_tags (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 attempt_id uuid not null,
 tag_key text not null,
 primary key(account_id,attempt_id,tag_key),
 foreign key(account_id,attempt_id) references staygrubby.cooking_attempts(account_id,id) deferrable initially deferred,
 foreign key(account_id,tag_key) references staygrubby.tags(account_id,tag_key) deferrable initially deferred
);

create table staygrubby.media (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 id uuid not null,
 attempt_id uuid not null,
 kind_code text not null check(kind_code='image'),
 display_filename text not null,
 thumbnail_filename text not null,
 pixel_width integer not null check(pixel_width>0),
 pixel_height integer not null check(pixel_height>0),
 sort_order integer not null,
 created_at_ref double precision not null check(created_at_ref > '-Infinity'::double precision and created_at_ref < 'Infinity'::double precision),
 display_object_key text,
 thumbnail_object_key text,
 transfer_state text not null default 'pending' check(transfer_state in ('pending','ready','deleted')),
 primary key(account_id,id),
 foreign key(account_id,attempt_id) references staygrubby.cooking_attempts(account_id,id) deferrable initially deferred,
 check(display_filename<>'' and display_filename not in ('.','..') and position('/' in display_filename)=0 and position(chr(92) in display_filename)=0),
 check(thumbnail_filename<>'' and thumbnail_filename not in ('.','..') and position('/' in thumbnail_filename)=0 and position(chr(92) in thumbnail_filename)=0)
);

create table staygrubby.sync_operations (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 operation_id uuid not null,
 store_id uuid not null,
 kind text not null,
 payload_hash text not null,
 expected_revision bigint not null,
 predecessor_id uuid,
 accepted_revision bigint not null check(accepted_revision>=0),
 receipt jsonb not null,
 primary key(account_id,operation_id),
 foreign key(account_id,predecessor_id) references staygrubby.sync_operations(account_id,operation_id) deferrable initially deferred
);

create table staygrubby.sync_imports (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 row_version bigint not null default 1 check (row_version > 0),
 server_created_at timestamptz not null default now(),
 server_updated_at timestamptz not null default now(),
 deleted_at timestamptz,
 import_id uuid not null,
 manifest_hash text not null,
 state text not null check(state in ('staging','metadataReady','complete','failed')),
 inventory jsonb not null,
 progress jsonb not null default '{}',
 primary key(account_id,import_id)
);

create unique index one_active_global_ranking on staygrubby.rankings(account_id) where role='global' and deleted_at is null;
create unique index one_active_source_per_dish on staygrubby.dish_sources(account_id,dish_id) where deleted_at is null;
create unique index one_active_version_number on staygrubby.cooking_attempts(account_id,dish_id,sequence_number) where deleted_at is null;
create unique index profile_username_unique on staygrubby.profiles(lower(username)) where username is not null;
-- Username reservation/history policy deliberately deferred. No rename/recycling function.
alter table staygrubby.dishes add foreign key(account_id,id,source_id)
 references staygrubby.dish_sources(account_id,dish_id,id) deferrable initially deferred;

alter table staygrubby.profiles enable row level security;
create policy owner_read on staygrubby.profiles for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.profiles to authenticated;
create trigger server_stamp before insert or update on staygrubby.profiles
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.rankings enable row level security;
create policy owner_read on staygrubby.rankings for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.rankings to authenticated;
create trigger server_stamp before insert or update on staygrubby.rankings
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.account_libraries enable row level security;
create policy owner_read on staygrubby.account_libraries for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.account_libraries to authenticated;
create trigger server_stamp before insert or update on staygrubby.account_libraries
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.dishes enable row level security;
create policy owner_read on staygrubby.dishes for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.dishes to authenticated;
create trigger server_stamp before insert or update on staygrubby.dishes
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.dish_sources enable row level security;
create policy owner_read on staygrubby.dish_sources for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.dish_sources to authenticated;
create trigger server_stamp before insert or update on staygrubby.dish_sources
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.ranked_items enable row level security;
create policy owner_read on staygrubby.ranked_items for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.ranked_items to authenticated;
create trigger server_stamp before insert or update on staygrubby.ranked_items
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.cooking_attempts enable row level security;
create policy owner_read on staygrubby.cooking_attempts for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.cooking_attempts to authenticated;
create trigger server_stamp before insert or update on staygrubby.cooking_attempts
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.comparisons enable row level security;
create policy owner_read on staygrubby.comparisons for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.comparisons to authenticated;
create trigger server_stamp before insert or update on staygrubby.comparisons
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.tags enable row level security;
create policy owner_read on staygrubby.tags for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.tags to authenticated;
create trigger server_stamp before insert or update on staygrubby.tags
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.attempt_tags enable row level security;
create policy owner_read on staygrubby.attempt_tags for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.attempt_tags to authenticated;
create trigger server_stamp before insert or update on staygrubby.attempt_tags
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.media enable row level security;
create policy owner_read on staygrubby.media for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.media to authenticated;
create trigger server_stamp before insert or update on staygrubby.media
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.sync_operations enable row level security;
create policy owner_read on staygrubby.sync_operations for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.sync_operations to authenticated;
create trigger server_stamp before insert or update on staygrubby.sync_operations
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.sync_imports enable row level security;
create policy owner_read on staygrubby.sync_imports for select to authenticated
 using (account_id=(select staygrubby.current_account_id()));
grant select on staygrubby.sync_imports to authenticated;
create trigger server_stamp before insert or update on staygrubby.sync_imports
 for each row execute function staygrubby.stamp_record();

alter table staygrubby.accounts enable row level security;
create policy owner_read on staygrubby.accounts for select to authenticated using(id=(select staygrubby.current_account_id()));
grant select on staygrubby.accounts to authenticated;
alter table staygrubby.auth_account_links enable row level security;
-- No read/write grants or client policies for private Auth mappings.
-- No direct client INSERT/UPDATE/DELETE grants on any table. Phase 3C must supply
-- narrowly authorized atomic RPCs; clients cannot forge versions, owners or receipts.

create function staygrubby.immutable_comparison() returns trigger
language plpgsql set search_path='' as $$
begin
 if (new.id,new.ranking_id,new.first_item_id,new.second_item_id,new.preferred_item_id,new.is_tie,new.timestamp_ref)
  is distinct from (old.id,old.ranking_id,old.first_item_id,old.second_item_id,old.preferred_item_id,old.is_tie,old.timestamp_ref)
 then raise exception 'Comparison observations are immutable'; end if;
 return new;
end $$;
revoke all on function staygrubby.immutable_comparison() from public;
create trigger immutable_observation before update on staygrubby.comparisons
 for each row execute function staygrubby.immutable_comparison();

-- Explicitly neutralize inherited client privileges before selective read grants.
-- This also denies TRUNCATE/REFERENCES/TRIGGER/MAINTAIN, which RLS does not replace.
revoke all on all tables in schema staygrubby from public, anon, authenticated;
grant select on staygrubby.accounts, staygrubby.profiles, staygrubby.rankings,
 staygrubby.account_libraries, staygrubby.dishes, staygrubby.dish_sources,
 staygrubby.ranked_items, staygrubby.cooking_attempts, staygrubby.comparisons,
 staygrubby.tags, staygrubby.attempt_tags, staygrubby.media,
 staygrubby.sync_operations, staygrubby.sync_imports to authenticated;
revoke all on all functions in schema staygrubby from public, anon, authenticated;
grant execute on function staygrubby.current_account_id() to authenticated;

-- FK indexes for scoped joins, endpoint cleanup and final account erasure.
create index source_dish on staygrubby.dish_sources(account_id,dish_id);
create index item_ranking on staygrubby.ranked_items(account_id,ranking_id);
create index attempt_dish on staygrubby.cooking_attempts(account_id,dish_id);
create index comparison_first on staygrubby.comparisons(account_id,ranking_id,first_item_id);
create index comparison_second on staygrubby.comparisons(account_id,ranking_id,second_item_id);
create index membership_tag on staygrubby.attempt_tags(account_id,tag_key);
create index media_attempt on staygrubby.media(account_id,attempt_id);
create index operation_predecessor on staygrubby.sync_operations(account_id,predecessor_id);
commit;
-- Hosted advisors found two uncovered composite FKs and an automatic-RLS
-- event-trigger helper with default PUBLIC execution. Keep auto-RLS active.
begin;
create index library_global_ranking on staygrubby.account_libraries(account_id,global_ranking_id);
create index dish_source_reference on staygrubby.dishes(account_id,id,source_id);
-- This hosted helper is optional in local Supabase stacks. Never create it here.
do $$
begin
 if to_regprocedure('public.rls_auto_enable()') is not null then
  execute 'revoke all on function public.rls_auto_enable() from public, anon, authenticated';
 end if;
end $$;
commit;
-- Explicit self-provisioning only. No library initialization, guest import or Auth trigger.
begin;
create schema api;
revoke all on schema api from public, anon;
grant usage on schema api to authenticated;

create function staygrubby.provision_account() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
 actor uuid := auth.uid();
 session_id uuid;
 account uuid;
 account_status text;
 revision bigint;
begin
 if actor is null then raise exception 'Authenticated session required' using errcode='42501'; end if;
 begin
  session_id := nullif(auth.jwt()->>'session_id','')::uuid;
 exception when invalid_text_representation then
  raise exception 'Authenticated session required' using errcode='42501';
 end;
 if session_id is null or not exists (
  select 1 from auth.users u join auth.sessions s on s.user_id=u.id
  where u.id=actor and s.id=session_id and u.deleted_at is null
   and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now())
 ) then raise exception 'Authenticated session required' using errcode='42501'; end if;

 -- Serialize first creation and every retry for this verified identity. Hash collisions
 -- merely serialize unrelated callers; no client-supplied lock or owner is accepted.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:provision:' || actor::text,0));
 select l.account_id into account from staygrubby.auth_account_links l where l.auth_user_id=actor;
 if account is null then
  insert into staygrubby.accounts default values returning id into account;
  insert into staygrubby.auth_account_links(auth_user_id,account_id) values(actor,account);
  insert into staygrubby.profiles(account_id) values(account);
 end if;
 select a.status,a.sync_revision into account_status,revision from staygrubby.accounts a where a.id=account;
 if account_status is distinct from 'active' then
  raise exception 'Account unavailable' using errcode='42501';
 end if;
 return pg_catalog.jsonb_build_object('format_version',1,'auth_user_id',actor,
  'account_id',account,'sync_revision',revision,'library_state',
  case when exists(select 1 from staygrubby.account_libraries l where l.account_id=account)
   then 'initialized' else 'uninitialized' end);
end $$;
revoke all on function staygrubby.provision_account() from public, anon;
grant execute on function staygrubby.provision_account() to authenticated;

-- Only this wrapper is intended for the Data API. Trusted writes remain private.
create function api.provision_account() returns jsonb
language sql volatile security invoker set search_path = '' as $$
 select staygrubby.provision_account()
$$;
revoke all on function api.provision_account() from public, anon;
grant execute on function api.provision_account() to authenticated;
-- No new table grants, write policies, ownership parameters, or signup trigger.
-- Retain the existing hosted schemas and add only api. This supported explicit
-- PostgREST override is maintained here, not by the Dashboard exposed-schema UI.
do $$ begin
 if exists(select 1 from pg_catalog.pg_roles where rolname='authenticator') then
  execute 'alter role authenticator set pgrst.db_schemas = ''public,graphql_public,api''';
 end if;
end $$;
notify pgrst, 'reload config';
notify pgrst, 'reload schema';
commit;
-- Check the live Auth session AFTER serialization, including when a caller
-- waited behind another transaction while its session was revoked.
begin;
create or replace function staygrubby.provision_account() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
 actor uuid := auth.uid();
 session_id uuid;
 account uuid;
 account_status text;
 revision bigint;
begin
 if actor is null then raise exception 'Authenticated session required' using errcode='42501'; end if;
 begin
  session_id := nullif(auth.jwt()->>'session_id','')::uuid;
 exception when invalid_text_representation then
  raise exception 'Authenticated session required' using errcode='42501';
 end;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:provision:' || actor::text,0));
 if session_id is null or not exists (
  select 1 from auth.users u join auth.sessions s on s.user_id=u.id
  where u.id=actor and s.id=session_id and u.deleted_at is null
   and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now())
 ) then raise exception 'Authenticated session required' using errcode='42501'; end if;

 select l.account_id into account from staygrubby.auth_account_links l where l.auth_user_id=actor;
 if account is null then
  insert into staygrubby.accounts default values returning id into account;
  insert into staygrubby.auth_account_links(auth_user_id,account_id) values(actor,account);
  insert into staygrubby.profiles(account_id) values(account);
 end if;
 select a.status,a.sync_revision into account_status,revision from staygrubby.accounts a where a.id=account;
 if account_status is distinct from 'active' then
  raise exception 'Account unavailable' using errcode='42501';
 end if;
 return pg_catalog.jsonb_build_object('format_version',1,'auth_user_id',actor,
  'account_id',account,'sync_revision',revision,'library_state',
  case when exists(select 1 from staygrubby.account_libraries l where l.account_id=account)
   then 'initialized' else 'uninitialized' end);
end $$;
revoke all on function staygrubby.provision_account() from public, anon;
grant execute on function staygrubby.provision_account() to authenticated;
notify pgrst, 'reload schema';
commit;
-- Account-only bootstrap/snapshot. No caller IDs, imports, media bytes or demo data.
begin;
create function staygrubby.open_account_library() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
 receipt jsonb; owner uuid; ranking uuid; graph jsonb;
begin
 -- Same authenticated identity/live-session check and per-user lock as provisioning.
 receipt := staygrubby.provision_account(); owner := (receipt->>'account_id')::uuid;
 if not exists(select 1 from staygrubby.account_libraries l where l.account_id=owner) then
  if exists(select 1 from staygrubby.rankings r where r.account_id=owner)
   or exists(select 1 from staygrubby.dishes r where r.account_id=owner)
   or exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner)
   or exists(select 1 from staygrubby.ranked_items r where r.account_id=owner)
   or exists(select 1 from staygrubby.comparisons r where r.account_id=owner)
   or exists(select 1 from staygrubby.dish_sources r where r.account_id=owner)
   or exists(select 1 from staygrubby.tags r where r.account_id=owner)
   or exists(select 1 from staygrubby.media r where r.account_id=owner)
   or exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner)
  then raise exception 'Account library is incomplete; initialization refused' using errcode='55000'; end if;
  ranking := gen_random_uuid();
  insert into staygrubby.rankings(account_id,id,name,created_at_ref,role)
   values(owner,ranking,'My Cooking',extract(epoch from (now()-timestamptz '2001-01-01 00:00:00+00')),'global');
  insert into staygrubby.account_libraries(account_id,library_key,global_ranking_id,bridge_version)
   values(owner,'local',ranking,1);
  update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner;
 end if;
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id
    where l.account_id=owner and l.deleted_at is null and r.deleted_at is null and r.role='global')
 then raise exception 'Account library unavailable' using errcode='55000'; end if;
 receipt := staygrubby.provision_account();
 select jsonb_build_object('formatVersion',1,'accountID',owner,'deletions',coalesce((select jsonb_agg(jsonb_build_object('entity',d.entity,'key',d.key)) from (select 'ranking'::text entity,id::text key from staygrubby.rankings where account_id=owner and deleted_at is not null union all select 'dish'::text entity,id::text key from staygrubby.dishes where account_id=owner and deleted_at is not null union all select 'attempt'::text entity,id::text key from staygrubby.cooking_attempts where account_id=owner and deleted_at is not null union all select 'rankedItem'::text entity,id::text key from staygrubby.ranked_items where account_id=owner and deleted_at is not null union all select 'comparison'::text entity,id::text key from staygrubby.comparisons where account_id=owner and deleted_at is not null union all select 'source'::text entity,id::text key from staygrubby.dish_sources where account_id=owner and deleted_at is not null union all select 'tag'::text entity,tag_key::text key from staygrubby.tags where account_id=owner and deleted_at is not null union all select 'media'::text entity,id::text key from staygrubby.media where account_id=owner and deleted_at is not null) d),'[]'::jsonb),
 'libraries',coalesce((select jsonb_agg(jsonb_build_object('key',r.library_key,'globalRankingID',r.global_ranking_id,'bridgeVersion',r.bridge_version)) from staygrubby.account_libraries r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'rankings',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref)) from staygrubby.rankings r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'dishes',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'defaultCategoryCode',r.default_course_code,'createdAt',r.created_at_ref,'sourceID',r.source_id)) from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'rankedItemID',r.ranked_item_id,'cookedAt',r.cooked_at_ref,'versionTitle',r.version_title,'notes',r.notes,'categoryCode',r.course_code,'sequenceNumber',r.sequence_number,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'isLegacyImport',r.is_legacy_import,'dishID',r.dish_id,'tagKeys',coalesce((select jsonb_agg(t.tag_key order by t.tag_key) from staygrubby.attempt_tags t where t.account_id=owner and t.attempt_id=r.id and t.deleted_at is null),'[]'::jsonb))) from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref,'strength',r.strength,'uncertainty',r.uncertainty,'sessionDiagnosticsData',replace(encode(r.session_diagnostics,'base64'),E'\n',''),'rankingID',r.ranking_id)) from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'comparisons',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'firstItemID',r.first_item_id,'secondItemID',r.second_item_id,'preferredItemID',r.preferred_item_id,'isTie',r.is_tie,'timestamp',r.timestamp_ref,'rankingID',r.ranking_id)) from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'tags',coalesce((select jsonb_agg(jsonb_build_object('key',r.tag_key,'kindCode',r.kind_code,'value',r.value,'label',r.label)) from staygrubby.tags r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'media',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'kindCode',r.kind_code,'displayFilename',r.display_filename,'thumbnailFilename',r.thumbnail_filename,'pixelWidth',r.pixel_width,'pixelHeight',r.pixel_height,'sortOrder',r.sort_order,'createdAt',r.created_at_ref,'attemptID',r.attempt_id)) from staygrubby.media r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'typeCode',r.type_code,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'dishID',r.dish_id,'cookbookTitle',r.cookbook_title,'cookbookAuthors',r.cookbook_authors,'cookbookRecipeName',r.cookbook_recipe_name,'cookbookPage',r.cookbook_page,'restaurantName',r.restaurant_name,'restaurantDishName',r.restaurant_dish_name,'restaurantLocation',r.restaurant_location,'onlineRecipeName',r.online_recipe_name,'onlineWebsite',r.online_website,'onlineURL',r.online_url,'socialCreator',r.social_creator,'socialPlatform',r.social_platform,'socialURL',r.social_url,'socialDishName',r.social_dish_name,'friendName',r.friend_name,'friendNote',r.friend_note,'otherName',r.other_name,'otherDetails',r.other_details)) from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'legacyItemDates',(select l.legacy_item_dates from staygrubby.account_libraries l where l.account_id=owner)) into graph;
 return jsonb_build_object('account',receipt,'graph',graph);
end $$;
revoke all on function staygrubby.open_account_library() from public,anon;
grant execute on function staygrubby.open_account_library() to authenticated;
create function api.open_account_library() returns jsonb
language sql volatile security invoker set search_path = '' as $$ select staygrubby.open_account_library() $$;
revoke all on function api.open_account_library() from public,anon;
grant execute on function api.open_account_library() to authenticated;
notify pgrst,'reload schema';
commit;
-- Atomic structured changes only. No images, imports, caller-controlled ownership or direct-write grants.
begin;
create function staygrubby.apply_cooking_operation(envelope jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 owner uuid; revision bigint; operation uuid; installation uuid; predecessor uuid; expected bigint;
 payload_bytes bytea; changes jsonb; row jsonb; data jsonb; entity text; identity text; target text;
 existing staygrubby.sync_operations%rowtype; prior staygrubby.sync_operations%rowtype; result jsonb; known boolean;
begin
 owner := (staygrubby.provision_account()->>'account_id')::uuid;
 select sync_revision into revision from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck live session after the account lock wait.
 if (envelope->>'accountID')::uuid is distinct from owner then
  raise exception 'Account mismatch' using errcode='42501'; end if;
 if not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null)
 then raise exception 'Restore required' using errcode='55000'; end if;
 operation := (envelope->>'operationID')::uuid; installation := (envelope->>'storeID')::uuid;
 expected := (envelope->>'expectedRevision')::bigint; predecessor := (envelope->>'predecessorID')::uuid;
 if operation is null or installation is null or expected is null or expected<0 or coalesce(envelope->>'kind','')=''
 then raise exception 'Invalid operation' using errcode='22023'; end if;
 payload_bytes := decode(envelope->>'payload','base64');
 if payload_bytes is null or octet_length(payload_bytes)>8388608
  or encode(sha256(payload_bytes),'hex') is distinct from envelope->>'payloadHash'
 then raise exception 'Invalid payload hash or size' using errcode='22023'; end if;
 select * into existing from staygrubby.sync_operations where account_id=owner and operation_id=operation;
 if found then
  if (existing.store_id,existing.kind,existing.payload_hash,existing.expected_revision,existing.predecessor_id)
   is distinct from (installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor)
  then raise exception 'Operation identity reused' using errcode='23505'; end if;
  return existing.receipt;
 end if;
 if predecessor is not null then
  select * into prior from staygrubby.sync_operations where account_id=owner and operation_id=predecessor and store_id=installation;
  if not found then raise exception 'Invalid predecessor' using errcode='22023'; end if;
 end if;
 if expected<>revision and not (predecessor is not null and prior.accepted_revision=revision
   and expected between prior.expected_revision and prior.accepted_revision)
 then raise exception 'Revision conflict' using errcode='40001'; end if;
 changes := convert_from(payload_bytes,'UTF8')::jsonb;
 if jsonb_typeof(changes->'upserts') is distinct from 'array' or jsonb_typeof(changes->'deletions') is distinct from 'array'
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')>20000
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')=0
 then raise exception 'Invalid change set' using errcode='22023'; end if;
 if exists(select 1 from jsonb_array_elements(changes->'upserts') r group by r->'reference' having count(*)>1)
  or exists(select 1 from jsonb_array_elements(changes->'deletions') r group by r having count(*)>1)
 then raise exception 'Duplicate reference' using errcode='22023'; end if;
 -- Deletions first: free active Source/version uniqueness, never physically remove identities.
 for row in select value from jsonb_array_elements(changes->'deletions') loop
  entity := row->>'entity'; identity := row->>'key';
  target := case entity when 'dish' then 'dishes' when 'source' then 'dish_sources'
   when 'attempt' then 'cooking_attempts' when 'rankedItem' then 'ranked_items'
   when 'comparison' then 'comparisons' when 'media' then 'media' when 'tag' then 'tags' end;
  if target is null then raise exception 'Infrastructure deletion forbidden' using errcode='22023'; end if;
  if entity='tag' then
   update staygrubby.tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
   if not found and not exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity)
   then raise exception 'Unknown deletion' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
  else
   execute format('update staygrubby.%I set deleted_at=clock_timestamp() where account_id=$1 and id=$2 and deleted_at is null',target) using owner,identity::uuid;
   execute format('select exists(select 1 from staygrubby.%I where account_id=$1 and id=$2)',target) into known using owner,identity::uuid;
   if not known then raise exception 'Unknown deletion' using errcode='22023'; end if;
   if entity='attempt' then
    update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid and deleted_at is null;
   end if;
  end if;
 end loop;
 for row in select value from jsonb_array_elements(changes->'upserts') loop
  entity := row->'reference'->>'entity'; identity := row->'reference'->>'key';
  data := convert_from(decode(row->>'data','base64'),'UTF8')::jsonb;
  if identity is null or (entity<>'legacyArchive' and jsonb_typeof(data) is distinct from 'object')
  then raise exception 'Invalid record' using errcode='22023'; end if;
  case entity
  when 'ranking' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.rankings where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.rankings as current(account_id,id,name,created_at_ref,role)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,'historical')
    on conflict(account_id,id) do update set name=excluded.name,created_at_ref=excluded.created_at_ref
    where (current.name,current.created_at_ref) is distinct from (excluded.name,excluded.created_at_ref);
  when 'dish' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dishes where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.dishes as current(account_id,id,name,default_course_code,created_at_ref,source_id)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'defaultCategoryCode')::text,(data->>'createdAt')::double precision,(data->>'sourceID')::uuid)
    on conflict(account_id,id) do update set name=excluded.name,default_course_code=excluded.default_course_code,created_at_ref=excluded.created_at_ref,source_id=excluded.source_id
    where (current.name,current.default_course_code,current.created_at_ref,current.source_id) is distinct from (excluded.name,excluded.default_course_code,excluded.created_at_ref,excluded.source_id);
  when 'source' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dish_sources where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.dish_sources as current(account_id,id,type_code,created_at_ref,updated_at_ref,dish_id,cookbook_title,cookbook_authors,cookbook_recipe_name,cookbook_page,restaurant_name,restaurant_dish_name,restaurant_location,online_recipe_name,online_website,online_url,social_creator,social_platform,social_url,social_dish_name,friend_name,friend_note,other_name,other_details)
    values(owner,(data->>'id')::uuid,(data->>'typeCode')::text,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'dishID')::uuid,(data->>'cookbookTitle')::text,(data->>'cookbookAuthors')::text,(data->>'cookbookRecipeName')::text,(data->>'cookbookPage')::text,(data->>'restaurantName')::text,(data->>'restaurantDishName')::text,(data->>'restaurantLocation')::text,(data->>'onlineRecipeName')::text,(data->>'onlineWebsite')::text,(data->>'onlineURL')::text,(data->>'socialCreator')::text,(data->>'socialPlatform')::text,(data->>'socialURL')::text,(data->>'socialDishName')::text,(data->>'friendName')::text,(data->>'friendNote')::text,(data->>'otherName')::text,(data->>'otherDetails')::text)
    on conflict(account_id,id) do update set type_code=excluded.type_code,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,dish_id=excluded.dish_id,cookbook_title=excluded.cookbook_title,cookbook_authors=excluded.cookbook_authors,cookbook_recipe_name=excluded.cookbook_recipe_name,cookbook_page=excluded.cookbook_page,restaurant_name=excluded.restaurant_name,restaurant_dish_name=excluded.restaurant_dish_name,restaurant_location=excluded.restaurant_location,online_recipe_name=excluded.online_recipe_name,online_website=excluded.online_website,online_url=excluded.online_url,social_creator=excluded.social_creator,social_platform=excluded.social_platform,social_url=excluded.social_url,social_dish_name=excluded.social_dish_name,friend_name=excluded.friend_name,friend_note=excluded.friend_note,other_name=excluded.other_name,other_details=excluded.other_details
    where (current.type_code,current.created_at_ref,current.updated_at_ref,current.dish_id,current.cookbook_title,current.cookbook_authors,current.cookbook_recipe_name,current.cookbook_page,current.restaurant_name,current.restaurant_dish_name,current.restaurant_location,current.online_recipe_name,current.online_website,current.online_url,current.social_creator,current.social_platform,current.social_url,current.social_dish_name,current.friend_name,current.friend_note,current.other_name,current.other_details) is distinct from (excluded.type_code,excluded.created_at_ref,excluded.updated_at_ref,excluded.dish_id,excluded.cookbook_title,excluded.cookbook_authors,excluded.cookbook_recipe_name,excluded.cookbook_page,excluded.restaurant_name,excluded.restaurant_dish_name,excluded.restaurant_location,excluded.online_recipe_name,excluded.online_website,excluded.online_url,excluded.social_creator,excluded.social_platform,excluded.social_url,excluded.social_dish_name,excluded.friend_name,excluded.friend_note,excluded.other_name,excluded.other_details);
  when 'rankedItem' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.ranked_items where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.ranked_items as current(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty,session_diagnostics)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,(data->>'strength')::double precision,(data->>'uncertainty')::double precision,decode(data->>'sessionDiagnosticsData','base64'))
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,name=excluded.name,created_at_ref=excluded.created_at_ref,strength=excluded.strength,uncertainty=excluded.uncertainty,session_diagnostics=excluded.session_diagnostics
    where (current.ranking_id,current.name,current.created_at_ref,current.strength,current.uncertainty,current.session_diagnostics) is distinct from (excluded.ranking_id,excluded.name,excluded.created_at_ref,excluded.strength,excluded.uncertainty,excluded.session_diagnostics);
  when 'attempt' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.cooking_attempts where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.cooking_attempts as current(account_id,id,dish_id,ranked_item_id,cooked_at_ref,version_title,notes,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import)
    values(owner,(data->>'id')::uuid,(data->>'dishID')::uuid,(data->>'rankedItemID')::uuid,(data->>'cookedAt')::double precision,(data->>'versionTitle')::text,(data->>'notes')::text,(data->>'categoryCode')::text,(data->>'sequenceNumber')::integer,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'isLegacyImport')::boolean)
    on conflict(account_id,id) do update set dish_id=excluded.dish_id,ranked_item_id=excluded.ranked_item_id,cooked_at_ref=excluded.cooked_at_ref,version_title=excluded.version_title,notes=excluded.notes,course_code=excluded.course_code,sequence_number=excluded.sequence_number,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,is_legacy_import=excluded.is_legacy_import
    where (current.dish_id,current.ranked_item_id,current.cooked_at_ref,current.version_title,current.notes,current.course_code,current.sequence_number,current.created_at_ref,current.updated_at_ref,current.is_legacy_import) is distinct from (excluded.dish_id,excluded.ranked_item_id,excluded.cooked_at_ref,excluded.version_title,excluded.notes,excluded.course_code,excluded.sequence_number,excluded.created_at_ref,excluded.updated_at_ref,excluded.is_legacy_import);
   if jsonb_typeof(data->'tagKeys') is distinct from 'array' then raise exception 'Invalid memberships' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid
    and deleted_at is null and not (data->'tagKeys' ? tag_key);
   insert into staygrubby.attempt_tags as current(account_id,attempt_id,tag_key)
    select owner,identity::uuid,value from jsonb_array_elements_text(data->'tagKeys')
    on conflict(account_id,attempt_id,tag_key) do update set deleted_at=null where current.deleted_at is not null;
  when 'comparison' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.comparisons where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.comparisons as current(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'firstItemID')::uuid,(data->>'secondItemID')::uuid,(data->>'preferredItemID')::uuid,(data->>'isTie')::boolean,(data->>'timestamp')::double precision)
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,first_item_id=excluded.first_item_id,second_item_id=excluded.second_item_id,preferred_item_id=excluded.preferred_item_id,is_tie=excluded.is_tie,timestamp_ref=excluded.timestamp_ref
    where (current.ranking_id,current.first_item_id,current.second_item_id,current.preferred_item_id,current.is_tie,current.timestamp_ref) is distinct from (excluded.ranking_id,excluded.first_item_id,excluded.second_item_id,excluded.preferred_item_id,excluded.is_tie,excluded.timestamp_ref);
  when 'media' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.media where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.media as current(account_id,id,attempt_id,kind_code,display_filename,thumbnail_filename,pixel_width,pixel_height,sort_order,created_at_ref)
    values(owner,(data->>'id')::uuid,(data->>'attemptID')::uuid,(data->>'kindCode')::text,(data->>'displayFilename')::text,(data->>'thumbnailFilename')::text,(data->>'pixelWidth')::integer,(data->>'pixelHeight')::integer,(data->>'sortOrder')::integer,(data->>'createdAt')::double precision)
    on conflict(account_id,id) do update set attempt_id=excluded.attempt_id,kind_code=excluded.kind_code,display_filename=excluded.display_filename,thumbnail_filename=excluded.thumbnail_filename,pixel_width=excluded.pixel_width,pixel_height=excluded.pixel_height,sort_order=excluded.sort_order,created_at_ref=excluded.created_at_ref
    where (current.attempt_id,current.kind_code,current.display_filename,current.thumbnail_filename,current.pixel_width,current.pixel_height,current.sort_order,current.created_at_ref) is distinct from (excluded.attempt_id,excluded.kind_code,excluded.display_filename,excluded.thumbnail_filename,excluded.pixel_width,excluded.pixel_height,excluded.sort_order,excluded.created_at_ref);
  when 'tag' then
   if data->>'key' is distinct from identity then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.tags as current(account_id,tag_key,kind_code,value,label)
    values(owner,identity,data->>'kindCode',data->>'value',data->>'label')
    on conflict(account_id,tag_key) do update set kind_code=excluded.kind_code,value=excluded.value,label=excluded.label
    where (current.kind_code,current.value,current.label) is distinct from (excluded.kind_code,excluded.value,excluded.label);
  when 'library' then
   if identity<>'local' or data->>'key' is distinct from 'local' or (data->>'bridgeVersion')::integer is distinct from 1
    or not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null
     and global_ranking_id=(data->>'globalRankingID')::uuid)
   then raise exception 'Library identity immutable' using errcode='55000'; end if;
  when 'legacyArchive' then
   if identity<>'items' or jsonb_typeof(data) is distinct from 'array'
    or exists(select 1 from jsonb_array_elements(data) v where jsonb_typeof(v)<>'number')
   then raise exception 'Invalid legacy archive' using errcode='22023'; end if;
   update staygrubby.account_libraries set legacy_item_dates=data where account_id=owner and legacy_item_dates is distinct from data;
  else raise exception 'Unknown entity' using errcode='22023';
  end case;
 end loop;
 -- A complete live graph may not reference any absent or tombstoned parent.
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id and r.role='global' and r.deleted_at is null
    where l.account_id=owner and l.deleted_at is null)
 then raise exception 'Invalid global library' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null and (r.source_id is not null and not exists(select 1 from staygrubby.dish_sources p where p.account_id=owner and p.id=r.source_id and p.dish_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.source_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.rankings p where p.account_id=owner and p.id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.ranked_item_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.first_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.second_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.media r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null) or not exists(select 1 from staygrubby.tags p where p.account_id=owner and p.tag_key=r.tag_key and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r join staygrubby.account_libraries l on l.account_id=r.account_id and l.global_ranking_id=r.ranking_id
 where r.account_id=owner and r.deleted_at is null and not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.ranked_item_id=r.id and a.deleted_at is null))
 then raise exception 'Orphan cooking item' using errcode='55000'; end if;
 update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner returning sync_revision into revision;
 result := jsonb_build_object('operationID',operation,'storeID',installation,'accountID',owner,'payloadHash',envelope->>'payloadHash','revision',revision);
 insert into staygrubby.sync_operations(account_id,operation_id,store_id,kind,payload_hash,expected_revision,predecessor_id,accepted_revision,receipt)
  values(owner,operation,installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor,revision,result);
 return result;
end $$;
revoke all on function staygrubby.apply_cooking_operation(jsonb) from public,anon;
grant execute on function staygrubby.apply_cooking_operation(jsonb) to authenticated;
create function api.apply_cooking_operation(envelope jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.apply_cooking_operation(envelope) $$;
revoke all on function api.apply_cooking_operation(jsonb) from public,anon;
grant execute on function api.apply_cooking_operation(jsonb) to authenticated;

-- Serialize complete snapshot/initialization with account applies.
create or replace function staygrubby.open_account_library() returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare
 receipt jsonb; owner uuid; ranking uuid; graph jsonb;
begin
 -- Same authenticated identity/live-session check and per-user lock as provisioning.
 receipt := staygrubby.provision_account(); owner := (receipt->>'account_id')::uuid;
 perform 1 from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck session after snapshot/apply serialization.
 if not exists(select 1 from staygrubby.account_libraries l where l.account_id=owner) then
  if exists(select 1 from staygrubby.rankings r where r.account_id=owner)
   or exists(select 1 from staygrubby.dishes r where r.account_id=owner)
   or exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner)
   or exists(select 1 from staygrubby.ranked_items r where r.account_id=owner)
   or exists(select 1 from staygrubby.comparisons r where r.account_id=owner)
   or exists(select 1 from staygrubby.dish_sources r where r.account_id=owner)
   or exists(select 1 from staygrubby.tags r where r.account_id=owner)
   or exists(select 1 from staygrubby.media r where r.account_id=owner)
   or exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner)
  then raise exception 'Account library is incomplete; initialization refused' using errcode='55000'; end if;
  ranking := gen_random_uuid();
  insert into staygrubby.rankings(account_id,id,name,created_at_ref,role)
   values(owner,ranking,'My Cooking',extract(epoch from (now()-timestamptz '2001-01-01 00:00:00+00')),'global');
  insert into staygrubby.account_libraries(account_id,library_key,global_ranking_id,bridge_version)
   values(owner,'local',ranking,1);
  update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner;
 end if;
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id
    where l.account_id=owner and l.deleted_at is null and r.deleted_at is null and r.role='global')
 then raise exception 'Account library unavailable' using errcode='55000'; end if;
 receipt := staygrubby.provision_account();
 select jsonb_build_object('formatVersion',1,'accountID',owner,'deletions',coalesce((select jsonb_agg(jsonb_build_object('entity',d.entity,'key',d.key)) from (select 'ranking'::text entity,id::text key from staygrubby.rankings where account_id=owner and deleted_at is not null union all select 'dish'::text entity,id::text key from staygrubby.dishes where account_id=owner and deleted_at is not null union all select 'attempt'::text entity,id::text key from staygrubby.cooking_attempts where account_id=owner and deleted_at is not null union all select 'rankedItem'::text entity,id::text key from staygrubby.ranked_items where account_id=owner and deleted_at is not null union all select 'comparison'::text entity,id::text key from staygrubby.comparisons where account_id=owner and deleted_at is not null union all select 'source'::text entity,id::text key from staygrubby.dish_sources where account_id=owner and deleted_at is not null union all select 'tag'::text entity,tag_key::text key from staygrubby.tags where account_id=owner and deleted_at is not null union all select 'media'::text entity,id::text key from staygrubby.media where account_id=owner and deleted_at is not null) d),'[]'::jsonb),
 'libraries',coalesce((select jsonb_agg(jsonb_build_object('key',r.library_key,'globalRankingID',r.global_ranking_id,'bridgeVersion',r.bridge_version)) from staygrubby.account_libraries r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'rankings',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref)) from staygrubby.rankings r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'dishes',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'defaultCategoryCode',r.default_course_code,'createdAt',r.created_at_ref,'sourceID',r.source_id)) from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'rankedItemID',r.ranked_item_id,'cookedAt',r.cooked_at_ref,'versionTitle',r.version_title,'notes',r.notes,'categoryCode',r.course_code,'sequenceNumber',r.sequence_number,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'isLegacyImport',r.is_legacy_import,'dishID',r.dish_id,'tagKeys',coalesce((select jsonb_agg(t.tag_key order by t.tag_key) from staygrubby.attempt_tags t where t.account_id=owner and t.attempt_id=r.id and t.deleted_at is null),'[]'::jsonb))) from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref,'strength',r.strength,'uncertainty',r.uncertainty,'sessionDiagnosticsData',replace(encode(r.session_diagnostics,'base64'),E'\n',''),'rankingID',r.ranking_id)) from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'comparisons',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'firstItemID',r.first_item_id,'secondItemID',r.second_item_id,'preferredItemID',r.preferred_item_id,'isTie',r.is_tie,'timestamp',r.timestamp_ref,'rankingID',r.ranking_id)) from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'tags',coalesce((select jsonb_agg(jsonb_build_object('key',r.tag_key,'kindCode',r.kind_code,'value',r.value,'label',r.label)) from staygrubby.tags r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'media',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'kindCode',r.kind_code,'displayFilename',r.display_filename,'thumbnailFilename',r.thumbnail_filename,'pixelWidth',r.pixel_width,'pixelHeight',r.pixel_height,'sortOrder',r.sort_order,'createdAt',r.created_at_ref,'attemptID',r.attempt_id)) from staygrubby.media r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'typeCode',r.type_code,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'dishID',r.dish_id,'cookbookTitle',r.cookbook_title,'cookbookAuthors',r.cookbook_authors,'cookbookRecipeName',r.cookbook_recipe_name,'cookbookPage',r.cookbook_page,'restaurantName',r.restaurant_name,'restaurantDishName',r.restaurant_dish_name,'restaurantLocation',r.restaurant_location,'onlineRecipeName',r.online_recipe_name,'onlineWebsite',r.online_website,'onlineURL',r.online_url,'socialCreator',r.social_creator,'socialPlatform',r.social_platform,'socialURL',r.social_url,'socialDishName',r.social_dish_name,'friendName',r.friend_name,'friendNote',r.friend_note,'otherName',r.other_name,'otherDetails',r.other_details)) from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'legacyItemDates',(select l.legacy_item_dates from staygrubby.account_libraries l where l.account_id=owner)) into graph;
 return jsonb_build_object('account',receipt,'graph',graph);
end $$;
notify pgrst,'reload schema';
commit;
-- JSON snapshots must retain exact Double dates/cache values on hosted sessions with float_digits=0.
begin;
alter function staygrubby.open_account_library() set extra_float_digits=3;
notify pgrst,'reload schema';
commit;
-- Private immutable media manifests. Bytes are changed/deleted only through Storage API.
begin;
create table staygrubby.media_backups (
 account_id uuid not null,
 media_id uuid not null,
 display_hash text not null check(display_hash ~ '^[0-9a-f]{64}$'),
 thumbnail_hash text not null check(thumbnail_hash ~ '^[0-9a-f]{64}$'),
 display_bytes integer not null check(display_bytes between 1 and 2097152),
 thumbnail_bytes integer not null check(thumbnail_bytes between 1 and 2097152),
 display_key text not null,
 thumbnail_key text not null,
 ready boolean not null default false,
 cleaned boolean not null default false,
 primary key(account_id,media_id),
 foreign key(account_id,media_id) references staygrubby.media(account_id,id),
 unique(display_key), unique(thumbnail_key),
 check(display_key=account_id::text || '/' || media_id::text || '/display-' || display_hash || '.jpg'),
 check(thumbnail_key=account_id::text || '/' || media_id::text || '/thumbnail-' || thumbnail_hash || '.jpg')
);
alter table staygrubby.media_backups enable row level security;
revoke all on staygrubby.media_backups from public,anon,authenticated;

-- Read-only resolver: Storage authorization never provisions an account.
create function staygrubby.media_owner() returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; sid uuid;
begin
 begin sid := nullif(auth.jwt()->>'session_id','')::uuid;
 exception when invalid_text_representation then return null; end;
 select l.account_id into owner from auth.users u
 join auth.sessions s on s.user_id=u.id
 join staygrubby.auth_account_links l on l.auth_user_id=u.id
 join staygrubby.accounts a on a.id=l.account_id
 where u.id=auth.uid() and s.id=sid and u.deleted_at is null
 and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now()) and a.status='active';
 return owner;
end $$;
revoke all on function staygrubby.media_owner() from public,anon;
grant execute on function staygrubby.media_owner() to authenticated;
grant select on staygrubby.media_backups to authenticated;
create policy own_media_manifests on staygrubby.media_backups for select to authenticated
using(account_id=(select staygrubby.media_owner()));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('cooking-photos','cooking-photos',false,2097152,array['image/jpeg']);

-- Shared account lock serializes object authorization with structured tombstones.
-- Operation-specific SELECT permits Storage deletion of retired objects without
-- allowing a download/list to expose those objects. No SQL object deletion occurs.
create function staygrubby.cooking_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; retired boolean;
begin
 if bucket is distinct from 'cooking-photos' or mode is null or mode not in ('read','write','delete') then return false; end if;
 if mode='write' and not storage.allow_any_operation(array['object.upload','object.upload_update']) then return false; end if;
 if mode='delete' and not storage.allow_any_operation(array['object.delete','object.delete_many']) then return false; end if;
 owner := staygrubby.media_owner(); if owner is null then return false; end if;
 perform 1 from staygrubby.accounts where id=owner for share;
 if staygrubby.media_owner() is distinct from owner then return false; end if;
 select m.deleted_at is not null or a.deleted_at is not null or d.deleted_at is not null
 into retired from staygrubby.media_backups b
 join staygrubby.media m on m.account_id=b.account_id and m.id=b.media_id
 join staygrubby.cooking_attempts a on a.account_id=m.account_id and a.id=m.attempt_id
 join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id
 where b.account_id=owner and not b.cleaned and path in (b.display_key,b.thumbnail_key);
 if not found then return false; end if;
 if mode='delete' then return retired; end if;
 if mode='read' and storage.allow_any_operation(array['object.delete','object.delete_many']) then return retired; end if;
 if mode='read' and not storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info',
   'object.head_authenticated_info','object.info_authenticated','object.list','object.list_v2','object.upload','object.upload_update'])
 then return false; end if;
 return not retired;
end $$;
revoke all on function staygrubby.cooking_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.cooking_object_allowed(text,text,text) to authenticated;
create policy cooking_photo_read on storage.objects for select to authenticated
using(staygrubby.cooking_object_allowed(bucket_id,name,'read'));
create policy cooking_photo_insert on storage.objects for insert to authenticated
with check(staygrubby.cooking_object_allowed(bucket_id,name,'write'));
create policy cooking_photo_update on storage.objects for update to authenticated
using(staygrubby.cooking_object_allowed(bucket_id,name,'write'))
with check(staygrubby.cooking_object_allowed(bucket_id,name,'write'));
create policy cooking_photo_delete on storage.objects for delete to authenticated
using(staygrubby.cooking_object_allowed(bucket_id,name,'delete'));

create function staygrubby.media_backup(action text,manifest jsonb default null) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; mid uuid; stored_media staygrubby.media%rowtype; stored_backup staygrubby.media_backups%rowtype; result jsonb;
begin
 owner := staygrubby.media_owner();
 if owner is null then raise exception 'Authenticated account required' using errcode='42501'; end if;
 if action='list' then perform 1 from staygrubby.accounts where id=owner for share;
 else perform 1 from staygrubby.accounts where id=owner for update; end if;
 if staygrubby.media_owner() is distinct from owner then raise exception 'Session unavailable' using errcode='42501'; end if;
 if action is null or action not in ('list','register','complete','cleaned') then raise exception 'Invalid action' using errcode='22023'; end if;
 if action<>'list' then
  if (manifest->>'accountID')::uuid is distinct from owner then raise exception 'Account mismatch' using errcode='42501'; end if;
  mid := (manifest->>'mediaID')::uuid;
  select * into stored_media from staygrubby.media where account_id=owner and id=mid;
  if not found then raise exception 'Media not accepted' using errcode='40001'; end if;
  if action in ('register','complete') and (stored_media.deleted_at is not null or not exists(
    select 1 from staygrubby.cooking_attempts a join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id
    where a.account_id=owner and a.id=stored_media.attempt_id and a.deleted_at is null and d.deleted_at is null))
  then raise exception 'Media retired' using errcode='40001'; end if;
  if action='register' then
   if manifest->>'displayHash' !~ '^[0-9a-f]{64}$' or manifest->>'thumbnailHash' !~ '^[0-9a-f]{64}$'
    or (manifest->>'displayBytes')::integer not between 1 and 2097152
    or (manifest->>'thumbnailBytes')::integer not between 1 and 2097152
   then raise exception 'Invalid integrity manifest' using errcode='22023'; end if;
   insert into staygrubby.media_backups(account_id,media_id,display_hash,thumbnail_hash,display_bytes,thumbnail_bytes,display_key,thumbnail_key)
   values(owner,mid,manifest->>'displayHash',manifest->>'thumbnailHash',(manifest->>'displayBytes')::integer,(manifest->>'thumbnailBytes')::integer,
    owner::text || '/' || mid::text || '/display-' || (manifest->>'displayHash') || '.jpg',
    owner::text || '/' || mid::text || '/thumbnail-' || (manifest->>'thumbnailHash') || '.jpg')
   on conflict(account_id,media_id) do nothing;
  end if;
  select * into stored_backup from staygrubby.media_backups where account_id=owner and media_id=mid;
  if not found then raise exception 'Manifest missing' using errcode='55000'; end if;
  if (stored_backup.display_hash,stored_backup.thumbnail_hash,stored_backup.display_bytes,stored_backup.thumbnail_bytes) is distinct from
   (manifest->>'displayHash',manifest->>'thumbnailHash',(manifest->>'displayBytes')::integer,(manifest->>'thumbnailBytes')::integer)
  then raise exception 'Immutable manifest mismatch' using errcode='23505'; end if;
  if action='complete' then
   if not exists(select 1 from storage.objects where bucket_id='cooking-photos' and name=stored_backup.display_key
     and (metadata->>'size')::bigint=stored_backup.display_bytes and metadata->>'mimetype'='image/jpeg')
    or not exists(select 1 from storage.objects where bucket_id='cooking-photos' and name=stored_backup.thumbnail_key
     and (metadata->>'size')::bigint=stored_backup.thumbnail_bytes and metadata->>'mimetype'='image/jpeg')
   then raise exception 'Bytes not backed up' using errcode='55000'; end if;
   update staygrubby.media_backups set ready=true where account_id=owner and media_id=mid;
  elsif action='cleaned' then
   if stored_media.deleted_at is null then raise exception 'Active media cannot be cleaned' using errcode='40001'; end if;
   if exists(select 1 from storage.objects where bucket_id='cooking-photos' and name in (stored_backup.display_key,stored_backup.thumbnail_key))
   then raise exception 'Storage cleanup pending' using errcode='55000'; end if;
   update staygrubby.media_backups set cleaned=true where account_id=owner and media_id=mid;
  end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('accountID',b.account_id,'mediaID',b.media_id,
  'displayHash',b.display_hash,'thumbnailHash',b.thumbnail_hash,'displayBytes',b.display_bytes,'thumbnailBytes',b.thumbnail_bytes,
  'displayKey',b.display_key,'thumbnailKey',b.thumbnail_key,'state',
  case when m.deleted_at is not null then 'deleted' when b.ready
   and exists(select 1 from storage.objects o where o.bucket_id='cooking-photos' and o.name=b.display_key and (o.metadata->>'size')::bigint=b.display_bytes and o.metadata->>'mimetype'='image/jpeg')
   and exists(select 1 from storage.objects o where o.bucket_id='cooking-photos' and o.name=b.thumbnail_key and (o.metadata->>'size')::bigint=b.thumbnail_bytes and o.metadata->>'mimetype'='image/jpeg')
   then 'ready' else 'pending' end) order by b.media_id),'[]'::jsonb)
 into result from staygrubby.media_backups b join staygrubby.media m on m.account_id=b.account_id and m.id=b.media_id
 where b.account_id=owner and not b.cleaned and (action='list' or b.media_id=mid);
 return jsonb_build_object('accountID',owner,'backups',result);
end $$;
revoke all on function staygrubby.media_backup(text,jsonb) from public,anon;
grant execute on function staygrubby.media_backup(text,jsonb) to authenticated;
create function api.media_backup(action text,manifest jsonb default null) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.media_backup(action,manifest) $$;
revoke all on function api.media_backup(text,jsonb) from public,anon;
grant execute on function api.media_backup(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Durable, self-only account deletion coordination. Privileged erasure remains
-- server-only; clients can neither choose an owner nor invoke finalization.
begin;

grant usage on schema api to service_role;

create table staygrubby.account_deletion_jobs (
 auth_user_id uuid primary key references auth.users(id) on delete cascade,
 account_id uuid not null unique,
 state text not null default 'requested'
  check (state in ('requested','apple_revoked','storage_cleared','account_erased')),
 object_keys jsonb not null default '[]'::jsonb check (jsonb_typeof(object_keys)='array'),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
alter table staygrubby.account_deletion_jobs enable row level security;
revoke all on staygrubby.account_deletion_jobs from public, anon, authenticated;

create function staygrubby.account_deletion_actor() returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := auth.uid(); sid uuid;
begin
 if actor is null then raise exception 'Authenticated session required' using errcode='42501'; end if;
 begin sid := nullif(auth.jwt()->>'session_id','')::uuid;
 exception when invalid_text_representation then
  raise exception 'Authenticated session required' using errcode='42501';
 end;
 if sid is null or not exists(
  select 1 from auth.users u join auth.sessions s on s.user_id=u.id
  where u.id=actor and s.id=sid and u.deleted_at is null
   and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now())
 ) then raise exception 'Authenticated session required' using errcode='42501'; end if;
 return actor;
end $$;
revoke all on function staygrubby.account_deletion_actor() from public,anon;
grant execute on function staygrubby.account_deletion_actor() to authenticated;

create function staygrubby.account_deletion_state() returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := staygrubby.account_deletion_actor(); job staygrubby.account_deletion_jobs%rowtype;
begin
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=actor;
 if found then
  return jsonb_build_object('pending',true,'account_id',job.account_id,'state',job.state);
 end if;
 return jsonb_build_object('pending',false);
end $$;
revoke all on function staygrubby.account_deletion_state() from public,anon;
grant execute on function staygrubby.account_deletion_state() to authenticated;

create function api.account_deletion_state() returns jsonb
language sql volatile security invoker set search_path='' as $$
 select staygrubby.account_deletion_state()
$$;
revoke all on function api.account_deletion_state() from public,anon;
grant execute on function api.account_deletion_state() to authenticated;

create function staygrubby.begin_account_deletion() returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := staygrubby.account_deletion_actor(); owner uuid; job staygrubby.account_deletion_jobs%rowtype; keys jsonb;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || actor::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=actor for update;
 if found then
  return jsonb_build_object('accountID',job.account_id,'state',job.state,'objectKeys',job.object_keys);
 end if;
 select l.account_id into owner from staygrubby.auth_account_links l where l.auth_user_id=actor;
 if owner is null then raise exception 'Account unavailable' using errcode='42501'; end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for update;
 if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(value order by value),'[]'::jsonb) into keys from (
  select display_key value from staygrubby.media_backups where account_id=owner and not cleaned
  union select thumbnail_key from staygrubby.media_backups where account_id=owner and not cleaned
 ) paths;
 insert into staygrubby.account_deletion_jobs(auth_user_id,account_id,object_keys)
 values(actor,owner,keys) returning * into job;
 update staygrubby.accounts set status='deleting' where id=owner;
 return jsonb_build_object('accountID',job.account_id,'state',job.state,'objectKeys',job.object_keys);
end $$;
revoke all on function staygrubby.begin_account_deletion() from public,anon;
grant execute on function staygrubby.begin_account_deletion() to authenticated;

create function api.begin_account_deletion() returns jsonb
language sql volatile security invoker set search_path='' as $$
 select staygrubby.begin_account_deletion()
$$;
revoke all on function api.begin_account_deletion() from public,anon;
grant execute on function api.begin_account_deletion() to authenticated;

create function staygrubby.advance_account_deletion(target_auth_user uuid,target_state text) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype; current_step integer; next_step integer;
begin
 if target_state not in ('apple_revoked','storage_cleared') then raise exception 'Invalid deletion stage' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 current_step := case job.state when 'requested' then 0 when 'apple_revoked' then 1 when 'storage_cleared' then 2 else 3 end;
 next_step := case target_state when 'apple_revoked' then 1 else 2 end;
 if next_step > current_step then
  if next_step <> current_step + 1 then raise exception 'Deletion stage out of order' using errcode='55000'; end if;
  update staygrubby.account_deletion_jobs set state=target_state,updated_at=clock_timestamp()
   where auth_user_id=target_auth_user returning * into job;
 end if;
 return jsonb_build_object('accountID',job.account_id,'state',job.state,'objectKeys',job.object_keys);
end $$;
revoke all on function staygrubby.advance_account_deletion(uuid,text) from public,anon,authenticated;
grant execute on function staygrubby.advance_account_deletion(uuid,text) to service_role;

create function api.advance_account_deletion(target_auth_user uuid,target_state text) returns jsonb
language sql volatile security definer set search_path='' as $$
 select staygrubby.advance_account_deletion(target_auth_user,target_state)
$$;
revoke all on function api.advance_account_deletion(uuid,text) from public,anon,authenticated;
grant execute on function api.advance_account_deletion(uuid,text) to service_role;

create function staygrubby.erase_account_data(target_auth_user uuid) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 if job.state='account_erased' then return jsonb_build_object('accountID',job.account_id,'state',job.state); end if;
 if job.state<>'storage_cleared' then raise exception 'Storage cleanup required' using errcode='55000'; end if;
 if exists(select 1 from storage.objects where bucket_id='cooking-photos'
           and (name=job.account_id::text or name like job.account_id::text || '/%'))
 then raise exception 'Storage cleanup incomplete' using errcode='55000'; end if;
 delete from staygrubby.accounts where id=job.account_id and status='deleting';
 if found or not exists(select 1 from staygrubby.accounts where id=job.account_id) then
  update staygrubby.account_deletion_jobs set state='account_erased',updated_at=clock_timestamp()
   where auth_user_id=target_auth_user returning * into job;
 else raise exception 'Account deletion refused' using errcode='55000';
 end if;
 return jsonb_build_object('accountID',job.account_id,'state',job.state);
end $$;
revoke all on function staygrubby.erase_account_data(uuid) from public,anon,authenticated;
grant execute on function staygrubby.erase_account_data(uuid) to service_role;

create function api.erase_account_data(target_auth_user uuid) returns jsonb
language sql volatile security definer set search_path='' as $$
 select staygrubby.erase_account_data(target_auth_user)
$$;
revoke all on function api.erase_account_data(uuid) from public,anon,authenticated;
grant execute on function api.erase_account_data(uuid) to service_role;

notify pgrst,'reload schema';
commit;
-- Optional Dish metadata only. No new tables, grants, owners, ranks or evidence.
-- Existing clients omit cuisine; preserve it on their updates. New clients send
-- an explicit JSON null to remove it. Account ownership/deletion follows Dish.
begin;
alter table staygrubby.dishes add column cuisine jsonb;
alter table staygrubby.dishes add constraint dish_cuisine_value check (
 cuisine is null or (
  jsonb_typeof(cuisine)='object' and cuisine - array['id','label'] = '{}'::jsonb
  and jsonb_typeof(cuisine->'id')='string' and length(cuisine->>'id') between 1 and 160
  and jsonb_typeof(cuisine->'label')='string' and length(btrim(cuisine->>'label')) between 1 and 80
  and cuisine ? 'id' and cuisine ? 'label'
 )
);

create or replace function staygrubby.apply_cooking_operation(envelope jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 owner uuid; revision bigint; operation uuid; installation uuid; predecessor uuid; expected bigint;
 payload_bytes bytea; changes jsonb; row jsonb; data jsonb; entity text; identity text; target text;
 existing staygrubby.sync_operations%rowtype; prior staygrubby.sync_operations%rowtype; result jsonb; known boolean;
begin
 owner := (staygrubby.provision_account()->>'account_id')::uuid;
 select sync_revision into revision from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck live session after the account lock wait.
 if (envelope->>'accountID')::uuid is distinct from owner then
  raise exception 'Account mismatch' using errcode='42501'; end if;
 if not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null)
 then raise exception 'Restore required' using errcode='55000'; end if;
 operation := (envelope->>'operationID')::uuid; installation := (envelope->>'storeID')::uuid;
 expected := (envelope->>'expectedRevision')::bigint; predecessor := (envelope->>'predecessorID')::uuid;
 if operation is null or installation is null or expected is null or expected<0 or coalesce(envelope->>'kind','')=''
 then raise exception 'Invalid operation' using errcode='22023'; end if;
 payload_bytes := decode(envelope->>'payload','base64');
 if payload_bytes is null or octet_length(payload_bytes)>8388608
  or encode(sha256(payload_bytes),'hex') is distinct from envelope->>'payloadHash'
 then raise exception 'Invalid payload hash or size' using errcode='22023'; end if;
 select * into existing from staygrubby.sync_operations where account_id=owner and operation_id=operation;
 if found then
  if (existing.store_id,existing.kind,existing.payload_hash,existing.expected_revision,existing.predecessor_id)
   is distinct from (installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor)
  then raise exception 'Operation identity reused' using errcode='23505'; end if;
  return existing.receipt;
 end if;
 if predecessor is not null then
  select * into prior from staygrubby.sync_operations where account_id=owner and operation_id=predecessor and store_id=installation;
  if not found then raise exception 'Invalid predecessor' using errcode='22023'; end if;
 end if;
 if expected<>revision and not (predecessor is not null and prior.accepted_revision=revision
   and expected between prior.expected_revision and prior.accepted_revision)
 then raise exception 'Revision conflict' using errcode='40001'; end if;
 changes := convert_from(payload_bytes,'UTF8')::jsonb;
 if jsonb_typeof(changes->'upserts') is distinct from 'array' or jsonb_typeof(changes->'deletions') is distinct from 'array'
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')>20000
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')=0
 then raise exception 'Invalid change set' using errcode='22023'; end if;
 if exists(select 1 from jsonb_array_elements(changes->'upserts') r group by r->'reference' having count(*)>1)
  or exists(select 1 from jsonb_array_elements(changes->'deletions') r group by r having count(*)>1)
 then raise exception 'Duplicate reference' using errcode='22023'; end if;
 -- Deletions first: free active Source/version uniqueness, never physically remove identities.
 for row in select value from jsonb_array_elements(changes->'deletions') loop
  entity := row->>'entity'; identity := row->>'key';
  target := case entity when 'dish' then 'dishes' when 'source' then 'dish_sources'
   when 'attempt' then 'cooking_attempts' when 'rankedItem' then 'ranked_items'
   when 'comparison' then 'comparisons' when 'media' then 'media' when 'tag' then 'tags' end;
  if target is null then raise exception 'Infrastructure deletion forbidden' using errcode='22023'; end if;
  if entity='tag' then
   update staygrubby.tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
   if not found and not exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity)
   then raise exception 'Unknown deletion' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
  else
   execute format('update staygrubby.%I set deleted_at=clock_timestamp() where account_id=$1 and id=$2 and deleted_at is null',target) using owner,identity::uuid;
   execute format('select exists(select 1 from staygrubby.%I where account_id=$1 and id=$2)',target) into known using owner,identity::uuid;
   if not known then raise exception 'Unknown deletion' using errcode='22023'; end if;
   if entity='attempt' then
    update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid and deleted_at is null;
   end if;
  end if;
 end loop;
 for row in select value from jsonb_array_elements(changes->'upserts') loop
  entity := row->'reference'->>'entity'; identity := row->'reference'->>'key';
  data := convert_from(decode(row->>'data','base64'),'UTF8')::jsonb;
  if identity is null or (entity<>'legacyArchive' and jsonb_typeof(data) is distinct from 'object')
  then raise exception 'Invalid record' using errcode='22023'; end if;
  case entity
  when 'ranking' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.rankings where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.rankings as current(account_id,id,name,created_at_ref,role)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,'historical')
    on conflict(account_id,id) do update set name=excluded.name,created_at_ref=excluded.created_at_ref
    where (current.name,current.created_at_ref) is distinct from (excluded.name,excluded.created_at_ref);
  when 'dish' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dishes where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.dishes as current(account_id,id,name,default_course_code,created_at_ref,source_id,cuisine)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'defaultCategoryCode')::text,(data->>'createdAt')::double precision,(data->>'sourceID')::uuid,nullif(data->'cuisine','null'::jsonb))
    on conflict(account_id,id) do update set name=excluded.name,default_course_code=excluded.default_course_code,created_at_ref=excluded.created_at_ref,source_id=excluded.source_id,cuisine=case when data ? 'cuisine' then excluded.cuisine else current.cuisine end
    where (current.name,current.default_course_code,current.created_at_ref,current.source_id,current.cuisine) is distinct from (excluded.name,excluded.default_course_code,excluded.created_at_ref,excluded.source_id,case when data ? 'cuisine' then excluded.cuisine else current.cuisine end);
  when 'source' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dish_sources where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.dish_sources as current(account_id,id,type_code,created_at_ref,updated_at_ref,dish_id,cookbook_title,cookbook_authors,cookbook_recipe_name,cookbook_page,restaurant_name,restaurant_dish_name,restaurant_location,online_recipe_name,online_website,online_url,social_creator,social_platform,social_url,social_dish_name,friend_name,friend_note,other_name,other_details)
    values(owner,(data->>'id')::uuid,(data->>'typeCode')::text,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'dishID')::uuid,(data->>'cookbookTitle')::text,(data->>'cookbookAuthors')::text,(data->>'cookbookRecipeName')::text,(data->>'cookbookPage')::text,(data->>'restaurantName')::text,(data->>'restaurantDishName')::text,(data->>'restaurantLocation')::text,(data->>'onlineRecipeName')::text,(data->>'onlineWebsite')::text,(data->>'onlineURL')::text,(data->>'socialCreator')::text,(data->>'socialPlatform')::text,(data->>'socialURL')::text,(data->>'socialDishName')::text,(data->>'friendName')::text,(data->>'friendNote')::text,(data->>'otherName')::text,(data->>'otherDetails')::text)
    on conflict(account_id,id) do update set type_code=excluded.type_code,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,dish_id=excluded.dish_id,cookbook_title=excluded.cookbook_title,cookbook_authors=excluded.cookbook_authors,cookbook_recipe_name=excluded.cookbook_recipe_name,cookbook_page=excluded.cookbook_page,restaurant_name=excluded.restaurant_name,restaurant_dish_name=excluded.restaurant_dish_name,restaurant_location=excluded.restaurant_location,online_recipe_name=excluded.online_recipe_name,online_website=excluded.online_website,online_url=excluded.online_url,social_creator=excluded.social_creator,social_platform=excluded.social_platform,social_url=excluded.social_url,social_dish_name=excluded.social_dish_name,friend_name=excluded.friend_name,friend_note=excluded.friend_note,other_name=excluded.other_name,other_details=excluded.other_details
    where (current.type_code,current.created_at_ref,current.updated_at_ref,current.dish_id,current.cookbook_title,current.cookbook_authors,current.cookbook_recipe_name,current.cookbook_page,current.restaurant_name,current.restaurant_dish_name,current.restaurant_location,current.online_recipe_name,current.online_website,current.online_url,current.social_creator,current.social_platform,current.social_url,current.social_dish_name,current.friend_name,current.friend_note,current.other_name,current.other_details) is distinct from (excluded.type_code,excluded.created_at_ref,excluded.updated_at_ref,excluded.dish_id,excluded.cookbook_title,excluded.cookbook_authors,excluded.cookbook_recipe_name,excluded.cookbook_page,excluded.restaurant_name,excluded.restaurant_dish_name,excluded.restaurant_location,excluded.online_recipe_name,excluded.online_website,excluded.online_url,excluded.social_creator,excluded.social_platform,excluded.social_url,excluded.social_dish_name,excluded.friend_name,excluded.friend_note,excluded.other_name,excluded.other_details);
  when 'rankedItem' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.ranked_items where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.ranked_items as current(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty,session_diagnostics)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,(data->>'strength')::double precision,(data->>'uncertainty')::double precision,decode(data->>'sessionDiagnosticsData','base64'))
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,name=excluded.name,created_at_ref=excluded.created_at_ref,strength=excluded.strength,uncertainty=excluded.uncertainty,session_diagnostics=excluded.session_diagnostics
    where (current.ranking_id,current.name,current.created_at_ref,current.strength,current.uncertainty,current.session_diagnostics) is distinct from (excluded.ranking_id,excluded.name,excluded.created_at_ref,excluded.strength,excluded.uncertainty,excluded.session_diagnostics);
  when 'attempt' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.cooking_attempts where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.cooking_attempts as current(account_id,id,dish_id,ranked_item_id,cooked_at_ref,version_title,notes,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import)
    values(owner,(data->>'id')::uuid,(data->>'dishID')::uuid,(data->>'rankedItemID')::uuid,(data->>'cookedAt')::double precision,(data->>'versionTitle')::text,(data->>'notes')::text,(data->>'categoryCode')::text,(data->>'sequenceNumber')::integer,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'isLegacyImport')::boolean)
    on conflict(account_id,id) do update set dish_id=excluded.dish_id,ranked_item_id=excluded.ranked_item_id,cooked_at_ref=excluded.cooked_at_ref,version_title=excluded.version_title,notes=excluded.notes,course_code=excluded.course_code,sequence_number=excluded.sequence_number,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,is_legacy_import=excluded.is_legacy_import
    where (current.dish_id,current.ranked_item_id,current.cooked_at_ref,current.version_title,current.notes,current.course_code,current.sequence_number,current.created_at_ref,current.updated_at_ref,current.is_legacy_import) is distinct from (excluded.dish_id,excluded.ranked_item_id,excluded.cooked_at_ref,excluded.version_title,excluded.notes,excluded.course_code,excluded.sequence_number,excluded.created_at_ref,excluded.updated_at_ref,excluded.is_legacy_import);
   if jsonb_typeof(data->'tagKeys') is distinct from 'array' then raise exception 'Invalid memberships' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid
    and deleted_at is null and not (data->'tagKeys' ? tag_key);
   insert into staygrubby.attempt_tags as current(account_id,attempt_id,tag_key)
    select owner,identity::uuid,value from jsonb_array_elements_text(data->'tagKeys')
    on conflict(account_id,attempt_id,tag_key) do update set deleted_at=null where current.deleted_at is not null;
  when 'comparison' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.comparisons where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.comparisons as current(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'firstItemID')::uuid,(data->>'secondItemID')::uuid,(data->>'preferredItemID')::uuid,(data->>'isTie')::boolean,(data->>'timestamp')::double precision)
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,first_item_id=excluded.first_item_id,second_item_id=excluded.second_item_id,preferred_item_id=excluded.preferred_item_id,is_tie=excluded.is_tie,timestamp_ref=excluded.timestamp_ref
    where (current.ranking_id,current.first_item_id,current.second_item_id,current.preferred_item_id,current.is_tie,current.timestamp_ref) is distinct from (excluded.ranking_id,excluded.first_item_id,excluded.second_item_id,excluded.preferred_item_id,excluded.is_tie,excluded.timestamp_ref);
  when 'media' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.media where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.media as current(account_id,id,attempt_id,kind_code,display_filename,thumbnail_filename,pixel_width,pixel_height,sort_order,created_at_ref)
    values(owner,(data->>'id')::uuid,(data->>'attemptID')::uuid,(data->>'kindCode')::text,(data->>'displayFilename')::text,(data->>'thumbnailFilename')::text,(data->>'pixelWidth')::integer,(data->>'pixelHeight')::integer,(data->>'sortOrder')::integer,(data->>'createdAt')::double precision)
    on conflict(account_id,id) do update set attempt_id=excluded.attempt_id,kind_code=excluded.kind_code,display_filename=excluded.display_filename,thumbnail_filename=excluded.thumbnail_filename,pixel_width=excluded.pixel_width,pixel_height=excluded.pixel_height,sort_order=excluded.sort_order,created_at_ref=excluded.created_at_ref
    where (current.attempt_id,current.kind_code,current.display_filename,current.thumbnail_filename,current.pixel_width,current.pixel_height,current.sort_order,current.created_at_ref) is distinct from (excluded.attempt_id,excluded.kind_code,excluded.display_filename,excluded.thumbnail_filename,excluded.pixel_width,excluded.pixel_height,excluded.sort_order,excluded.created_at_ref);
  when 'tag' then
   if data->>'key' is distinct from identity then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.tags as current(account_id,tag_key,kind_code,value,label)
    values(owner,identity,data->>'kindCode',data->>'value',data->>'label')
    on conflict(account_id,tag_key) do update set kind_code=excluded.kind_code,value=excluded.value,label=excluded.label
    where (current.kind_code,current.value,current.label) is distinct from (excluded.kind_code,excluded.value,excluded.label);
  when 'library' then
   if identity<>'local' or data->>'key' is distinct from 'local' or (data->>'bridgeVersion')::integer is distinct from 1
    or not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null
     and global_ranking_id=(data->>'globalRankingID')::uuid)
   then raise exception 'Library identity immutable' using errcode='55000'; end if;
  when 'legacyArchive' then
   if identity<>'items' or jsonb_typeof(data) is distinct from 'array'
    or exists(select 1 from jsonb_array_elements(data) v where jsonb_typeof(v)<>'number')
   then raise exception 'Invalid legacy archive' using errcode='22023'; end if;
   update staygrubby.account_libraries set legacy_item_dates=data where account_id=owner and legacy_item_dates is distinct from data;
  else raise exception 'Unknown entity' using errcode='22023';
  end case;
 end loop;
 -- A complete live graph may not reference any absent or tombstoned parent.
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id and r.role='global' and r.deleted_at is null
    where l.account_id=owner and l.deleted_at is null)
 then raise exception 'Invalid global library' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null and (r.source_id is not null and not exists(select 1 from staygrubby.dish_sources p where p.account_id=owner and p.id=r.source_id and p.dish_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.source_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.rankings p where p.account_id=owner and p.id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.ranked_item_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.first_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.second_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.media r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null) or not exists(select 1 from staygrubby.tags p where p.account_id=owner and p.tag_key=r.tag_key and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r join staygrubby.account_libraries l on l.account_id=r.account_id and l.global_ranking_id=r.ranking_id
 where r.account_id=owner and r.deleted_at is null and not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.ranked_item_id=r.id and a.deleted_at is null))
 then raise exception 'Orphan cooking item' using errcode='55000'; end if;
 update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner returning sync_revision into revision;
 result := jsonb_build_object('operationID',operation,'storeID',installation,'accountID',owner,'payloadHash',envelope->>'payloadHash','revision',revision);
 insert into staygrubby.sync_operations(account_id,operation_id,store_id,kind,payload_hash,expected_revision,predecessor_id,accepted_revision,receipt)
  values(owner,operation,installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor,revision,result);
 return result;
end $$;
create or replace function staygrubby.open_account_library() returns jsonb
language plpgsql volatile security definer set search_path = '' set extra_float_digits=3 as $$
declare
 receipt jsonb; owner uuid; ranking uuid; graph jsonb;
begin
 -- Same authenticated identity/live-session check and per-user lock as provisioning.
 receipt := staygrubby.provision_account(); owner := (receipt->>'account_id')::uuid;
 perform 1 from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck session after snapshot/apply serialization.
 if not exists(select 1 from staygrubby.account_libraries l where l.account_id=owner) then
  if exists(select 1 from staygrubby.rankings r where r.account_id=owner)
   or exists(select 1 from staygrubby.dishes r where r.account_id=owner)
   or exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner)
   or exists(select 1 from staygrubby.ranked_items r where r.account_id=owner)
   or exists(select 1 from staygrubby.comparisons r where r.account_id=owner)
   or exists(select 1 from staygrubby.dish_sources r where r.account_id=owner)
   or exists(select 1 from staygrubby.tags r where r.account_id=owner)
   or exists(select 1 from staygrubby.media r where r.account_id=owner)
   or exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner)
  then raise exception 'Account library is incomplete; initialization refused' using errcode='55000'; end if;
  ranking := gen_random_uuid();
  insert into staygrubby.rankings(account_id,id,name,created_at_ref,role)
   values(owner,ranking,'My Cooking',extract(epoch from (now()-timestamptz '2001-01-01 00:00:00+00')),'global');
  insert into staygrubby.account_libraries(account_id,library_key,global_ranking_id,bridge_version)
   values(owner,'local',ranking,1);
  update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner;
 end if;
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id
    where l.account_id=owner and l.deleted_at is null and r.deleted_at is null and r.role='global')
 then raise exception 'Account library unavailable' using errcode='55000'; end if;
 receipt := staygrubby.provision_account();
 select jsonb_build_object('formatVersion',1,'accountID',owner,'deletions',coalesce((select jsonb_agg(jsonb_build_object('entity',d.entity,'key',d.key)) from (select 'ranking'::text entity,id::text key from staygrubby.rankings where account_id=owner and deleted_at is not null union all select 'dish'::text entity,id::text key from staygrubby.dishes where account_id=owner and deleted_at is not null union all select 'attempt'::text entity,id::text key from staygrubby.cooking_attempts where account_id=owner and deleted_at is not null union all select 'rankedItem'::text entity,id::text key from staygrubby.ranked_items where account_id=owner and deleted_at is not null union all select 'comparison'::text entity,id::text key from staygrubby.comparisons where account_id=owner and deleted_at is not null union all select 'source'::text entity,id::text key from staygrubby.dish_sources where account_id=owner and deleted_at is not null union all select 'tag'::text entity,tag_key::text key from staygrubby.tags where account_id=owner and deleted_at is not null union all select 'media'::text entity,id::text key from staygrubby.media where account_id=owner and deleted_at is not null) d),'[]'::jsonb),
 'libraries',coalesce((select jsonb_agg(jsonb_build_object('key',r.library_key,'globalRankingID',r.global_ranking_id,'bridgeVersion',r.bridge_version)) from staygrubby.account_libraries r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'rankings',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref)) from staygrubby.rankings r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'dishes',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'defaultCategoryCode',r.default_course_code,'createdAt',r.created_at_ref,'sourceID',r.source_id,'cuisine',r.cuisine)) from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'rankedItemID',r.ranked_item_id,'cookedAt',r.cooked_at_ref,'versionTitle',r.version_title,'notes',r.notes,'categoryCode',r.course_code,'sequenceNumber',r.sequence_number,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'isLegacyImport',r.is_legacy_import,'dishID',r.dish_id,'tagKeys',coalesce((select jsonb_agg(t.tag_key order by t.tag_key) from staygrubby.attempt_tags t where t.account_id=owner and t.attempt_id=r.id and t.deleted_at is null),'[]'::jsonb))) from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref,'strength',r.strength,'uncertainty',r.uncertainty,'sessionDiagnosticsData',replace(encode(r.session_diagnostics,'base64'),E'\n',''),'rankingID',r.ranking_id)) from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'comparisons',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'firstItemID',r.first_item_id,'secondItemID',r.second_item_id,'preferredItemID',r.preferred_item_id,'isTie',r.is_tie,'timestamp',r.timestamp_ref,'rankingID',r.ranking_id)) from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'tags',coalesce((select jsonb_agg(jsonb_build_object('key',r.tag_key,'kindCode',r.kind_code,'value',r.value,'label',r.label)) from staygrubby.tags r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'media',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'kindCode',r.kind_code,'displayFilename',r.display_filename,'thumbnailFilename',r.thumbnail_filename,'pixelWidth',r.pixel_width,'pixelHeight',r.pixel_height,'sortOrder',r.sort_order,'createdAt',r.created_at_ref,'attemptID',r.attempt_id)) from staygrubby.media r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'typeCode',r.type_code,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'dishID',r.dish_id,'cookbookTitle',r.cookbook_title,'cookbookAuthors',r.cookbook_authors,'cookbookRecipeName',r.cookbook_recipe_name,'cookbookPage',r.cookbook_page,'restaurantName',r.restaurant_name,'restaurantDishName',r.restaurant_dish_name,'restaurantLocation',r.restaurant_location,'onlineRecipeName',r.online_recipe_name,'onlineWebsite',r.online_website,'onlineURL',r.online_url,'socialCreator',r.social_creator,'socialPlatform',r.social_platform,'socialURL',r.social_url,'socialDishName',r.social_dish_name,'friendName',r.friend_name,'friendNote',r.friend_note,'otherName',r.other_name,'otherDetails',r.other_details)) from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'legacyItemDates',(select l.legacy_item_dates from staygrubby.account_libraries l where l.account_id=owner)) into graph;
 return jsonb_build_object('account',receipt,'graph',graph);
end $$;

notify pgrst,'reload schema';
commit;
-- Optional social identity, separate from the private cooking/sync graph.
begin;
alter table staygrubby.profiles add column discoverable boolean not null default false;
create table staygrubby.username_reservations (
 username text primary key,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 expires_at timestamptz not null
);
alter table staygrubby.username_reservations enable row level security;
revoke all on staygrubby.username_reservations from public,anon,authenticated;

create function staygrubby.social_actor() returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := staygrubby.account_deletion_actor(); owner uuid;
begin
 select l.account_id into owner from staygrubby.auth_account_links l
 join staygrubby.accounts a on a.id=l.account_id where l.auth_user_id=actor and a.status='active';
 if owner is null then raise exception 'Social account unavailable' using errcode='42501'; end if;
 return owner;
end $$;
revoke all on function staygrubby.social_actor() from public,anon,authenticated;

create function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); label text; handle text; previous text; visible boolean; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='save' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
  label := btrim(regexp_replace(coalesce(payload->>'displayName',''),'[[:space:]]+',' ','g'));
  handle := lower(btrim(coalesce(payload->>'username','')));
  if left(handle,1)='@' then handle:=substring(handle from 2); end if;
  visible := coalesce((payload->>'discoverable')::boolean,false);
  if length(label) not between 1 and 50 or label ~ '[[:cntrl:]]'
   or length(handle) not between 3 and 24 or handle !~ '^[a-z0-9]+([_][a-z0-9]+)*$'
  then raise exception 'Use a name up to 50 characters and a 3-24 character username with letters, numbers and single underscores' using errcode='22023'; end if;
  if replace(handle,'_','')=any(array['staygrubby','staygrubbyapp','admin','administrator','support','privacy','help','moderator','system','official','staygrubbysupport'])
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  -- A handle lock serializes claims, including reservations and returning owners.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:username:'||handle,0));
  if exists(select 1 from staygrubby.username_reservations r where r.username=handle and r.account_id<>owner and r.expires_at>now())
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  select username into previous from staygrubby.profiles where account_id=owner for update;
  update staygrubby.profiles set display_name=label,username=handle,discoverable=visible where account_id=owner;
  if previous is not null and previous<>handle then
   insert into staygrubby.username_reservations(username,account_id,expires_at) values(previous,owner,now()+interval '30 days')
   on conflict(username) do update set account_id=excluded.account_id,expires_at=excluded.expires_at;
  end if;
 elsif action<>'get' then raise exception 'Unknown identity action' using errcode='22023'; end if;
 select jsonb_build_object('displayName',p.display_name,'username',p.username,'discoverable',p.discoverable) into result
 from staygrubby.profiles p where p.account_id=owner and p.deleted_at is null;
 if result is null then raise exception 'Profile unavailable' using errcode='42501'; end if;
 return result;
end $$;
revoke all on function staygrubby.social_identity(text,jsonb) from public,anon;
grant execute on function staygrubby.social_identity(text,jsonb) to authenticated;
create function api.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_identity(action,payload) $$;
revoke all on function api.social_identity(text,jsonb) from public,anon;
grant execute on function api.social_identity(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
begin;
create table staygrubby.friendships (
 low_id uuid not null references staygrubby.accounts(id) on delete cascade,
 high_id uuid not null references staygrubby.accounts(id) on delete cascade,
 requester_id uuid not null references staygrubby.accounts(id) on delete cascade,
 state text not null check(state in ('pending','friends','declined','cancelled','removed')),
 updated_at timestamptz not null default now(),
 primary key(low_id,high_id), check(low_id<high_id),check(requester_id in (low_id,high_id))
);
create table staygrubby.social_blocks (
 blocker_id uuid not null references staygrubby.accounts(id) on delete cascade,
 blocked_id uuid not null references staygrubby.accounts(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(blocker_id,blocked_id),check(blocker_id<>blocked_id)
);
alter table staygrubby.friendships enable row level security;
alter table staygrubby.social_blocks enable row level security;
revoke all on staygrubby.friendships,staygrubby.social_blocks from public,anon,authenticated;
create index friendships_recipient on staygrubby.friendships(high_id,state);
create index social_blocks_target on staygrubby.social_blocks(blocked_id);

create function staygrubby.social_blocked(a uuid,b uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_blocks where (blocker_id=a and blocked_id=b) or (blocker_id=b and blocked_id=a))
$$;
revoke all on function staygrubby.social_blocked(uuid,uuid) from public,anon,authenticated;
create function staygrubby.social_person(viewer uuid,target uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,
 'relationship',case when f.state='friends' then 'friends' when f.state='pending' and f.requester_id=viewer then 'outgoing' when f.state='pending' then 'incoming' else 'none' end)
 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id
 left join staygrubby.friendships f on f.low_id=least(viewer,target) and f.high_id=greatest(viewer,target)
 where p.account_id=target and p.username is not null and p.deleted_at is null and a.status='active'
 and not staygrubby.social_blocked(viewer,target)
 and (p.discoverable or viewer=target or f.state in ('friends','pending'))
$$;
revoke all on function staygrubby.social_person(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_people(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); peer uuid; lo uuid; hi uuid; relation staygrubby.friendships%rowtype; query text; people jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid social request' using errcode='22023'; end if;
 if not exists(select 1 from staygrubby.profiles where account_id=owner and username is not null and deleted_at is null)
 then raise exception 'Set up a social identity first' using errcode='22023'; end if;
 if action in ('search','friends','incoming','outgoing') then
  query:=lower(btrim(coalesce(payload->>'query',''))); if left(query,1)='@' then query:=substring(query from 2); end if;
  if action='search' and (length(query)<2 or length(query)>50) then return jsonb_build_object('people','[]'::jsonb); end if;
  select coalesce(jsonb_agg(card order by card->>'username'),'[]'::jsonb) into people from (
   select staygrubby.social_person(owner,p.account_id) card from staygrubby.profiles p
   left join staygrubby.friendships f on f.low_id=least(owner,p.account_id) and f.high_id=greatest(owner,p.account_id)
   where p.account_id<>owner and p.username is not null and p.deleted_at is null
    and p.username>coalesce(payload->>'afterUsername','')
    and ((action='search' and p.discoverable and position(query in p.username)>0)
     or(action='friends' and f.state='friends')
     or(action='incoming' and f.state='pending' and f.requester_id<>owner)
     or(action='outgoing' and f.state='pending' and f.requester_id=owner))
   order by p.username limit 50
  ) r where card is not null;
  return jsonb_build_object('people',people,'nextCursor',case when jsonb_array_length(people)=50 then people->49->>'username' end);
 elsif action='blocked' then
  select coalesce(jsonb_agg(jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,'relationship','blocked') order by p.username),'[]'::jsonb)
  into people from staygrubby.social_blocks b join staygrubby.profiles p on p.account_id=b.blocked_id
  join staygrubby.accounts a on a.id=p.account_id where b.blocker_id=owner and a.status='active' and p.deleted_at is null;
  return jsonb_build_object('people',people);
 end if;
 peer:=(payload->>'peerID')::uuid;
 if peer is null or peer=owner then raise exception 'Invalid person' using errcode='22023'; end if;
 lo:=least(owner,peer);hi:=greatest(owner,peer);
 if action='profile' then
  people:=staygrubby.social_person(owner,peer);
  if people is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  return jsonb_build_object('people',jsonb_build_array(people));
 end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||lo::text||':'||hi::text,0));
 perform staygrubby.social_actor(); -- Recheck live Auth after waiting on the pair lock.
 -- Account deletion locks the account row; recheck active state after pair serialization.
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
 select * into relation from staygrubby.friendships where low_id=lo and high_id=hi for update;
 if action='unblock' then
  delete from staygrubby.social_blocks where blocker_id=owner and blocked_id=peer;
  return jsonb_build_object('people','[]'::jsonb);
 elsif action='block' then
  if not exists(select 1 from staygrubby.social_blocks where blocker_id=owner and blocked_id=peer)
   and staygrubby.social_person(owner,peer) is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  insert into staygrubby.social_blocks(blocker_id,blocked_id) values(owner,peer) on conflict do nothing;
  update staygrubby.friendships set state='removed',updated_at=now() where low_id=lo and high_id=hi;
  return jsonb_build_object('people','[]'::jsonb);
 end if;
 if staygrubby.social_blocked(owner,peer) then raise exception 'Person unavailable' using errcode='42501'; end if;
 if action='request' then
  if staygrubby.social_person(owner,peer) is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  if relation.state='pending' and relation.requester_id<>owner then
   update staygrubby.friendships set state='friends',updated_at=now() where low_id=lo and high_id=hi;
  elsif relation.state in ('friends','pending') then null; -- Idempotent same-direction request.
  else
   if relation.state='declined' and relation.requester_id=owner and relation.updated_at>now()-interval '24 hours'
   then raise exception 'Wait before requesting again' using errcode='40001'; end if;
   if not exists(select 1 from staygrubby.profiles where account_id=peer and discoverable and deleted_at is null)
   then raise exception 'Person unavailable' using errcode='42501'; end if;
   insert into staygrubby.friendships(low_id,high_id,requester_id,state) values(lo,hi,owner,'pending')
   on conflict(low_id,high_id) do update set requester_id=excluded.requester_id,state='pending',updated_at=now();
  end if;
 elsif action in ('accept','decline') then
  if relation.state is distinct from 'pending' or relation.requester_id=owner
  then raise exception 'Request changed; refresh' using errcode='40001'; end if;
  update staygrubby.friendships set state=case action when 'accept' then 'friends' else 'declined' end,updated_at=now() where low_id=lo and high_id=hi;
 elsif action='cancel' then
  if relation.state is distinct from 'pending' or relation.requester_id<>owner then raise exception 'Request changed; refresh' using errcode='40001'; end if;
  update staygrubby.friendships set state='cancelled',updated_at=now() where low_id=lo and high_id=hi;
 elsif action='remove' then
  if relation.state is distinct from 'friends' then raise exception 'Friendship changed; refresh' using errcode='40001'; end if;
  update staygrubby.friendships set state='removed',updated_at=now() where low_id=lo and high_id=hi;
 else raise exception 'Unknown social action' using errcode='22023'; end if;
 people:=staygrubby.social_person(owner,peer);
 return jsonb_build_object('people',case when people is null then '[]'::jsonb else jsonb_build_array(people) end);
end $$;
revoke all on function staygrubby.social_people(text,jsonb) from public,anon;
grant execute on function staygrubby.social_people(text,jsonb) to authenticated;
create function api.social_people(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_people(action,payload) $$;
revoke all on function api.social_people(text,jsonb) from public,anon;
grant execute on function api.social_people(text,jsonb) to authenticated;
create or replace function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); label text; handle text; previous text; visible boolean; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='save' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
  label := btrim(regexp_replace(coalesce(payload->>'displayName',''),'[[:space:]]+',' ','g'));
  handle := lower(btrim(coalesce(payload->>'username','')));
  if left(handle,1)='@' then handle:=substring(handle from 2); end if;
  visible := coalesce((payload->>'discoverable')::boolean,false);
  if length(label) not between 1 and 50 or label ~ '[[:cntrl:]]'
   or length(handle) not between 3 and 24 or handle !~ '^[a-z0-9]+([_][a-z0-9]+)*$'
  then raise exception 'Use a name up to 50 characters and a 3-24 character username with letters, numbers and single underscores' using errcode='22023'; end if;
  if replace(handle,'_','')=any(array['staygrubby','staygrubbyapp','admin','administrator','support','privacy','help','moderator','system','official','staygrubbysupport'])
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  -- A handle lock serializes claims, including reservations and returning owners.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:username:'||handle,0));
  if exists(select 1 from staygrubby.username_reservations r where r.username=handle and r.account_id<>owner and r.expires_at>now())
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  perform staygrubby.social_actor(); -- Recheck live Auth after the handle lock.
  select username into previous from staygrubby.profiles where account_id=owner for update;
  update staygrubby.profiles set display_name=label,username=handle,discoverable=visible where account_id=owner;
  if previous is not null and previous<>handle then
   insert into staygrubby.username_reservations(username,account_id,expires_at) values(previous,owner,now()+interval '30 days')
   on conflict(username) do update set account_id=excluded.account_id,expires_at=excluded.expires_at;
  end if;
 elsif action<>'get' then raise exception 'Unknown identity action' using errcode='22023'; end if;
 select jsonb_build_object('displayName',p.display_name,'username',p.username,'discoverable',p.discoverable) into result
 from staygrubby.profiles p where p.account_id=owner and p.deleted_at is null;
 if result is null then raise exception 'Profile unavailable' using errcode='42501'; end if;
 return result;
end $$;
notify pgrst,'reload schema';
commit;
begin;
alter table staygrubby.profiles add column social_state text not null default 'active' check(social_state in ('active','hidden'));
create table staygrubby.social_posts (
 id uuid primary key default gen_random_uuid(),
 author_id uuid not null references staygrubby.accounts(id) on delete cascade,
 source_attempt_id uuid not null,
 title text not null check(length(title) between 1 and 200),
 version_title text check(length(version_title)<=200),
 score_text text check(score_text ~ '^([1-9]\.[0-9]|10\.0)$'),
 achievement text,
 created_at timestamptz not null default now(),
 published boolean not null default false,
 moderation_state text not null default 'active' check(moderation_state in ('active','hidden')),
 deleted_at timestamptz,
 foreign key(author_id,source_attempt_id) references staygrubby.cooking_attempts(account_id,id) on delete cascade
);
create unique index social_post_active_source on staygrubby.social_posts(author_id,source_attempt_id) where deleted_at is null;
create index social_post_timeline on staygrubby.social_posts(created_at desc,id desc) where deleted_at is null and published;
create index social_post_author on staygrubby.social_posts(author_id,created_at desc);
create table staygrubby.social_comments (
 id uuid primary key default gen_random_uuid(),
 post_id uuid not null references staygrubby.social_posts(id) on delete cascade,
 author_id uuid not null references staygrubby.accounts(id) on delete cascade,
 body text not null check(length(btrim(body)) between 1 and 1000),
 created_at timestamptz not null default now(),
 moderation_state text not null default 'active' check(moderation_state in ('active','hidden'))
);
create index social_comments_author on staygrubby.social_comments(author_id);
create index social_comments_post on staygrubby.social_comments(post_id,created_at,id);
create table staygrubby.social_likes (
 post_id uuid not null references staygrubby.social_posts(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 created_at timestamptz not null default now(),primary key(post_id,account_id)
);
create index social_likes_owner on staygrubby.social_likes(account_id);
create table staygrubby.social_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references staygrubby.accounts(id) on delete cascade,
 target_type text not null check(target_type in ('profile','post','comment')),
 target_id uuid not null,
 target_account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 target_post_id uuid references staygrubby.social_posts(id) on delete cascade,
 target_comment_id uuid references staygrubby.social_comments(id) on delete cascade,
 reason text not null check(reason in ('harassment','hate','spam','inappropriate','impersonation','other')),
 context text check(length(context)<=500),
 status text not null default 'pending' check(status in ('pending','reviewed','dismissed')),
 created_at timestamptz not null default now(),
 unique(reporter_id,target_type,target_id)
);
create index social_reports_target_account on staygrubby.social_reports(target_account_id);
create index social_reports_post on staygrubby.social_reports(target_post_id);
create index social_reports_comment on staygrubby.social_reports(target_comment_id);
alter table staygrubby.social_posts enable row level security;
alter table staygrubby.social_comments enable row level security;
alter table staygrubby.social_likes enable row level security;
alter table staygrubby.social_reports enable row level security;
revoke all on staygrubby.social_posts,staygrubby.social_comments,staygrubby.social_likes,staygrubby.social_reports from public,anon,authenticated;

create or replace function staygrubby.social_actor() returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid := staygrubby.account_deletion_actor(); owner uuid;
begin
 select l.account_id into owner from staygrubby.auth_account_links l
 join staygrubby.accounts a on a.id=l.account_id join staygrubby.profiles p on p.account_id=a.id
 where l.auth_user_id=actor and a.status='active' and p.social_state='active' and p.deleted_at is null;
 if owner is null then raise exception 'Social account unavailable' using errcode='42501'; end if;
 return owner;
end $$;

create function staygrubby.social_can_view(viewer uuid,post uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_posts p
 join staygrubby.accounts a on a.id=p.author_id and a.status='active'
 join staygrubby.profiles profile on profile.account_id=a.id and profile.social_state='active' and profile.deleted_at is null
 where exists(select 1 from staygrubby.accounts va join staygrubby.profiles vp on vp.account_id=va.id
  where va.id=viewer and va.status='active' and vp.social_state='active' and vp.deleted_at is null)
 and p.id=post and p.deleted_at is null and p.published and p.moderation_state='active'
 and (viewer=p.author_id or (not staygrubby.social_blocked(viewer,p.author_id) and exists(
  select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends'))))
$$;
revoke all on function staygrubby.social_can_view(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_report(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); kind text := payload->>'targetType'; target uuid := (payload->>'targetID')::uuid;
 author uuid; post uuid; comment uuid; note text; why text := payload->>'reason';
begin
 if action<>'report' or target is null or octet_length(payload::text)>4096 or why is null
  or why not in ('harassment','hate','spam','inappropriate','impersonation','other')
 then raise exception 'Invalid report' using errcode='22023'; end if;
 if kind='profile' then
  if staygrubby.social_person(owner,target) is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  author:=target;
 elsif kind='post' then
  if not staygrubby.social_can_view(owner,target) then raise exception 'Post unavailable' using errcode='42501'; end if;
  select author_id,id into author,post from staygrubby.social_posts where id=target;
 elsif kind='comment' then
  select c.author_id,c.post_id,c.id into author,post,comment from staygrubby.social_comments c
  where c.id=target and c.moderation_state='active' and staygrubby.social_can_view(owner,c.post_id)
   and not staygrubby.social_blocked(owner,c.author_id);
  if author is null then raise exception 'Comment unavailable' using errcode='42501'; end if;
 else raise exception 'Invalid report target' using errcode='22023'; end if;
 if author=owner then raise exception 'Cannot report yourself' using errcode='22023'; end if;
 if exists(select 1 from staygrubby.social_reports where reporter_id=owner and target_type=kind and target_id=target)
 then return jsonb_build_object('reported',true); end if;
 if (select count(*) from staygrubby.social_reports where reporter_id=owner and created_at>now()-interval '1 day')>=50
 then raise exception 'Report limit reached' using errcode='54000'; end if;
 note:=nullif(btrim(regexp_replace(coalesce(payload->>'context',''),'[[:space:]]+',' ','g')),'');
 if length(note)>500 then raise exception 'Report context too long' using errcode='22023'; end if;
 insert into staygrubby.social_reports(reporter_id,target_type,target_id,target_account_id,target_post_id,target_comment_id,reason,context)
 values(owner,kind,target,author,post,comment,why,note)
 on conflict(reporter_id,target_type,target_id) do nothing;
 return jsonb_build_object('reported',true);
end $$;
revoke all on function staygrubby.social_report(text,jsonb) from public,anon;
grant execute on function staygrubby.social_report(text,jsonb) to authenticated;
create function api.social_report(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_report(action,payload) $$;
revoke all on function api.social_report(text,jsonb) from public,anon;
grant execute on function api.social_report(text,jsonb) to authenticated;

-- Service-only control surface; not a client/admin dashboard or an automated judge.
create function api.moderate_social_content(kind text,target uuid,state text) returns void
language plpgsql volatile security definer set search_path='' as $$
begin
 if state not in ('active','hidden') then raise exception 'Invalid moderation state' using errcode='22023'; end if;
 case kind
 when 'profile' then update staygrubby.profiles set social_state=state where account_id=target;
 when 'post' then update staygrubby.social_posts set moderation_state=state where id=target;
 when 'comment' then update staygrubby.social_comments set moderation_state=state where id=target;
 else raise exception 'Invalid moderation target' using errcode='22023'; end case;
end $$;
revoke all on function api.moderate_social_content(text,uuid,text) from public,anon,authenticated;
grant execute on function api.moderate_social_content(text,uuid,text) to service_role;
create or replace function staygrubby.social_person(viewer uuid,target uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,
 'relationship',case when f.state='friends' then 'friends' when f.state='pending' and f.requester_id=viewer then 'outgoing' when f.state='pending' then 'incoming' else 'none' end)
 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id
 left join staygrubby.friendships f on f.low_id=least(viewer,target) and f.high_id=greatest(viewer,target)
 where p.account_id=target and p.username is not null and p.deleted_at is null and p.social_state='active' and a.status='active'
 and not staygrubby.social_blocked(viewer,target)
 and (p.discoverable or viewer=target or f.state in ('friends','pending'))
$$;
notify pgrst,'reload schema';
commit;
begin;
alter table staygrubby.social_posts add column photo_path text;
alter table staygrubby.social_posts add column photo_ready boolean not null default false;
alter table staygrubby.social_posts add constraint social_photo_path check(photo_path is null or photo_path=author_id::text||'/'||id::text||'.jpg');
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('social-photos','social-photos',false,2097152,array['image/jpeg']);

create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.id,'author',jsonb_build_object('id',a.account_id,'displayName',a.display_name,'username',a.username,
  'relationship',case when p.author_id=viewer then 'none' when exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends') then 'friends' else 'none' end),
  'title',p.title,'versionTitle',p.version_title,'scoreText',p.score_text,'achievement',p.achievement,
  'createdAt',extract(epoch from p.created_at),'photoPath',case when p.photo_ready or p.author_id=viewer then p.photo_path end,
  'published',p.published,'isAuthor',p.author_id=viewer,'moderationState',p.moderation_state)
 from staygrubby.social_posts p join staygrubby.profiles a on a.account_id=p.author_id
 where p.id=post and p.deleted_at is null and (p.author_id=viewer or staygrubby.social_can_view(viewer,p.id))
$$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); pid uuid := (payload->>'postID')::uuid;
 source uuid; row staygrubby.social_posts%rowtype; cook record; count_entries integer; score text; needs_photo boolean; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid post' using errcode='22023'; end if;
 if action='own' then
  select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
   select staygrubby.social_post_card(owner,p.id) card,p.created_at,p.id from staygrubby.social_posts p
   where p.author_id=owner and p.deleted_at is null and (payload->>'beforeTime' is null
    or(p.created_at,p.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
   order by p.created_at desc,p.id desc limit 25) rows;
  return jsonb_build_object('posts',result);
 elsif action='cleanup' then
  update staygrubby.social_posts set deleted_at=now() where author_id=owner and not published and deleted_at is null and created_at<now()-interval '1 day';
  select coalesce(jsonb_agg(jsonb_build_object('postID',id,'path',photo_path)),'[]'::jsonb) into result from staygrubby.social_posts where author_id=owner and deleted_at is not null and photo_path is not null;
  return jsonb_build_object('paths',result);
 end if;
 if pid is null then raise exception 'Post identity required' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post:'||pid::text,0));
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 perform staygrubby.social_actor();
 select * into row from staygrubby.social_posts where id=pid for update;
 if action='prepare' then
  if coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Explicit sharing required' using errcode='22023'; end if;
  if not exists(select 1 from staygrubby.profiles where account_id=owner and username is not null and social_state='active')
  then raise exception 'Social identity required' using errcode='22023'; end if;
  if (payload->>'expectedRevision')::bigint is distinct from (select sync_revision from staygrubby.accounts where id=owner)
  then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
  source:=(payload->>'attemptID')::uuid;
  select a.id,d.name,a.version_title,a.sequence_number,i.strength into cook from staygrubby.cooking_attempts a
   join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
   join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
   join staygrubby.account_libraries l on l.account_id=a.account_id and l.global_ranking_id=i.ranking_id and l.deleted_at is null
   join staygrubby.rankings r on r.account_id=l.account_id and r.id=l.global_ranking_id and r.deleted_at is null
   where a.id=source and a.account_id=owner and a.deleted_at is null;
  if cook.id is null then raise exception 'Cook unavailable' using errcode='42501'; end if;
  if row.id is not null then
   if row.author_id<>owner or row.source_attempt_id<>source or row.deleted_at is not null then raise exception 'Post identity unavailable' using errcode='42501'; end if;
   return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,row.id)));
  end if;
  -- One active snapshot per cook. Retrying/re-sharing never silently creates copies.
  select * into row from staygrubby.social_posts where author_id=owner and source_attempt_id=source and deleted_at is null;
  if row.id is not null then return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,row.id))); end if;
  select count(distinct a.ranked_item_id) into count_entries from staygrubby.cooking_attempts a
   join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
   join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
   join staygrubby.account_libraries l on l.account_id=a.account_id and l.global_ranking_id=i.ranking_id and l.deleted_at is null
   where a.account_id=owner and a.deleted_at is null;
  -- Presentation-only mirror of PreferenceEstimate.score. Never writes ranking caches/evidence.
  if count_entries>=10 then
   score:=round((1+9/(1+exp(-greatest(-100.0,least(100.0,cook.strength/2)))))::numeric,1)::text;
  end if;
  needs_photo:=coalesce((payload->>'includePhoto')::boolean,false);
  insert into staygrubby.social_posts(id,author_id,source_attempt_id,title,version_title,score_text,published,photo_path)
   values(pid,owner,source,left(cook.name,200),left(coalesce(nullif(cook.version_title,''),case when cook.sequence_number>1 then 'Version '||cook.sequence_number end),200),score,not needs_photo,
    case when needs_photo then owner::text||'/'||pid::text||'.jpg' end);
 elsif action='publish' then
  if row.id is null or row.author_id<>owner or row.deleted_at is not null then raise exception 'Post unavailable' using errcode='42501'; end if;
  if row.photo_path is not null and not exists(select 1 from storage.objects o where o.bucket_id='social-photos' and o.name=row.photo_path
   and coalesce(o.metadata->>'mimetype','')='image/jpeg' and coalesce((o.metadata->>'size')::bigint,0) between 1 and 2097152)
  then raise exception 'Photo upload incomplete' using errcode='55000'; end if;
  update staygrubby.social_posts set published=true,photo_ready=photo_path is not null,
   created_at=case when published then created_at else clock_timestamp() end where id=pid;
 elsif action='cleaned' then
  if row.id is null or row.author_id<>owner or row.deleted_at is null then raise exception 'Cleanup unavailable' using errcode='42501'; end if;
  if exists(select 1 from storage.objects where bucket_id='social-photos' and name=row.photo_path) then raise exception 'Photo cleanup incomplete' using errcode='55000'; end if;
  update staygrubby.social_posts set photo_path=null,photo_ready=false where id=pid;
  return jsonb_build_object('posts','[]'::jsonb);
 elsif action='delete' then
  if row.id is null then return jsonb_build_object('posts','[]'::jsonb); end if;
  if row.author_id<>owner then raise exception 'Post unavailable' using errcode='42501'; end if;
  update staygrubby.social_posts set deleted_at=coalesce(deleted_at,now()) where id=pid;
  return jsonb_build_object('posts','[]'::jsonb);
 else raise exception 'Unknown post action' using errcode='22023'; end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;
revoke all on function api.social_content(text,jsonb) from public,anon;
grant execute on function api.social_content(text,jsonb) to authenticated;

create function staygrubby.social_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; row staygrubby.social_posts%rowtype;
begin
 if bucket is distinct from 'social-photos' or mode is null or mode not in ('read','write','delete') then return false; end if;
 owner:=staygrubby.media_owner(); if owner is null then return false; end if;
 perform 1 from staygrubby.accounts where id=owner for share;
 if staygrubby.media_owner() is distinct from owner then return false; end if;
 select * into row from staygrubby.social_posts where photo_path=path;
 if row.id is null then return false; end if;
 if mode='delete' then return row.author_id=owner and (row.deleted_at is not null or not row.published)
  and storage.allow_any_operation(array['object.delete','object.delete_many']); end if;
 if mode='write' then return row.author_id=owner and row.deleted_at is null and not row.published
  and storage.allow_any_operation(array['object.upload','object.upload_update'])
  and exists(select 1 from staygrubby.profiles where account_id=owner and social_state='active'); end if;
 if storage.allow_any_operation(array['object.delete','object.delete_many']) then return row.author_id=owner and(row.deleted_at is not null or not row.published); end if;
 return storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.list','object.list_v2','object.upload','object.upload_update'])
  and ((row.author_id=owner and row.deleted_at is null) or(row.photo_ready and staygrubby.social_can_view(owner,row.id)));
end $$;
revoke all on function staygrubby.social_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.social_object_allowed(text,text,text) to authenticated;
create policy social_photo_read on storage.objects for select to authenticated using(staygrubby.social_object_allowed(bucket_id,name,'read'));
create policy social_photo_create on storage.objects for insert to authenticated with check(staygrubby.social_object_allowed(bucket_id,name,'write'));
create policy social_photo_replace on storage.objects for update to authenticated using(staygrubby.social_object_allowed(bucket_id,name,'write')) with check(staygrubby.social_object_allowed(bucket_id,name,'write'));
create policy social_photo_remove on storage.objects for delete to authenticated using(staygrubby.social_object_allowed(bucket_id,name,'delete'));

create function staygrubby.retire_social_cook() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.deleted_at is not null then update staygrubby.social_posts set deleted_at=coalesce(deleted_at,now()) where author_id=new.account_id and source_attempt_id=new.id; end if;
 return new;
end $$;
revoke all on function staygrubby.retire_social_cook() from public,anon,authenticated;
create trigger retire_social_cook after update of deleted_at on staygrubby.cooking_attempts for each row execute function staygrubby.retire_social_cook();
create function staygrubby.clear_retired_social_interactions() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.deleted_at is not null then
  delete from staygrubby.social_comments where post_id=new.id;
  delete from staygrubby.social_likes where post_id=new.id;
  delete from staygrubby.social_reports where target_post_id=new.id;
 end if;
 return new;
end $$;
revoke all on function staygrubby.clear_retired_social_interactions() from public,anon,authenticated;
create trigger clear_retired_social_interactions after update of deleted_at on staygrubby.social_posts for each row execute function staygrubby.clear_retired_social_interactions();

create or replace function staygrubby.erase_account_data(target_auth_user uuid) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 if job.state='account_erased' then return jsonb_build_object('accountID',job.account_id,'state',job.state); end if;
 if job.state<>'storage_cleared' then raise exception 'Storage cleanup required' using errcode='55000'; end if;
 if exists(select 1 from storage.objects where bucket_id in ('cooking-photos','social-photos')
           and (name=job.account_id::text or name like job.account_id::text || '/%'))
 then raise exception 'Storage cleanup incomplete' using errcode='55000'; end if;
 delete from staygrubby.accounts where id=job.account_id and status='deleting';
 if found or not exists(select 1 from staygrubby.accounts where id=job.account_id) then
  update staygrubby.account_deletion_jobs set state='account_erased',updated_at=clock_timestamp()
   where auth_user_id=target_auth_user returning * into job;
 else raise exception 'Account deletion refused' using errcode='55000';
 end if;
 return jsonb_build_object('accountID',job.account_id,'state',job.state);
end $$;

notify pgrst,'reload schema';
commit;
begin;
create index social_feed_order on staygrubby.social_posts(created_at desc,id desc) where published and deleted_at is null and moderation_state='active';
create function staygrubby.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 if action='post' then
  if not staygrubby.social_can_view(viewer,(payload->>'postID')::uuid) then raise exception 'Post unavailable' using errcode='42501'; end if;
  return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(viewer,(payload->>'postID')::uuid)));
 end if;
 if action<>'page' then raise exception 'Unknown feed action' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select staygrubby.social_post_card(viewer,p.id) card,p.created_at,p.id from staygrubby.social_posts p
  where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeTime' is null or(p.created_at,p.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by p.created_at desc,p.id desc limit 25) rows;
 return jsonb_build_object('posts',result);
end $$;
revoke all on function staygrubby.social_feed(text,jsonb) from public,anon;
grant execute on function staygrubby.social_feed(text,jsonb) to authenticated;
create function api.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_feed(action,payload) $$;
revoke all on function api.social_feed(text,jsonb) from public,anon;
grant execute on function api.social_feed(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
begin;
alter table staygrubby.social_comments add column deleted_at timestamptz;
create index social_comments_visible on staygrubby.social_comments(post_id,created_at desc,id desc) where deleted_at is null and moderation_state='active';
-- Participation is visible only while the participant still has access to this post.
create function staygrubby.social_participant(viewer uuid,participant uuid,post uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select staygrubby.social_can_view(participant,post) and not staygrubby.social_blocked(viewer,participant)
 and exists(select 1 from staygrubby.profiles where account_id=participant and username is not null)
$$;
revoke all on function staygrubby.social_participant(uuid,uuid,uuid) from public,anon,authenticated;

-- Preserve the existing safe card shape and add aggregate engagement in the same request.
create or replace function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.id,'author',jsonb_build_object('id',a.account_id,'displayName',a.display_name,'username',a.username,
  'relationship',case when p.author_id=viewer then 'none' when exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends') then 'friends' else 'none' end),
  'title',p.title,'versionTitle',p.version_title,'scoreText',p.score_text,'achievement',p.achievement,
  'createdAt',extract(epoch from p.created_at),'photoPath',case when p.photo_ready or p.author_id=viewer then p.photo_path end,
  'published',p.published,'isAuthor',p.author_id=viewer,'moderationState',p.moderation_state,
  'likeCount',(select count(*) from staygrubby.social_likes l where l.post_id=p.id and staygrubby.social_participant(viewer,l.account_id,p.id)),
  'liked',exists(select 1 from staygrubby.social_likes l where l.post_id=p.id and l.account_id=viewer),
  'commentCount',(select count(*) from staygrubby.social_comments c where c.post_id=p.id and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_participant(viewer,c.author_id,p.id)))
 from staygrubby.social_posts p join staygrubby.profiles a on a.account_id=p.author_id
 where p.id=post and p.deleted_at is null and (p.author_id=viewer or staygrubby.social_can_view(viewer,p.id))
$$;

create function staygrubby.social_interactions(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); pid uuid:=(payload->>'postID')::uuid;
 cid uuid:=(payload->>'commentID')::uuid; author uuid; body_text text; existing staygrubby.social_comments%rowtype; result jsonb;
begin
 if pid is null or octet_length(payload::text)>8192 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid interaction' using errcode='22023'; end if;
 select author_id into author from staygrubby.social_posts where id=pid;
 if author is null then raise exception 'Post unavailable' using errcode='42501'; end if;
 -- Serialize relationship transitions and source/account deletion against writes.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||least(viewer,author)::text||':'||greatest(viewer,author)::text,0));
 perform 1 from staygrubby.accounts where id in(viewer,author) order by id for share;
 perform staygrubby.social_actor();
 perform 1 from staygrubby.social_posts where id=pid for update;
 if not staygrubby.social_can_view(viewer,pid) then raise exception 'Post unavailable' using errcode='42501'; end if;
 if action='comments' then
  select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
   select c.created_at,c.id,jsonb_build_object('id',c.id,'body',c.body,'createdAt',extract(epoch from c.created_at),
    'author',jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,'relationship',case when exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.account_id) and f.high_id=greatest(viewer,p.account_id) and f.state='friends') then 'friends' else 'none' end),
    'canDelete',c.author_id=viewer or author=viewer,'isAuthor',c.author_id=viewer) card
   from staygrubby.social_comments c join staygrubby.profiles p on p.account_id=c.author_id
   where c.post_id=pid and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_participant(viewer,c.author_id,pid)
    and (payload->>'beforeTime' is null or(c.created_at,c.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
   order by c.created_at desc,c.id desc limit 25) rows;
  return jsonb_build_object('comments',result);
 end if;
 if not exists(select 1 from staygrubby.profiles where account_id=viewer and username is not null) then raise exception 'Social identity required' using errcode='22023'; end if;
 if action='comment' then perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-comments:'||viewer::text,0)); end if;
 if action='like' then
  insert into staygrubby.social_likes(post_id,account_id) values(pid,viewer) on conflict do nothing;
 elsif action='unlike' then delete from staygrubby.social_likes where post_id=pid and account_id=viewer;
 elsif action='comment' then
  body_text:=btrim(regexp_replace(coalesce(payload->>'body',''),'[[:space:]]+',' ','g'));
  if cid is null or length(body_text) not between 1 and 1000 or body_text ~ '[[:cntrl:]]' then raise exception 'Invalid comment' using errcode='22023'; end if;
  select * into existing from staygrubby.social_comments where id=cid;
  if existing.id is not null then
   if existing.deleted_at is not null or existing.author_id<>viewer or existing.post_id<>pid or existing.body<>body_text then raise exception 'Comment identity unavailable' using errcode='42501'; end if;
  else
   if (select count(*) from staygrubby.social_comments where author_id=viewer and created_at>now()-interval '1 hour')>=60 then raise exception 'Comment limit reached' using errcode='54000'; end if;
   insert into staygrubby.social_comments(id,post_id,author_id,body) values(cid,pid,viewer,body_text);
  end if;
 elsif action='deleteComment' then
  if cid is null then raise exception 'Comment identity required' using errcode='22023'; end if;
  select * into existing from staygrubby.social_comments where id=cid;
  if existing.id is not null then
   if existing.post_id<>pid or(viewer<>existing.author_id and viewer<>author) then raise exception 'Comment unavailable' using errcode='42501'; end if;
   update staygrubby.social_comments set deleted_at=coalesce(deleted_at,now()),body='[Deleted]',moderation_state='hidden' where id=cid;
   delete from staygrubby.social_reports where target_comment_id=cid;
  end if;
 else raise exception 'Unknown interaction' using errcode='22023'; end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(viewer,pid)));
end $$;
revoke all on function staygrubby.social_interactions(text,jsonb) from public,anon;
grant execute on function staygrubby.social_interactions(text,jsonb) to authenticated;
create function api.social_interactions(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_interactions(action,payload) $$;
revoke all on function api.social_interactions(text,jsonb) from public,anon;
grant execute on function api.social_interactions(text,jsonb) to authenticated;
create or replace function staygrubby.social_report(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); kind text := payload->>'targetType'; target uuid := (payload->>'targetID')::uuid;
 author uuid; post uuid; comment uuid; note text; why text := payload->>'reason';
begin
 if action<>'report' or target is null or octet_length(payload::text)>4096 or why is null
  or why not in ('harassment','hate','spam','inappropriate','impersonation','other')
 then raise exception 'Invalid report' using errcode='22023'; end if;
 if kind='profile' then
  if staygrubby.social_person(owner,target) is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  author:=target;
 elsif kind='post' then
  if not staygrubby.social_can_view(owner,target) then raise exception 'Post unavailable' using errcode='42501'; end if;
  select author_id,id into author,post from staygrubby.social_posts where id=target;
 elsif kind='comment' then
  select c.author_id,c.post_id,c.id into author,post,comment from staygrubby.social_comments c
  where c.id=target and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_participant(owner,c.author_id,c.post_id) and staygrubby.social_can_view(owner,c.post_id)
   and not staygrubby.social_blocked(owner,c.author_id);
  if author is null then raise exception 'Comment unavailable' using errcode='42501'; end if;
 else raise exception 'Invalid report target' using errcode='22023'; end if;
 if author=owner then raise exception 'Cannot report yourself' using errcode='22023'; end if;
 if exists(select 1 from staygrubby.social_reports where reporter_id=owner and target_type=kind and target_id=target)
 then return jsonb_build_object('reported',true); end if;
 if (select count(*) from staygrubby.social_reports where reporter_id=owner and created_at>now()-interval '1 day')>=50
 then raise exception 'Report limit reached' using errcode='54000'; end if;
 note:=nullif(btrim(regexp_replace(coalesce(payload->>'context',''),'[[:space:]]+',' ','g')),'');
 if length(note)>500 then raise exception 'Report context too long' using errcode='22023'; end if;
 insert into staygrubby.social_reports(reporter_id,target_type,target_id,target_account_id,target_post_id,target_comment_id,reason,context)
 values(owner,kind,target,author,post,comment,why,note)
 on conflict(reporter_id,target_type,target_id) do nothing;
 return jsonb_build_object('reported',true);
end $$;
notify pgrst,'reload schema';
commit;
-- Purpose-specific, authenticated social identity media. No private cooking changes.
begin;
alter table staygrubby.profiles add column avatar_path text, add column avatar_draft_path text;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('profile-photos','profile-photos',false,2097152,array['image/jpeg']);

create function staygrubby.social_avatar_visible(viewer uuid,target uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.profiles v where v.account_id=viewer and v.deleted_at is null and v.social_state='active') and exists(select 1 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id
 where p.account_id=target and a.status='active' and p.deleted_at is null and p.social_state='active'
 and not staygrubby.social_blocked(viewer,target)
 and (viewer=target or (p.username is not null and (
  staygrubby.social_person(viewer,target) is not null
  or exists(select 1 from staygrubby.social_posts s where s.author_id=target and staygrubby.social_can_view(viewer,s.id))
  or exists(select 1 from staygrubby.social_comments c where c.author_id=target and c.deleted_at is null and c.moderation_state='active'
    and staygrubby.social_can_view(viewer,c.post_id) and staygrubby.social_participant(viewer,target,c.post_id))
 ))))
$$;
revoke all on function staygrubby.social_avatar_visible(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_avatar(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); profile staygrubby.profiles%rowtype; path text; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid avatar request' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:avatar:'||owner::text,0));
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 select * into profile from staygrubby.profiles where account_id=owner and deleted_at is null for update;
 if profile.account_id is null then raise exception 'Profile unavailable' using errcode='42501'; end if;
 if action='prepare' then
  if profile.username is null or profile.social_state<>'active' then raise exception 'Social identity required' using errcode='42501'; end if;
  path:=owner::text||'/'||(payload->>'assetID')::uuid::text||'.jpg';
  if path=profile.avatar_path then return jsonb_build_object('path',path,'published',true); end if;
  if path is null then raise exception 'New asset required' using errcode='22023'; end if;
  update staygrubby.profiles set avatar_draft_path=path where account_id=owner;
  return jsonb_build_object('path',path);
 elsif action='publish' then
  path:=payload->>'avatarPath';
  if path=profile.avatar_path then return jsonb_build_object('avatarPath',path); end if;
  if path is null or path is distinct from profile.avatar_draft_path or profile.social_state<>'active'
   then raise exception 'Avatar draft unavailable' using errcode='42501'; end if;
  if not exists(select 1 from storage.objects where bucket_id='profile-photos' and name=path
    and metadata->>'mimetype'='image/jpeg' and (metadata->>'size')::bigint between 1 and 2097152)
   then raise exception 'Upload required' using errcode='55000'; end if;
  update staygrubby.profiles set avatar_path=path,avatar_draft_path=null where account_id=owner;
 elsif action='remove' then
  if (payload->>'avatarPath') is distinct from profile.avatar_path then raise exception 'Profile changed; refresh' using errcode='40001'; end if;
  update staygrubby.profiles set avatar_path=null,avatar_draft_path=null where account_id=owner;
 elsif action='cleanup' then
  -- Incomplete/cancelled uploads stay private and expire after a day of profile inactivity.
  -- A fresh prepare/profile save refreshes the existing profile timestamp before upload.
  if profile.avatar_draft_path is not null and profile.server_updated_at<now()-interval '1 day' then
   update staygrubby.profiles set avatar_draft_path=null where account_id=owner;
   profile.avatar_draft_path:=null;
  end if;
  select coalesce(jsonb_agg(name),'[]'::jsonb) into result from (
   select name from storage.objects where bucket_id='profile-photos' and name like owner::text||'/%'
    and name is distinct from profile.avatar_path and name is distinct from profile.avatar_draft_path order by name limit 25) objects;
  return jsonb_build_object('paths',result);
 else raise exception 'Unknown avatar action' using errcode='22023'; end if;
 return jsonb_build_object('avatarPath',(select avatar_path from staygrubby.profiles where account_id=owner));
end $$;
revoke all on function staygrubby.social_avatar(text,jsonb) from public,anon;
grant execute on function staygrubby.social_avatar(text,jsonb) to authenticated;
create function api.social_avatar(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_avatar(action,payload) $$;
revoke all on function api.social_avatar(text,jsonb) from public,anon;
grant execute on function api.social_avatar(text,jsonb) to authenticated;

create function staygrubby.profile_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; target uuid; profile staygrubby.profiles%rowtype; operation text;
begin
 if bucket is distinct from 'profile-photos' or mode not in('read','write','delete') then return false; end if;
 owner:=staygrubby.media_owner(); if owner is null then return false; end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.media_owner() is distinct from owner then return false; end if;
 if path !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}[.]jpg$' then return false; end if;
 begin target:=split_part(path,'/',1)::uuid; exception when invalid_text_representation then return false; end;
 select * into profile from staygrubby.profiles where account_id=target and deleted_at is null;
 if profile.account_id is null then return false; end if;
 if mode='delete' or (mode='read' and storage.allow_any_operation(array['object.delete','object.delete_many'])) then
  return owner=target and path is distinct from profile.avatar_path and path is distinct from profile.avatar_draft_path
   and storage.allow_any_operation(array['object.delete','object.delete_many']);
 end if;
 if mode='write' then return owner=target and profile.avatar_draft_path=path and profile.social_state='active'
  and storage.allow_any_operation(array['object.upload','object.upload_update']); end if;
 -- No arbitrary bucket enumeration, including authenticated listing.
 return storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.upload','object.upload_update'])
  and ((owner=target and profile.avatar_draft_path=path) or (profile.avatar_path=path and staygrubby.social_avatar_visible(owner,target)));
end $$;
revoke all on function staygrubby.profile_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.profile_object_allowed(text,text,text) to authenticated;
create policy profile_photo_read on storage.objects for select to authenticated using(staygrubby.profile_object_allowed(bucket_id,name,'read'));
create policy profile_photo_create on storage.objects for insert to authenticated with check(staygrubby.profile_object_allowed(bucket_id,name,'write'));
create policy profile_photo_replace on storage.objects for update to authenticated using(staygrubby.profile_object_allowed(bucket_id,name,'write')) with check(staygrubby.profile_object_allowed(bucket_id,name,'write'));
create policy profile_photo_remove on storage.objects for delete to authenticated using(staygrubby.profile_object_allowed(bucket_id,name,'delete'));

create or replace function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); label text; handle text; previous text; visible boolean; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='save' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
  label := btrim(regexp_replace(coalesce(payload->>'displayName',''),'[[:space:]]+',' ','g'));
  handle := lower(btrim(coalesce(payload->>'username','')));
  if left(handle,1)='@' then handle:=substring(handle from 2); end if;
  visible := coalesce((payload->>'discoverable')::boolean,false);
  if length(label) not between 1 and 50 or label ~ '[[:cntrl:]]'
   or length(handle) not between 3 and 24 or handle !~ '^[a-z0-9]+([_][a-z0-9]+)*$'
  then raise exception 'Use a name up to 50 characters and a 3-24 character username with letters, numbers and single underscores' using errcode='22023'; end if;
  if replace(handle,'_','')=any(array['staygrubby','staygrubbyapp','admin','administrator','support','privacy','help','moderator','system','official','staygrubbysupport'])
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  -- A handle lock serializes claims, including reservations and returning owners.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:username:'||handle,0));
  if exists(select 1 from staygrubby.username_reservations r where r.username=handle and r.account_id<>owner and r.expires_at>now())
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  perform staygrubby.social_actor(); -- Recheck live Auth after the handle lock.
  select username into previous from staygrubby.profiles where account_id=owner for update;
  update staygrubby.profiles set display_name=label,username=handle,discoverable=visible where account_id=owner;
  if previous is not null and previous<>handle then
   insert into staygrubby.username_reservations(username,account_id,expires_at) values(previous,owner,now()+interval '30 days')
   on conflict(username) do update set account_id=excluded.account_id,expires_at=excluded.expires_at;
  end if;
 elsif action<>'get' then raise exception 'Unknown identity action' using errcode='22023'; end if;
 select jsonb_build_object('displayName',p.display_name,'username',p.username,'avatarPath',p.avatar_path,'discoverable',p.discoverable) into result
 from staygrubby.profiles p where p.account_id=owner and p.deleted_at is null;
 if result is null then raise exception 'Profile unavailable' using errcode='42501'; end if;
 return result;
end $$;

create or replace function staygrubby.social_person(viewer uuid,target uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,'avatarPath',p.avatar_path,
 'relationship',case when f.state='friends' then 'friends' when f.state='pending' and f.requester_id=viewer then 'outgoing' when f.state='pending' then 'incoming' else 'none' end)
 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id
 left join staygrubby.friendships f on f.low_id=least(viewer,target) and f.high_id=greatest(viewer,target)
 where p.account_id=target and p.username is not null and p.deleted_at is null and p.social_state='active' and a.status='active'
 and not staygrubby.social_blocked(viewer,target)
 and (p.discoverable or viewer=target or f.state in ('friends','pending'))
$$;

create or replace function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',p.id,'author',jsonb_build_object('id',a.account_id,'displayName',a.display_name,'username',a.username,'avatarPath',a.avatar_path,
  'relationship',case when p.author_id=viewer then 'none' when exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends') then 'friends' else 'none' end),
  'title',p.title,'versionTitle',p.version_title,'scoreText',p.score_text,'achievement',p.achievement,
  'createdAt',extract(epoch from p.created_at),'photoPath',case when p.photo_ready or p.author_id=viewer then p.photo_path end,
  'published',p.published,'isAuthor',p.author_id=viewer,'moderationState',p.moderation_state,
  'likeCount',(select count(*) from staygrubby.social_likes l where l.post_id=p.id and staygrubby.social_participant(viewer,l.account_id,p.id)),
  'liked',exists(select 1 from staygrubby.social_likes l where l.post_id=p.id and l.account_id=viewer),
  'commentCount',(select count(*) from staygrubby.social_comments c where c.post_id=p.id and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_participant(viewer,c.author_id,p.id)))
 from staygrubby.social_posts p join staygrubby.profiles a on a.account_id=p.author_id
 where p.id=post and p.deleted_at is null and (p.author_id=viewer or staygrubby.social_can_view(viewer,p.id))
$$;

create or replace function staygrubby.social_interactions(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); pid uuid:=(payload->>'postID')::uuid;
 cid uuid:=(payload->>'commentID')::uuid; author uuid; body_text text; existing staygrubby.social_comments%rowtype; result jsonb;
begin
 if pid is null or octet_length(payload::text)>8192 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid interaction' using errcode='22023'; end if;
 select author_id into author from staygrubby.social_posts where id=pid;
 if author is null then raise exception 'Post unavailable' using errcode='42501'; end if;
 -- Serialize relationship transitions and source/account deletion against writes.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||least(viewer,author)::text||':'||greatest(viewer,author)::text,0));
 perform 1 from staygrubby.accounts where id in(viewer,author) order by id for share;
 perform staygrubby.social_actor();
 perform 1 from staygrubby.social_posts where id=pid for update;
 if not staygrubby.social_can_view(viewer,pid) then raise exception 'Post unavailable' using errcode='42501'; end if;
 if action='comments' then
  select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
   select c.created_at,c.id,jsonb_build_object('id',c.id,'body',c.body,'createdAt',extract(epoch from c.created_at),
    'author',jsonb_build_object('id',p.account_id,'displayName',p.display_name,'username',p.username,'avatarPath',p.avatar_path,'relationship',case when exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.account_id) and f.high_id=greatest(viewer,p.account_id) and f.state='friends') then 'friends' else 'none' end),
    'canDelete',c.author_id=viewer or author=viewer,'isAuthor',c.author_id=viewer) card
   from staygrubby.social_comments c join staygrubby.profiles p on p.account_id=c.author_id
   where c.post_id=pid and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_participant(viewer,c.author_id,pid)
    and (payload->>'beforeTime' is null or(c.created_at,c.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
   order by c.created_at desc,c.id desc limit 25) rows;
  return jsonb_build_object('comments',result);
 end if;
 if not exists(select 1 from staygrubby.profiles where account_id=viewer and username is not null) then raise exception 'Social identity required' using errcode='22023'; end if;
 if action='comment' then perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-comments:'||viewer::text,0)); end if;
 if action='like' then
  insert into staygrubby.social_likes(post_id,account_id) values(pid,viewer) on conflict do nothing;
 elsif action='unlike' then delete from staygrubby.social_likes where post_id=pid and account_id=viewer;
 elsif action='comment' then
  body_text:=btrim(regexp_replace(coalesce(payload->>'body',''),'[[:space:]]+',' ','g'));
  if cid is null or length(body_text) not between 1 and 1000 or body_text ~ '[[:cntrl:]]' then raise exception 'Invalid comment' using errcode='22023'; end if;
  select * into existing from staygrubby.social_comments where id=cid;
  if existing.id is not null then
   if existing.deleted_at is not null or existing.author_id<>viewer or existing.post_id<>pid or existing.body<>body_text then raise exception 'Comment identity unavailable' using errcode='42501'; end if;
  else
   if (select count(*) from staygrubby.social_comments where author_id=viewer and created_at>now()-interval '1 hour')>=60 then raise exception 'Comment limit reached' using errcode='54000'; end if;
   insert into staygrubby.social_comments(id,post_id,author_id,body) values(cid,pid,viewer,body_text);
  end if;
 elsif action='deleteComment' then
  if cid is null then raise exception 'Comment identity required' using errcode='22023'; end if;
  select * into existing from staygrubby.social_comments where id=cid;
  if existing.id is not null then
   if existing.post_id<>pid or(viewer<>existing.author_id and viewer<>author) then raise exception 'Comment unavailable' using errcode='42501'; end if;
   update staygrubby.social_comments set deleted_at=coalesce(deleted_at,now()),body='[Deleted]',moderation_state='hidden' where id=cid;
   delete from staygrubby.social_reports where target_comment_id=cid;
  end if;
 else raise exception 'Unknown interaction' using errcode='22023'; end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(viewer,pid)));
end $$;

create or replace function staygrubby.erase_account_data(target_auth_user uuid) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 if job.state='account_erased' then return jsonb_build_object('accountID',job.account_id,'state',job.state); end if;
 if job.state<>'storage_cleared' then raise exception 'Storage cleanup required' using errcode='55000'; end if;
 if exists(select 1 from storage.objects where bucket_id in ('cooking-photos','social-photos','profile-photos')
           and (name=job.account_id::text or name like job.account_id::text || '/%'))
 then raise exception 'Storage cleanup incomplete' using errcode='55000'; end if;
 delete from staygrubby.accounts where id=job.account_id and status='deleting';
 if found or not exists(select 1 from staygrubby.accounts where id=job.account_id) then
  update staygrubby.account_deletion_jobs set state='account_erased',updated_at=clock_timestamp()
   where auth_user_id=target_auth_user returning * into job;
 else raise exception 'Account deletion refused' using errcode='55000';
 end if;
 return jsonb_build_object('accountID',job.account_id,'state',job.state);
end $$;
notify pgrst,'reload schema';
commit;
-- Account-level future-entry default. Legacy users remain private. Never publishes history.
begin;
alter table staygrubby.profiles add column auto_share_new_cooks boolean not null default false;
create or replace function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); label text; handle text; previous text; visible boolean; result jsonb;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='save' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
  label := btrim(regexp_replace(coalesce(payload->>'displayName',''),'[[:space:]]+',' ','g'));
  handle := lower(btrim(coalesce(payload->>'username','')));
  if left(handle,1)='@' then handle:=substring(handle from 2); end if;
  visible := coalesce((payload->>'discoverable')::boolean,false);
  if length(label) not between 1 and 50 or label ~ '[[:cntrl:]]'
   or length(handle) not between 3 and 24 or handle !~ '^[a-z0-9]+([_][a-z0-9]+)*$'
  then raise exception 'Use a name up to 50 characters and a 3-24 character username with letters, numbers and single underscores' using errcode='22023'; end if;
  if replace(handle,'_','')=any(array['staygrubby','staygrubbyapp','admin','administrator','support','privacy','help','moderator','system','official','staygrubbysupport'])
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  -- A handle lock serializes claims, including reservations and returning owners.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:username:'||handle,0));
  if exists(select 1 from staygrubby.username_reservations r where r.username=handle and r.account_id<>owner and r.expires_at>now())
  then raise exception 'Username unavailable' using errcode='23505'; end if;
  perform staygrubby.social_actor(); -- Recheck live Auth after the handle lock.
  select username into previous from staygrubby.profiles where account_id=owner for update;
  update staygrubby.profiles set display_name=label,username=handle,discoverable=visible,auto_share_new_cooks=coalesce((payload->>'automaticallyShareNewDishes')::boolean,auto_share_new_cooks) where account_id=owner;
  if previous is not null and previous<>handle then
   insert into staygrubby.username_reservations(username,account_id,expires_at) values(previous,owner,now()+interval '30 days')
   on conflict(username) do update set account_id=excluded.account_id,expires_at=excluded.expires_at;
  end if;
 elsif action='sharing' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
  if payload->>'automaticallyShareNewDishes' is null then raise exception 'Choose a default' using errcode='22023'; end if;
  if not exists(select 1 from staygrubby.profiles where account_id=owner and username is not null and deleted_at is null)
   then raise exception 'Social identity required' using errcode='42501'; end if;
  update staygrubby.profiles set auto_share_new_cooks=(payload->>'automaticallyShareNewDishes')::boolean where account_id=owner;
 elsif action<>'get' then raise exception 'Unknown identity action' using errcode='22023'; end if;
 select jsonb_build_object('displayName',p.display_name,'username',p.username,'avatarPath',p.avatar_path,'discoverable',p.discoverable,'automaticallyShareNewDishes',p.auto_share_new_cooks) into result
 from staygrubby.profiles p where p.account_id=owner and p.deleted_at is null;
 if result is null then raise exception 'Profile unavailable' using errcode='42501'; end if;
 return result;
end $$;
notify pgrst,'reload schema';
commit;
-- Social provenance is separate from each account's cooking graph and ranking evidence.
begin;
create table staygrubby.shared_cooks (
 id uuid primary key,
 owner_id uuid not null references staygrubby.accounts(id) on delete cascade,
 source_attempt_id uuid not null,
 metadata jsonb not null,
 created_at timestamptz not null default now(),
 unique(owner_id,source_attempt_id)
);
create table staygrubby.shared_participants (
 event_id uuid not null references staygrubby.shared_cooks(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 state text not null default 'pending' check(state in('pending','joining','joined','declined','removed')),
 updated_at timestamptz not null default now(),
 primary key(event_id,account_id)
);
create index shared_participants_recipient on staygrubby.shared_participants(account_id,event_id);
create table staygrubby.cooking_origins (
 id uuid primary key default gen_random_uuid(),
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 kind text not null check(kind in('together','recreated')),
 event_id uuid references staygrubby.shared_cooks(id) on delete set null,
 post_id uuid references staygrubby.social_posts(id) on delete set null,
 creator_id uuid references staygrubby.accounts(id) on delete set null,
 item_id uuid not null default gen_random_uuid(),
 attempt_id uuid,
 created_at timestamptz not null default now(),
 completed_at timestamptz,
 unique(account_id,item_id)
);
create unique index cooking_origin_event on staygrubby.cooking_origins(account_id,event_id) where event_id is not null;
create unique index cooking_origin_post on staygrubby.cooking_origins(account_id,post_id) where post_id is not null;
create index cooking_origins_creator on staygrubby.cooking_origins(creator_id);
create index cooking_origins_event on staygrubby.cooking_origins(event_id);
create index cooking_origins_post on staygrubby.cooking_origins(post_id);
create table staygrubby.social_notifications (
 id uuid primary key default gen_random_uuid(),
 recipient_id uuid not null references staygrubby.accounts(id) on delete cascade,
 actor_id uuid not null references staygrubby.accounts(id) on delete cascade,
 kind text not null check(kind in('request','accepted','invited','joined','recreated','like','comment')),
 target_id uuid not null,
 dedupe_key text not null unique,
 created_at timestamptz not null default now(),
 read_at timestamptz,
 check(recipient_id<>actor_id)
);
create index social_notifications_page on staygrubby.social_notifications(recipient_id,created_at desc,id desc);
create index social_notifications_actor on staygrubby.social_notifications(actor_id);
alter table staygrubby.shared_cooks enable row level security;
alter table staygrubby.shared_participants enable row level security;
alter table staygrubby.cooking_origins enable row level security;
alter table staygrubby.social_notifications enable row level security;
revoke all on staygrubby.shared_cooks,staygrubby.shared_participants,staygrubby.cooking_origins,staygrubby.social_notifications from public,anon,authenticated;

create function staygrubby.shared_friends(a uuid,b uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select a<>b and not staygrubby.social_blocked(a,b)
 and exists(select 1 from staygrubby.friendships where low_id=least(a,b) and high_id=greatest(a,b) and state='friends')
 and (select count(*)=2 from staygrubby.profiles p join staygrubby.accounts x on x.id=p.account_id
 where p.account_id in(a,b) and p.username is not null and p.deleted_at is null and p.social_state='active' and x.status='active')
$$;
revoke all on function staygrubby.shared_friends(uuid,uuid) from public,anon,authenticated;

-- Explicitly shared snapshot only: omit annotations, free text notes, allergens, scores and media.
create function staygrubby.shared_cook_metadata(owner uuid,attempt uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_strip_nulls(jsonb_build_object('title',left(d.name,200),'course',a.course_code,'cuisine',d.cuisine,
 'source',case when s.type_code='cookbook' then jsonb_build_object('type','cookbook','name',s.cookbook_title,'author',s.cookbook_authors,'recipe',s.cookbook_recipe_name,'page',s.cookbook_page)
 when s.type_code='restaurant' then jsonb_build_object('type','restaurant','name',s.restaurant_name,'recipe',s.restaurant_dish_name)
 when s.type_code='onlineRecipe' then jsonb_build_object('type','onlineRecipe','name',s.online_website,'recipe',s.online_recipe_name)
 when s.type_code='socialMedia' then jsonb_build_object('type','socialMedia','name',s.social_creator,'recipe',s.social_dish_name)
 end))
 from staygrubby.cooking_attempts a join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
 join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
 left join staygrubby.dish_sources s on s.account_id=d.account_id and s.id=d.source_id and s.deleted_at is null
 where a.account_id=owner and a.id=attempt and a.deleted_at is null
$$;
revoke all on function staygrubby.shared_cook_metadata(uuid,uuid) from public,anon,authenticated;
alter table staygrubby.social_posts add column safe_metadata jsonb not null default '{}'::jsonb;
create function staygrubby.capture_shared_metadata() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 new.safe_metadata:=coalesce(staygrubby.shared_cook_metadata(new.author_id,new.source_attempt_id),'{}'::jsonb);
 return new;
end $$;
revoke all on function staygrubby.capture_shared_metadata() from public,anon,authenticated;
create trigger capture_shared_metadata before insert on staygrubby.social_posts for each row execute function staygrubby.capture_shared_metadata();

create function staygrubby.shared_access(viewer uuid,event uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.shared_cooks e
 join staygrubby.profiles p on p.account_id=e.owner_id and p.social_state='active' and p.deleted_at is null
 join staygrubby.accounts x on x.id=e.owner_id and x.status='active'
 join staygrubby.cooking_attempts a on a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null
 where e.id=event and (e.owner_id=viewer or (staygrubby.shared_friends(viewer,e.owner_id)
 and exists(select 1 from staygrubby.shared_participants s where s.event_id=e.id and s.account_id=viewer and s.state in('pending','joining','joined')))))
$$;
revoke all on function staygrubby.shared_access(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_notice(recipient uuid,actor uuid,kind text,target uuid,dedupe text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if recipient is null or actor is null or recipient=actor then return; end if;
 insert into staygrubby.social_notifications(recipient_id,actor_id,kind,target_id,dedupe_key)
 values(recipient,actor,kind,target,dedupe) on conflict(dedupe_key) do nothing;
end $$;
revoke all on function staygrubby.social_notice(uuid,uuid,text,uuid,text) from public,anon,authenticated;

create function staygrubby.shared_event_card(viewer uuid,event uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',e.id,'owner',staygrubby.social_person(viewer,e.owner_id),'metadata',e.metadata,'isOwner',e.owner_id=viewer,
 'participants',coalesce((select jsonb_agg(jsonb_build_object('person',staygrubby.social_person(viewer,s.account_id),'state',s.state) order by s.account_id)
 from staygrubby.shared_participants s where s.event_id=e.id and (s.account_id=viewer or (e.owner_id=viewer and staygrubby.shared_friends(viewer,s.account_id)))),'[]'::jsonb))
 from staygrubby.shared_cooks e where e.id=event and staygrubby.shared_access(viewer,e.id)
$$;
revoke all on function staygrubby.shared_event_card(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); eid uuid:=(payload->>'eventID')::uuid; pid uuid:=(payload->>'postID')::uuid;
 oid uuid:=(payload->>'originID')::uuid; peer uuid; source uuid; meta jsonb; ev staygrubby.shared_cooks%rowtype;
 origin staygrubby.cooking_origins%rowtype; participant staygrubby.shared_participants%rowtype; result jsonb;
begin
 if octet_length(payload::text)>8192 then raise exception 'Invalid cooking request' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:shared:'||owner::text,0));
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='create' then
  source:=(payload->>'attemptID')::uuid;
  if eid is null or coalesce((payload->>'confirmed')::boolean,false) is not true
   or jsonb_typeof(payload->'participantIDs') is distinct from 'array'
   or jsonb_array_length(payload->'participantIDs') not between 1 and 8 then raise exception 'Choose up to eight friends' using errcode='22023'; end if;
  meta:=staygrubby.shared_cook_metadata(owner,source);
  if meta is null or not exists(select 1 from staygrubby.profiles where account_id=owner and username is not null and social_state='active') then raise exception 'Cook unavailable' using errcode='42501'; end if;
  select * into ev from staygrubby.shared_cooks where owner_id=owner and source_attempt_id=source;
  if ev.id is not null then return staygrubby.shared_event_card(owner,ev.id); end if;
  for peer in select distinct value::uuid from jsonb_array_elements_text(payload->'participantIDs') loop
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||least(owner,peer)::text||':'||greatest(owner,peer)::text,0));
   if not staygrubby.shared_friends(owner,peer) then raise exception 'Choose current friends only' using errcode='42501'; end if;
  end loop;
  insert into staygrubby.shared_cooks(id,owner_id,source_attempt_id,metadata) values(eid,owner,source,meta);
  for peer in select distinct value::uuid from jsonb_array_elements_text(payload->'participantIDs') loop
   insert into staygrubby.shared_participants(event_id,account_id) values(eid,peer);
   perform staygrubby.social_notice(peer,owner,'invited',eid,'invite:'||eid::text||':'||peer::text);
  end loop;
  return staygrubby.shared_event_card(owner,eid);
 elsif action in('event','decline','remove','claim') and eid is not null then
  select * into ev from staygrubby.shared_cooks where id=eid for update;
  if not staygrubby.shared_access(owner,eid) then raise exception 'Shared cook unavailable' using errcode='42501'; end if;
  if action='event' then return staygrubby.shared_event_card(owner,eid); end if;
  if action='remove' then
   if ev.owner_id<>owner then raise exception 'Owner required' using errcode='42501'; end if;
   update staygrubby.shared_participants set state='removed',updated_at=now() where event_id=eid and account_id=(payload->>'peerID')::uuid and state in('pending','joining');
   return staygrubby.shared_event_card(owner,eid);
  end if;
  select * into participant from staygrubby.shared_participants where event_id=eid and account_id=owner for update;
  if participant.account_id is null or participant.state not in('pending','joining','joined') then raise exception 'Invitation unavailable' using errcode='42501'; end if;
  if action='decline' then
   if participant.state='joined' then raise exception 'Already joined' using errcode='40001'; end if;
   update staygrubby.shared_participants set state='declined',updated_at=now() where event_id=eid and account_id=owner;
   return jsonb_build_object('declined',true);
  end if;
  insert into staygrubby.cooking_origins(account_id,kind,event_id,creator_id) values(owner,'together',eid,ev.owner_id) on conflict(account_id,event_id) where event_id is not null do nothing;
  select * into origin from staygrubby.cooking_origins where account_id=owner and event_id=eid;
  update staygrubby.shared_participants set state=case when state='pending' then 'joining' else state end,updated_at=now() where event_id=eid and account_id=owner;
  meta:=ev.metadata;
 elsif action='recreate' then
  if not staygrubby.social_can_view(owner,pid) or not exists(select 1 from staygrubby.social_posts where id=pid and author_id<>owner) then raise exception 'Post unavailable' using errcode='42501'; end if;
  select author_id,safe_metadata||jsonb_build_object('title',title) into peer,meta from staygrubby.social_posts where id=pid;
  insert into staygrubby.cooking_origins(account_id,kind,post_id,creator_id) values(owner,'recreated',pid,peer) on conflict(account_id,post_id) where post_id is not null do nothing;
  select * into origin from staygrubby.cooking_origins where account_id=owner and post_id=pid;
 elsif action='complete' then
  select * into origin from staygrubby.cooking_origins where id=oid and account_id=owner for update;
  if origin.id is null then raise exception 'Origin unavailable' using errcode='42501'; end if;
  select id into source from staygrubby.cooking_attempts where account_id=owner and ranked_item_id=origin.item_id and deleted_at is null;
  if source is null then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
  if origin.completed_at is null then
   update staygrubby.cooking_origins set attempt_id=source,completed_at=now() where id=oid returning * into origin;
   if origin.kind='together' then
    update staygrubby.shared_participants set state='joined',updated_at=now() where event_id=origin.event_id and account_id=owner and state='joining';
    if found and staygrubby.shared_access(owner,origin.event_id) then perform staygrubby.social_notice(origin.creator_id,owner,'joined',origin.event_id,'joined:'||oid::text); end if;
   elsif staygrubby.social_can_view(owner,origin.post_id) then
    perform staygrubby.social_notice(origin.creator_id,owner,'recreated',origin.post_id,'recreated:'||oid::text);
   end if;
  end if;
 elsif action='own' then
  select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'kind',o.kind,'itemID',o.item_id,'completed',o.completed_at is not null,
   'creator',case when staygrubby.shared_friends(owner,o.creator_id) then staygrubby.social_person(owner,o.creator_id) end,
   'eventID',case when staygrubby.shared_access(owner,o.event_id) then o.event_id end)),'[]'::jsonb)
   into result from staygrubby.cooking_origins o where o.account_id=owner and o.item_id=(payload->>'targetID')::uuid;
  return jsonb_build_object('origins',result,'events',coalesce((select jsonb_agg(staygrubby.shared_event_card(owner,e.id)) from staygrubby.shared_cooks e
   join staygrubby.cooking_attempts a on a.account_id=owner and a.id=e.source_attempt_id where e.owner_id=owner and a.ranked_item_id=(payload->>'targetID')::uuid and staygrubby.shared_access(owner,e.id)),'[]'::jsonb));
 else raise exception 'Unknown cooking action' using errcode='22023'; end if;
 return jsonb_build_object('id',origin.id,'itemID',origin.item_id,'kind',origin.kind,'completed',origin.completed_at is not null,'metadata',coalesce(meta,'{}'::jsonb));
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create function api.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_cooking(action,payload) $$;
revoke all on function api.social_cooking(text,jsonb) from public,anon;
grant execute on function api.social_cooking(text,jsonb) to authenticated;

-- No notification creation endpoint: canonical transitions alone produce notifications.
create function staygrubby.social_activity_notice() returns trigger
language plpgsql security definer set search_path='' as $$
declare recipient uuid;
begin
 if tg_table_name='friendships' then
  if new.state='pending' and (tg_op='INSERT' or old.state is distinct from new.state) then
   perform staygrubby.social_notice(case when new.requester_id=new.low_id then new.high_id else new.low_id end,new.requester_id,'request',new.requester_id,'request:'||new.low_id::text||new.high_id::text||new.updated_at::text);
  elsif new.state='friends' and old.state is distinct from new.state then
   perform staygrubby.social_notice(new.requester_id,case when new.requester_id=new.low_id then new.high_id else new.low_id end,'accepted',case when new.requester_id=new.low_id then new.high_id else new.low_id end,'accepted:'||new.low_id::text||new.high_id::text||new.updated_at::text);
  end if;
 elsif tg_table_name='social_likes' then
  select author_id into recipient from staygrubby.social_posts where id=new.post_id;
  perform staygrubby.social_notice(recipient,new.account_id,'like',new.post_id,'like:'||new.post_id::text||new.account_id::text);
 elsif tg_table_name='social_comments' and new.deleted_at is null then
  select author_id into recipient from staygrubby.social_posts where id=new.post_id;
  perform staygrubby.social_notice(recipient,new.author_id,'comment',new.id,'comment:'||new.id::text);
 end if;
 return new;
end $$;
revoke all on function staygrubby.social_activity_notice() from public,anon,authenticated;
create trigger social_friend_notice after insert or update on staygrubby.friendships for each row execute function staygrubby.social_activity_notice();
create trigger social_like_notice after insert on staygrubby.social_likes for each row execute function staygrubby.social_activity_notice();
create trigger social_comment_notice after insert on staygrubby.social_comments for each row execute function staygrubby.social_activity_notice();

create function staygrubby.social_notice_visible(viewer uuid,notice uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_notifications n where n.id=notice and n.recipient_id=viewer and not staygrubby.social_blocked(viewer,n.actor_id)
 and exists(select 1 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id where p.account_id=n.actor_id and p.social_state='active' and p.deleted_at is null and a.status='active')
 and case n.kind
 when 'request' then exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,n.actor_id) and f.high_id=greatest(viewer,n.actor_id) and f.state='pending' and f.requester_id=n.actor_id)
 when 'accepted' then staygrubby.shared_friends(viewer,n.actor_id)
 when 'invited' then staygrubby.shared_access(viewer,n.target_id)
 when 'joined' then staygrubby.shared_access(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
 when 'like' then staygrubby.social_can_view(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
  and exists(select 1 from staygrubby.social_likes l where l.post_id=n.target_id and l.account_id=n.actor_id)
 when 'recreated' then staygrubby.social_can_view(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
 when 'comment' then exists(select 1 from staygrubby.social_comments c where c.id=n.target_id and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_can_view(viewer,c.post_id) and staygrubby.social_participant(viewer,c.author_id,c.post_id))
 else false end)
$$;
revoke all on function staygrubby.social_notice_visible(uuid,uuid) from public,anon,authenticated;
create function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=coalesce(read_at,now()) where id=(payload->>'targetID')::uuid and recipient_id=owner;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=coalesce(read_at,now()) where id=(payload->>'targetID')::uuid and recipient_id=owner;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null) card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;
revoke all on function staygrubby.social_notifications_api(text,jsonb) from public,anon;
grant execute on function staygrubby.social_notifications_api(text,jsonb) to authenticated;
create function api.social_notifications(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_notifications_api(action,payload) $$;
revoke all on function api.social_notifications(text,jsonb) from public,anon;
grant execute on function api.social_notifications(text,jsonb) to authenticated;

-- Retire pending invitations on relationship loss; completed private cooks are never touched.
create function staygrubby.retire_shared_relationship() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.state='removed' then
  update staygrubby.shared_participants p set state='removed',updated_at=now() from staygrubby.shared_cooks e
  where p.event_id=e.id and least(p.account_id,e.owner_id)=new.low_id and greatest(p.account_id,e.owner_id)=new.high_id and p.state in('pending','joining');
 end if;
 return new;
end $$;
revoke all on function staygrubby.retire_shared_relationship() from public,anon,authenticated;
create trigger retire_shared_relationship after update of state on staygrubby.friendships for each row execute function staygrubby.retire_shared_relationship();

-- Decorate only the controlled social representation, never the private graph.
alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_shared;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' and staygrubby.shared_friends(viewer,origin.creator_id) and staygrubby.social_can_view(viewer,origin.post_id) then
  creator:=staygrubby.social_person(viewer,origin.creator_id);
  card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','recreated','creator',creator));
 end if;
 select coalesce(jsonb_agg(staygrubby.social_person(viewer,s.account_id) order by s.account_id),'[]'::jsonb) into people
 from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
 where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state='joined'
 and staygrubby.shared_friends(p.author_id,s.account_id) and (s.account_id=viewer or staygrubby.shared_friends(viewer,s.account_id));
 if origin.kind='together' and staygrubby.shared_friends(p.author_id,origin.creator_id) and (viewer=origin.creator_id or staygrubby.shared_friends(viewer,origin.creator_id)) then
  people:=people||jsonb_build_array(staygrubby.social_person(viewer,origin.creator_id));
 end if;
 if jsonb_array_length(people)>0 then card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people)); end if;
 return card;
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;

notify pgrst,'reload schema';
commit;
-- Existing clients/posts never acquire new metadata disclosure implicitly.
begin;
drop trigger capture_shared_metadata on staygrubby.social_posts;
drop function staygrubby.capture_shared_metadata();
alter function staygrubby.social_content(text,jsonb) rename to social_content_before_shared_metadata;
revoke all on function staygrubby.social_content_before_shared_metadata(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); existed boolean; result jsonb; pid uuid;
begin
 if action='prepare' then
  select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=(payload->>'attemptID')::uuid and deleted_at is null) into existed;
 end if;
 result:=staygrubby.social_content_before_shared_metadata(action,payload);
 if action='prepare' and not existed and coalesce((payload->>'includeAttribution')::boolean,false) then
  pid:=(result->'posts'->0->>'id')::uuid;
  update staygrubby.social_posts set safe_metadata=coalesce(staygrubby.shared_cook_metadata(owner,source_attempt_id),'{}'::jsonb)
   where id=pid and author_id=owner and deleted_at is null;
 end if;
 return result;
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create or replace function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;

-- Explicit cancellation is safe even when an invitation reply was lost.
alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_cancel;
revoke all on function staygrubby.social_cooking_before_cancel(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); eid uuid:=(payload->>'eventID')::uuid;
begin
 if action<>'cancel' then return staygrubby.social_cooking_before_cancel(action,payload); end if;
 if eid is null or octet_length(payload::text)>4096 then raise exception 'Invalid cancellation' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:shared:'||owner::text,0));
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 if exists(select 1 from staygrubby.shared_cooks where id=eid and owner_id<>owner) then raise exception 'Owner required' using errcode='42501'; end if;
 update staygrubby.shared_participants p set state='removed',updated_at=now() from staygrubby.shared_cooks e
 where e.id=eid and e.owner_id=owner and p.event_id=e.id and p.state in('pending','joining');
 return jsonb_build_object('cancelled',true);
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create or replace function api.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_cooking(action,payload) $$;

-- The original creator may see their own identity in Recreated provenance.
create or replace function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' and (viewer=origin.creator_id or staygrubby.shared_friends(viewer,origin.creator_id)) and staygrubby.social_can_view(viewer,origin.post_id) then
  creator:=staygrubby.social_person(viewer,origin.creator_id);
  card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','recreated','creator',creator));
 end if;
 select coalesce(jsonb_agg(staygrubby.social_person(viewer,s.account_id) order by s.account_id),'[]'::jsonb) into people
 from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
 where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state='joined'
 and staygrubby.shared_friends(p.author_id,s.account_id) and (s.account_id=viewer or staygrubby.shared_friends(viewer,s.account_id));
 if origin.kind='together' and staygrubby.shared_friends(p.author_id,origin.creator_id) and (viewer=origin.creator_id or staygrubby.shared_friends(viewer,origin.creator_id)) then
  people:=people||jsonb_build_array(staygrubby.social_person(viewer,origin.creator_id));
 end if;
 if jsonb_array_length(people)>0 then card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people)); end if;
 return card;
end $$;
notify pgrst,'reload schema';
commit;
-- App-only Recipes/Tickets. No private cooking graph or ranking writes.
begin;
create table staygrubby.recipes (
 id uuid primary key, owner_id uuid not null references staygrubby.accounts(id) on delete cascade,
 content jsonb not null, visibility text not null default 'private' check(visibility in('private','friends')),
 revision integer not null default 1, created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index recipes_owner on staygrubby.recipes(owner_id,created_at desc,id);
create table staygrubby.recipe_tickets (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(account_id,recipe_id)
);
create table staygrubby.recipe_cooks (
 id uuid primary key, account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 recipe_id uuid references staygrubby.recipes(id) on delete set null,
 item_id uuid not null, attempt_id uuid, snapshot jsonb not null, recipe_revision integer not null,
 created_at timestamptz not null default now(), completed_at timestamptz,
 unique(account_id,item_id)
);
create index recipe_cooks_recipe on staygrubby.recipe_cooks(recipe_id);
-- Permanently reserve published slugs; deleted owners leave an anonymous reservation, not a redirect.
create table staygrubby.profile_routes (
 username text primary key, account_id uuid references staygrubby.accounts(id) on delete set null
);
insert into staygrubby.profile_routes select username,account_id from staygrubby.profiles where username is not null and deleted_at is null;
alter table staygrubby.recipes enable row level security;
alter table staygrubby.recipe_tickets enable row level security;
alter table staygrubby.recipe_cooks enable row level security;
alter table staygrubby.profile_routes enable row level security;
revoke all on staygrubby.recipes,staygrubby.recipe_tickets,staygrubby.recipe_cooks,staygrubby.profile_routes from public,anon,authenticated;
create function staygrubby.reserve_profile_route() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.username is not null and (tg_op='INSERT' or new.username is distinct from old.username) then
  insert into staygrubby.profile_routes(username,account_id) values(new.username,new.account_id) on conflict do nothing;
  if not exists(select 1 from staygrubby.profile_routes where username=new.username and account_id=new.account_id) then raise exception 'Username unavailable' using errcode='23505'; end if;
 end if; return new;
end $$;
revoke all on function staygrubby.reserve_profile_route() from public,anon,authenticated;
create trigger reserve_profile_route before insert or update of username on staygrubby.profiles for each row execute function staygrubby.reserve_profile_route();

create function staygrubby.recipe_visible(viewer uuid,recipe uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes r join staygrubby.accounts a on a.id=r.owner_id and a.status='active'
 where r.id=recipe and (r.owner_id=viewer or (r.visibility='friends' and staygrubby.shared_friends(viewer,r.owner_id))))
$$;
revoke all on function staygrubby.recipe_visible(uuid,uuid) from public,anon,authenticated;
create function staygrubby.recipe_card(viewer uuid,recipe uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',r.id,'isOwner',r.owner_id=viewer,'creator',staygrubby.social_person(viewer,r.owner_id),'content',r.content,
 'visibility',r.visibility,'revision',r.revision,'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
 'saved',exists(select 1 from staygrubby.recipe_tickets t where t.account_id=viewer and t.recipe_id=r.id))
 from staygrubby.recipes r where r.id=recipe and staygrubby.recipe_visible(viewer,r.id)
$$;
revoke all on function staygrubby.recipe_card(uuid,uuid) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare part jsonb; clean jsonb;
begin
 if jsonb_typeof(value) is distinct from 'object' or octet_length(value::text)>50000
 or length(btrim(coalesce(value->>'title',''))) not between 1 and 120
 or length(coalesce(value->>'description',''))>4000
 or jsonb_typeof(value->'ingredients') is distinct from 'array' or jsonb_array_length(value->'ingredients')>100
 or jsonb_typeof(value->'steps') is distinct from 'array' or jsonb_array_length(value->'steps')>100
 then raise exception 'Invalid recipe' using errcode='22023'; end if;
 for part in select x from jsonb_array_elements(value->'ingredients') x loop
  if jsonb_typeof(part) is distinct from 'string' or length(btrim(part#>>'{}')) not between 1 and 500 then raise exception 'Invalid ingredient' using errcode='22023'; end if;
 end loop;
 for part in select x from jsonb_array_elements(value->'steps') x loop
  if jsonb_typeof(part) is distinct from 'string' or length(btrim(part#>>'{}')) not between 1 and 2000 then raise exception 'Invalid step' using errcode='22023'; end if;
 end loop;
 if value->>'externalURL' is not null and (length(value->>'externalURL')>2048 or value->>'externalURL' !~ '^https://[A-Za-z0-9][A-Za-z0-9.-]*(:[0-9]+)?(/[^[:cntrl:][:space:]]*)?$') then raise exception 'Use an HTTPS source link' using errcode='22023'; end if;
 if length(coalesce(value->>'source',''))>500 or length(coalesce(value->>'course',''))>50 or length(coalesce(value->>'cuisine',''))>80 then raise exception 'Invalid attribution' using errcode='22023'; end if;
 -- Explicit allowlist: no supplied owner, creator, private notes, score, photo, or evidence.
 clean:=jsonb_strip_nulls(jsonb_build_object('title',btrim(value->>'title'),'description',value->>'description','ingredients',value->'ingredients','steps',value->'steps','course',value->>'course','cuisine',value->>'cuisine','source',value->>'source','externalURL',value->>'externalURL'));
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); rid uuid:=(payload->>'recipeID')::uuid; oid uuid:=(payload->>'originID')::uuid;
 owned_recipe staygrubby.recipes%rowtype; claim staygrubby.recipe_cooks%rowtype; result jsonb; source uuid;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='save' then
  if rid is null or payload->>'visibility' not in('private','friends') then raise exception 'Invalid recipe' using errcode='22023'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));
  select * into owned_recipe from staygrubby.recipes where id=rid for update;
  if owned_recipe.id is not null and owned_recipe.owner_id<>owner then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  if owned_recipe.id is not null and owned_recipe.revision is distinct from (payload->>'expectedRevision')::integer then raise exception 'Recipe changed; reload before editing' using errcode='40001'; end if;
  insert into staygrubby.recipes(id,owner_id,content,visibility) values(rid,owner,staygrubby.recipe_content(payload->'recipe'),payload->>'visibility')
  on conflict(id) do update set content=excluded.content,visibility=excluded.visibility,revision=staygrubby.recipes.revision+1,updated_at=now();
  return staygrubby.recipe_card(owner,rid);
 elsif action='delete' then
  delete from staygrubby.recipes where id=rid and owner_id=owner;
  if not found then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  return '{}'::jsonb;
 elsif action='unticket' then
  delete from staygrubby.recipe_tickets where account_id=owner and recipe_id=rid; return '{}'::jsonb;
 elsif action='tickets' then
  select coalesce(jsonb_agg(jsonb_build_object('id',t.recipe_id,'createdAt',extract(epoch from t.created_at),'recipe',staygrubby.recipe_card(owner,t.recipe_id)) order by t.created_at desc,t.recipe_id),'[]'::jsonb) into result
  from staygrubby.recipe_tickets t where t.account_id=owner;
  return jsonb_build_object('tickets',result);
 elsif action='list' then
  select coalesce(jsonb_agg(staygrubby.recipe_card(owner,r.id) order by r.created_at desc,r.id),'[]'::jsonb) into result from staygrubby.recipes r where r.owner_id=owner;
  return jsonb_build_object('recipes',result);
 elsif action='provenance' then
  select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'recipeID',c.recipe_id,'snapshot',c.snapshot,'revision',c.recipe_revision) order by c.created_at),'[]'::jsonb) into result
  from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=owner and a.id=c.attempt_id and a.deleted_at is null
  where c.account_id=owner and c.item_id=(payload->>'targetID')::uuid and c.completed_at is not null;
  return jsonb_build_object('cooks',result);
 elsif action='complete' then
  select * into claim from staygrubby.recipe_cooks where id=oid and account_id=owner for update;
  if claim.id is null then raise exception 'Recipe origin unavailable' using errcode='42501'; end if;
  select id into source from staygrubby.cooking_attempts where account_id=owner and ranked_item_id=claim.item_id and deleted_at is null;
  if source is null then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
  update staygrubby.recipe_cooks set attempt_id=source,completed_at=coalesce(completed_at,now()) where id=claim.id; return '{}'::jsonb;
 end if;
 if not staygrubby.recipe_visible(owner,rid) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 if action='get' then return staygrubby.recipe_card(owner,rid);
 elsif action='ticket' then
  insert into staygrubby.recipe_tickets(account_id,recipe_id) values(owner,rid) on conflict do nothing; return staygrubby.recipe_card(owner,rid);
 elsif action='begin' then
  select * into owned_recipe from staygrubby.recipes where id=rid for share;
  if oid is null then raise exception 'Origin required' using errcode='22023'; end if;
  insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,snapshot,recipe_revision) values(oid,owner,rid,gen_random_uuid(),owned_recipe.content,owned_recipe.revision) on conflict(id) do nothing;
  select * into claim from staygrubby.recipe_cooks where id=oid and account_id=owner and recipe_id=rid;
  if claim.id is null then raise exception 'Origin unavailable' using errcode='42501'; end if;
  return jsonb_build_object('id',claim.id,'itemID',claim.item_id,'kind','recipe','completed',claim.completed_at is not null,
   'metadata',jsonb_build_object('title',claim.snapshot->>'title','course',claim.snapshot->>'course','cuisine',null), 'recipeOriginID',claim.id,'recipeSnapshot',claim.snapshot);
 else raise exception 'Unknown recipe action' using errcode='22023'; end if;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
revoke all on function api.recipes(text,jsonb) from public,anon;
grant execute on function api.recipes(text,jsonb) to authenticated;

create function staygrubby.profile_link(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); person jsonb; peer uuid; handle text:=payload->>'username';
begin
 if octet_length(payload::text)>4096 or action<>'resolve' or handle !~ '^[a-z0-9]+(_[a-z0-9]+)*$' or length(handle) not between 3 and 24 then raise exception 'Link unavailable' using errcode='22023'; end if;
 select r.account_id into peer from staygrubby.profile_routes r join staygrubby.profiles p on p.account_id=r.account_id where r.username=handle and p.discoverable and p.deleted_at is null;
 person:=staygrubby.social_person(owner,peer);
 if person is null then raise exception 'Link unavailable' using errcode='42501'; end if;
 return jsonb_build_object('people',jsonb_build_array(person),'isOwn',peer=owner);
end $$;
revoke all on function staygrubby.profile_link(text,jsonb) from public,anon;
grant execute on function staygrubby.profile_link(text,jsonb) to authenticated;
create function api.profile_link(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.profile_link(action,payload) $$;
revoke all on function api.profile_link(text,jsonb) from public,anon;
grant execute on function api.profile_link(text,jsonb) to authenticated;

-- Existing social provenance remains independent. Only attach a recipe already explicitly linked to this cook.
alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_recipes;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_recipes(viewer,post); recipe uuid;
begin
 if card is null then return null; end if;
 select c.recipe_id into recipe from staygrubby.recipe_cooks c join staygrubby.social_posts p on p.author_id=c.account_id and p.source_attempt_id=c.attempt_id
 where p.id=post and c.completed_at is not null and staygrubby.recipe_visible(viewer,c.recipe_id);
 return card||jsonb_build_object('recipeID',recipe);
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;
alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_recipes;
revoke all on function staygrubby.social_cooking_before_recipes(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; recipe uuid; snapshot jsonb; version integer; source_owner uuid; source_attempt uuid; claim uuid;
begin
 result:=staygrubby.social_cooking_before_recipes(action,payload);
 if action='recreate' then select author_id,source_attempt_id into source_owner,source_attempt from staygrubby.social_posts where id=(payload->>'postID')::uuid;
 elsif action='claim' then select owner_id,source_attempt_id into source_owner,source_attempt from staygrubby.shared_cooks where id=(payload->>'eventID')::uuid;
 else return result; end if;
 select c.recipe_id,c.snapshot,c.recipe_revision into recipe,snapshot,version from staygrubby.recipe_cooks c where c.account_id=source_owner and c.attempt_id=source_attempt and c.completed_at is not null;
 if recipe is not null and staygrubby.recipe_visible(owner,recipe) then
  claim:=(result->>'id')::uuid;
  insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,snapshot,recipe_revision) values(claim,owner,recipe,(result->>'itemID')::uuid,snapshot,version) on conflict(account_id,item_id) do nothing;
  select id into claim from staygrubby.recipe_cooks where account_id=owner and item_id=(result->>'itemID')::uuid;
  result:=result||jsonb_build_object('recipeOriginID',claim,'recipeSnapshot',snapshot);
 end if;
 return result;
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- An intentionally authored social description, never derived from private cook notes.
begin;
alter table staygrubby.social_posts add column post_description text
 check(post_description is null or (length(post_description)<=2000
 and regexp_replace(post_description,E'[\n\r\t]','','g') !~ '[[:cntrl:]]'));

alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_description;
revoke all on function staygrubby.social_post_card_before_description(uuid,uuid) from public,anon,authenticated;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_description(viewer,post); p staygrubby.social_posts%rowtype; source jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 -- Only the previously consented snapshot allowlist; no live private record lookup.
 if p.safe_metadata->'source'->>'type' in ('cookbook','restaurant','onlineRecipe','socialMedia') then
  source:=jsonb_strip_nulls(jsonb_build_object('type',p.safe_metadata->'source'->'type',
   'name',p.safe_metadata->'source'->'name','author',p.safe_metadata->'source'->'author',
   'recipe',p.safe_metadata->'source'->'recipe','page',p.safe_metadata->'source'->'page'));
 end if;
 return card||jsonb_build_object('postDescription',p.post_description,'metadata',jsonb_strip_nulls(jsonb_build_object(
  'course',p.safe_metadata->'course','cuisine',p.safe_metadata->'cuisine','source',source)));
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.social_content(text,jsonb) rename to social_content_before_description;
revoke all on function staygrubby.social_content_before_description(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); description text; existed boolean; result jsonb; pid uuid;
begin
 if action not in ('prepare','editDescription') then return staygrubby.social_content_before_description(action,payload); end if;
 if octet_length(payload::text)>20480 or (payload ? 'postDescription' and jsonb_typeof(payload->'postDescription') not in ('string','null'))
 then raise exception 'Invalid post description' using errcode='22023'; end if;
 description:=nullif(btrim(payload->>'postDescription',E' \t\n\r'),'');
 if length(description)>2000 or regexp_replace(description,E'[\n\r\t]','','g') ~ '[[:cntrl:]]'
 then raise exception 'Invalid post description' using errcode='22023'; end if;
 if action='editDescription' then
  pid:=(payload->>'postID')::uuid;
  if pid is null or not payload ? 'postDescription' then raise exception 'Description required' using errcode='22023'; end if;
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  perform staygrubby.social_actor();
  update staygrubby.social_posts set post_description=description
   where id=pid and author_id=owner and deleted_at is null and published and moderation_state='active';
  if not found then raise exception 'Post unavailable' using errcode='42501'; end if;
 else
  -- Serialize new preparations for a cook; retries must not edit an existing snapshot.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post-source:'||owner::text||':'||coalesce(payload->>'attemptID',''),0));
  select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=(payload->>'attemptID')::uuid and deleted_at is null) into existed;
  result:=staygrubby.social_content_before_description(action,payload-'postDescription');
  pid:=(result->'posts'->0->>'id')::uuid;
  if not existed then
   update staygrubby.social_posts set post_description=description where id=pid and author_id=owner and deleted_at is null;
  end if;
 end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create or replace function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;

alter function staygrubby.social_feed(text,jsonb) rename to social_feed_before_profile;
revoke all on function staygrubby.social_feed_before_profile(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); profile uuid:=coalesce((payload->>'peerID')::uuid,viewer); result jsonb;
begin
 if action<>'profile' then return staygrubby.social_feed_before_profile(action,payload); end if;
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null))
 then raise exception 'Invalid cursor' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select staygrubby.social_post_card(viewer,p.id) card,p.created_at,p.id from staygrubby.social_posts p
  where p.author_id=profile and p.published and p.deleted_at is null and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeTime' is null or (p.created_at,p.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by p.created_at desc,p.id desc limit 25) rows;
 return jsonb_build_object('posts',result);
end $$;
revoke all on function staygrubby.social_feed(text,jsonb) from public,anon;
grant execute on function staygrubby.social_feed(text,jsonb) to authenticated;
create or replace function api.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_feed(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Same presentation transform as ScoreCalibration.swift. No ranking/evidence writes.
begin;
create function staygrubby.calibrated_cooking_score(strength double precision,diagnostics bytea) returns double precision
language plpgsql immutable security invoker set search_path='' as $$
declare record jsonb; reaction text; x double precision; lo double precision:=1; span double precision:=9; e double precision;
begin
 begin record:=convert_from(diagnostics,'UTF8')::jsonb;
 exception when others then record:=null; end;
 reaction:=record->>'latestSemanticReaction';
 if reaction is null or reaction not in ('Liked it','It was fine','Didn''t like it') then reaction:=record->>'initialReaction'; end if;
 if strength is null or strength in ('Infinity'::float8,'-Infinity'::float8,'NaN'::float8) then strength:=0; end if;
 x:=strength/2;
 if reaction='Liked it' then lo:=7; span:=3; x:=strength/1.6-0.4;
 elsif reaction='It was fine' then lo:=4.8; span:=3; x:=strength/1.6;
 elsif reaction='Didn''t like it' then lo:=1; span:=4.8; x:=strength/1.6;
 end if;
 -- Stable sigmoid, matching the client without exponential overflow.
 e:=exp(-least(abs(x),700));
 return lo+span*(case when x>=0 then 1/(1+e) else e/(1+e) end);
end $$;
revoke all on function staygrubby.calibrated_cooking_score(double precision,bytea) from public,anon,authenticated;

alter function staygrubby.social_content(text,jsonb) rename to social_content_before_calibration;
revoke all on function staygrubby.social_content_before_calibration(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); existed boolean; result jsonb; pid uuid;
begin
 if action<>'prepare' then return staygrubby.social_content_before_calibration(action,payload); end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post-source:'||owner::text||':'||coalesce(payload->>'attemptID',''),0));
 select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=(payload->>'attemptID')::uuid and deleted_at is null) into existed;
 result:=staygrubby.social_content_before_calibration(action,payload);
 pid:=(result->'posts'->0->>'id')::uuid;
 if not existed then
  -- The original preparation owns eligibility/unlock checks. Null scores remain null.
  update staygrubby.social_posts p set score_text=round(staygrubby.calibrated_cooking_score(i.strength,i.session_diagnostics)::numeric,1)::text
  from staygrubby.cooking_attempts a join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id
  where p.id=pid and p.author_id=owner and p.score_text is not null and a.account_id=owner and a.id=p.source_attempt_id;
 end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create or replace function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Food Bible membership enriches existing cooked Dishes, never creates cooking/ranking.
begin;
create table staygrubby.dish_recipes (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 dish_id uuid not null, recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 created_at timestamptz not null default now(), primary key(account_id,dish_id),
 foreign key(account_id,dish_id) references staygrubby.dishes(account_id,id) on delete cascade
);
create index dish_recipes_recipe on staygrubby.dish_recipes(recipe_id);
create table staygrubby.recipe_revisions (
 recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 revision integer not null, content jsonb not null, created_at timestamptz not null default now(),
 primary key(recipe_id,revision)
);
alter table staygrubby.dish_recipes enable row level security;
alter table staygrubby.recipe_revisions enable row level security;
revoke all on staygrubby.dish_recipes,staygrubby.recipe_revisions from public,anon,authenticated;
-- Preserve current legacy content byte-for-byte; no guessed associations by title.
insert into staygrubby.recipe_revisions(recipe_id,revision,content,created_at) select id,revision,content,updated_at from staygrubby.recipes;
insert into staygrubby.dish_recipes(account_id,dish_id,recipe_id)
 select distinct on(c.account_id,a.dish_id) c.account_id,a.dish_id,c.recipe_id
 from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
 join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
 where c.completed_at is not null and c.recipe_id is not null and staygrubby.recipe_visible(c.account_id,c.recipe_id)
 order by c.account_id,a.dish_id,c.completed_at desc,c.created_at desc,c.id;
create function staygrubby.archive_recipe_revision() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into staygrubby.recipe_revisions(recipe_id,revision,content) values(new.id,new.revision,new.content);
 return new;
end $$;
revoke all on function staygrubby.archive_recipe_revision() from public,anon,authenticated;
create trigger archive_recipe_revision after insert or update on staygrubby.recipes for each row execute function staygrubby.archive_recipe_revision();

-- A viewer only receives their own durable Dish association, never another cook's private IDs.
create or replace function staygrubby.recipe_card(viewer uuid,recipe uuid) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',r.id,'isOwner',r.owner_id=viewer,'creator',staygrubby.social_person(viewer,r.owner_id),'content',r.content,
 'visibility',r.visibility,'revision',r.revision,'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
 'saved',exists(select 1 from staygrubby.recipe_tickets t where t.account_id=viewer and t.recipe_id=r.id),
 'linkedDishID',(select d.id from staygrubby.dish_recipes l join staygrubby.dishes d on d.account_id=viewer and d.id=l.dish_id and d.deleted_at is null
   where l.account_id=viewer and l.recipe_id=r.id order by l.created_at,d.id limit 1))
 from staygrubby.recipes r where r.id=recipe and staygrubby.recipe_visible(viewer,r.id)
$$;
revoke all on function staygrubby.recipe_card(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_components;
revoke all on function staygrubby.recipe_content_before_components(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb; component jsonb; row jsonb; components jsonb:='[]'; ingredients jsonb; steps jsonb;
 ingredient_rows jsonb; step_rows jsonb; ids text[]:='{}'; rid text; n integer:=0; i integer; j integer; field text;
begin
 foreach field in array array['title','description','course','cuisine','source','externalURL'] loop
  if value ? field and jsonb_typeof(value->field) not in('string','null') then raise exception 'Invalid recipe text' using errcode='22023'; end if;
 end loop;
 -- Retain the legacy wire arrays for old readers; structured components are authoritative.
 if value ? 'components' then
  if jsonb_typeof(value->'components') is distinct from 'array' or jsonb_array_length(value->'components') not between 1 and 20 then raise exception 'Invalid recipe components' using errcode='22023'; end if;
  ingredients:='[]'; steps:='[]';
  i:=0;
  for component in select x from jsonb_array_elements(value->'components') x loop
   rid:=lower(component->>'id');
   if jsonb_typeof(component) is distinct from 'object' or rid is null or rid !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or rid=any(ids)
    or (component ? 'title' and jsonb_typeof(component->'title') not in('string','null')) or length(coalesce(component->>'title',''))>120
    or jsonb_typeof(component->'ingredients') is distinct from 'array' or jsonb_typeof(component->'steps') is distinct from 'array'
    or jsonb_array_length(component->'ingredients')>100 or jsonb_array_length(component->'steps')>100 then raise exception 'Invalid component' using errcode='22023'; end if;
   ids:=array_append(ids,rid); ingredient_rows:='[]'; step_rows:='[]'; j:=0;
   for row in select x from jsonb_array_elements(component->'ingredients') x loop
    rid:=lower(row->>'id'); n:=n+1;
    if jsonb_typeof(row) is distinct from 'object' or rid is null or rid !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or rid=any(ids)
     or jsonb_typeof(row->'name') is distinct from 'string' or length(btrim(coalesce(row->>'name',''))) not between 1 and 500 then raise exception 'Invalid ingredient' using errcode='22023'; end if;
    foreach field in array array['quantity','unit','preparation','note'] loop
     if row ? field and (jsonb_typeof(row->field) not in('string','null') or length(coalesce(row->>field,''))>500) then raise exception 'Invalid ingredient field' using errcode='22023'; end if;
    end loop;
    ids:=array_append(ids,rid);
    ingredient_rows:=ingredient_rows||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id',rid,'order',j,'name',btrim(row->>'name'),'quantity',row->>'quantity','unit',row->>'unit','preparation',row->>'preparation','note',row->>'note')));
    ingredients:=ingredients||jsonb_build_array(concat_ws(' ',nullif(row->>'quantity',''),nullif(row->>'unit',''),row->>'name',nullif(row->>'preparation',''),nullif(row->>'note',''))); j:=j+1;
   end loop;
   j:=0;
   for row in select x from jsonb_array_elements(component->'steps') x loop
    rid:=lower(row->>'id'); n:=n+1;
    if jsonb_typeof(row) is distinct from 'object' or rid is null or rid !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or rid=any(ids)
     or jsonb_typeof(row->'instruction') is distinct from 'string' or length(btrim(coalesce(row->>'instruction',''))) not between 1 and 2000 then raise exception 'Invalid step' using errcode='22023'; end if;
    ids:=array_append(ids,rid); step_rows:=step_rows||jsonb_build_array(jsonb_build_object('id',rid,'order',j,'instruction',btrim(row->>'instruction')));
    steps:=steps||jsonb_build_array(btrim(row->>'instruction')); j:=j+1;
   end loop;
   components:=components||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('id',lower(component->>'id'),'title',nullif(btrim(component->>'title'),''),'order',i,'ingredients',ingredient_rows,'steps',step_rows))); i:=i+1;
  end loop;
  if n>200 then raise exception 'Recipe has too many rows' using errcode='22023'; end if;
  -- Existing legacy arrays are capped at 100 each, keeping old clients safe to read.
  value:=jsonb_set(jsonb_set(value,'{ingredients}',ingredients),'{steps}',steps);
 end if;
 clean:=staygrubby.recipe_content_before_components(value);
 if value ? 'components' then clean:=clean||jsonb_build_object('components',components); end if;
 foreach field in array array['yield','tips','originalCreator'] loop
  if value ? field then
   if jsonb_typeof(value->field) not in('string','null') or length(coalesce(value->>field,''))>(case when field='tips' then 4000 else 500 end) then raise exception 'Invalid recipe metadata' using errcode='22023'; end if;
   clean:=clean||jsonb_strip_nulls(jsonb_build_object(field,value->>field));
  end if;
 end loop;
 foreach field in array array['prepMinutes','cookMinutes'] loop
  if value ? field and value->field<>'null'::jsonb then
   if jsonb_typeof(value->field)<>'number' or (value->>field)::numeric not between 0 and 10080 or trunc((value->>field)::numeric)<>(value->>field)::numeric then raise exception 'Invalid time' using errcode='22023'; end if;
   clean:=clean||jsonb_build_object(field,(value->>field)::integer);
  end if;
 end loop;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_food_bible;
revoke all on function staygrubby.recipe_api_before_food_bible(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); rid uuid:=(payload->>'recipeID')::uuid; did uuid:=(payload->>'dishID')::uuid;
 result jsonb; prior uuid; recipe staygrubby.recipes%rowtype; claim staygrubby.recipe_cooks%rowtype;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='cookbook' then
  -- Compact summaries only: no recipe bodies, revisions, notes or private remote photos.
  select coalesce(jsonb_agg(card order by id),'[]'::jsonb) into result from (
   select d.id,jsonb_build_object('dishID',d.id,'recipeID',r.id,'dishTitle',d.name,'recipeTitle',r.content->>'title',
    'course',coalesce(r.content->>'course',d.default_course_code),'cuisine',coalesce(r.content->>'cuisine',d.cuisine->>'label'),'revision',r.revision) card
   from staygrubby.dish_recipes l join staygrubby.dishes d on d.account_id=owner and d.id=l.dish_id and d.deleted_at is null
   join staygrubby.recipes r on r.id=l.recipe_id
   where l.account_id=owner and staygrubby.recipe_visible(owner,r.id)
    and exists(select 1 from staygrubby.cooking_attempts a join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
      where a.account_id=owner and a.dish_id=d.id and a.deleted_at is null)
    and (payload->>'beforeID' is null or d.id>(payload->>'beforeID')::uuid)
    and (coalesce(payload->>'query','')='' or position(lower(payload->>'query') in lower(d.name||' '||(r.content->>'title')))>0)
    and (coalesce(payload->>'course','')='' or coalesce(r.content->>'course',d.default_course_code)=payload->>'course')
    and (coalesce(payload->>'cuisine','')='' or lower(coalesce(r.content->>'cuisine',d.cuisine->>'label',''))=lower(payload->>'cuisine'))
   order by d.id limit 50
  ) page;
  return jsonb_build_object('entries',result);
 elsif action='dish' then
  select l.recipe_id into rid from staygrubby.dish_recipes l join staygrubby.dishes d on d.account_id=l.account_id and d.id=l.dish_id and d.deleted_at is null where l.account_id=owner and l.dish_id=did;
  return jsonb_build_object('recipe',staygrubby.recipe_card(owner,rid));
 elsif action='revision' then
  if not exists(select 1 from staygrubby.recipes r where r.id=rid and r.owner_id=owner) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  select jsonb_build_object('content',v.content,'revision',v.revision) into result from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=(payload->>'expectedRevision')::integer;
  return coalesce(result,'{}');
 elsif action in('attach','detach') or (action='save' and did is not null) then
  -- Only the actor's already-synced cooked Dish may be linked. This never writes that graph.
  perform 1 from staygrubby.dishes d where d.account_id=owner and d.id=did and d.deleted_at is null for share;
  if not found or not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.dish_id=did and a.deleted_at is null) then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:dish-recipe:'||owner::text||did::text,0));
  select recipe_id into prior from staygrubby.dish_recipes where account_id=owner and dish_id=did;
  if action='detach' then
   if prior is distinct from rid then raise exception 'Recipe link changed; reload' using errcode='40001'; end if;
   delete from staygrubby.dish_recipes where account_id=owner and dish_id=did; return '{}';
  end if;
  if prior is not null and prior is distinct from rid then raise exception 'Dish already has a recipe; remove its link first' using errcode='40001'; end if;
 end if;
 if action='save' then
  select * into recipe from staygrubby.recipes where id=rid;
  if recipe.content ? 'components' and not (payload->'recipe' ? 'components') then raise exception 'Update the app to edit this structured recipe' using errcode='40001'; end if;
 end if;
 if action='attach' then
  if not staygrubby.recipe_visible(owner,rid) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  result:=staygrubby.recipe_card(owner,rid);
 else
  result:=staygrubby.recipe_api_before_food_bible(action,payload);
 end if;
 if action='attach' or (action='save' and did is not null) then
  insert into staygrubby.dish_recipes(account_id,dish_id,recipe_id) values(owner,did,rid) on conflict do nothing;
 elsif action='complete' then
  select * into claim from staygrubby.recipe_cooks where id=(payload->>'originID')::uuid and account_id=owner and completed_at is not null;
  select a.dish_id into did from staygrubby.cooking_attempts a where a.account_id=owner and a.id=claim.attempt_id and a.deleted_at is null;
  if did is not null and staygrubby.recipe_visible(owner,claim.recipe_id) then
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:dish-recipe:'||owner::text||did::text,0));
   insert into staygrubby.dish_recipes(account_id,dish_id,recipe_id) values(owner,did,claim.recipe_id) on conflict do nothing;
  end if;
 end if;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
-- Rebind the exposed wrapper after renaming the predecessor.
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
revoke all on function api.recipes(text,jsonb) from public,anon;
grant execute on function api.recipes(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Additive, read-only cookbook summaries for local search. No table/data or Ticket changes.
begin;
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_search_index;
revoke all on function staygrubby.recipe_api_before_search_index(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; result jsonb;
begin
 if action is distinct from 'cookbook_index' then return staygrubby.recipe_api_before_search_index(action,payload); end if;
 owner:=staygrubby.social_actor();
 if octet_length(payload::text)>4096 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(card order by id),'[]'::jsonb) into result from (
  select d.id,jsonb_build_object('dishID',d.id,'recipeID',r.id,'dishTitle',d.name,'recipeTitle',r.content->>'title',
   'course',coalesce(r.content->>'course',d.default_course_code),'cuisine',coalesce(r.content->>'cuisine',d.cuisine->>'label'),
   'revision',r.revision,'updatedAt',extract(epoch from r.updated_at),'yield',r.content->>'yield',
   'prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes','source',r.content->>'source',
   'searchText',concat_ws(' ',d.name,r.content->>'title',r.content->>'cuisine',d.cuisine->>'label',r.content->>'source',r.content->>'originalCreator',
     (select string_agg(value,' ') from jsonb_array_elements_text(coalesce(r.content->'ingredients','[]'::jsonb))))) card
  from staygrubby.dish_recipes l join staygrubby.dishes d on d.account_id=owner and d.id=l.dish_id and d.deleted_at is null
  join staygrubby.recipes r on r.id=l.recipe_id
  where l.account_id=owner and staygrubby.recipe_visible(owner,r.id)
   and exists(select 1 from staygrubby.cooking_attempts a join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null where a.account_id=owner and a.dish_id=d.id and a.deleted_at is null)
   and (payload->>'beforeID' is null or d.id>(payload->>'beforeID')::uuid)
  order by d.id limit 50
 ) page;
 return jsonb_build_object('entries',result);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
commit;
-- Only counters: no recipe text, prompts, outputs, tokens or provider credentials.
begin;
create table staygrubby.recipe_import_usage (
 bucket text not null,
 window_start timestamptz not null,
 account_id uuid references staygrubby.accounts(id) on delete cascade,
 attempts integer not null default 0 check (attempts >= 0),
 primary key (bucket, window_start)
);
alter table staygrubby.recipe_import_usage enable row level security;
revoke all on staygrubby.recipe_import_usage from public, anon, authenticated;

-- Only the authenticated Edge Function's server credential may reserve budget.
-- It passes a user verified by Auth, never an actor supplied by the app request.
create function api.reserve_recipe_import(p_user uuid, p_session uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
 actor uuid; day_start timestamptz := date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
 month_start timestamptz := date_trunc('month', now() at time zone 'UTC') at time zone 'UTC';
 minute_start timestamptz := date_trunc('minute', now());
 b text; w timestamptz; lim integer; i integer;
 buckets text[]; windows timestamptz[]; limits integer[] := array[1000,100,20,3];
begin
 select l.account_id into actor from staygrubby.auth_account_links l
 join staygrubby.accounts a on a.id=l.account_id
 join auth.users u on u.id=l.auth_user_id
 join auth.sessions s on s.user_id=u.id and s.id=p_session
 where l.auth_user_id=p_user and a.status='active' and u.deleted_at is null
 and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now());
 if actor is null then raise insufficient_privilege using message='Account unavailable'; end if;
 buckets := array['global-month','global-day',actor::text||'-day',actor::text||'-minute'];
 windows := array[month_start,day_start,day_start,minute_start];
 -- Fixed global-month first lock serializes reservations across isolates/devices.
 for i in 1..4 loop
  b:=buckets[i]; w:=windows[i]; lim:=limits[i];
  insert into staygrubby.recipe_import_usage(bucket,window_start,account_id)
   values(b,w,case when i>2 then actor else null end) on conflict do nothing;
  perform 1 from staygrubby.recipe_import_usage where bucket=b and window_start=w for update;
  if (select attempts from staygrubby.recipe_import_usage where bucket=b and window_start=w)>=lim then return false; end if;
 end loop;
 for i in 1..4 loop
  update staygrubby.recipe_import_usage set attempts=attempts+1 where bucket=buckets[i] and window_start=windows[i];
 end loop;
 -- Bounded metadata retention; global current-month ceiling survives cleanup.
 delete from staygrubby.recipe_import_usage where window_start<month_start-interval '1 month';
 return true;
end $$;
revoke all on function api.reserve_recipe_import(uuid,uuid) from public,anon,authenticated;
grant usage on schema api to service_role;
grant execute on function api.reserve_recipe_import(uuid,uuid) to service_role;
commit;
-- Extend the existing attempt budget with five successful cloud formats per UTC day.
-- No recipe text, provider output, client tokens or credentials are stored here.
begin;
alter table staygrubby.recipe_import_usage add column successes integer not null default 0 check(successes>=0);
create table staygrubby.recipe_import_reservations (
 id uuid primary key,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 day_start timestamptz not null,
 expires_at timestamptz not null,
 state text not null default 'pending' check(state in('pending','succeeded','failed','expired'))
);
create index recipe_import_pending on staygrubby.recipe_import_reservations(account_id,day_start,expires_at) where state='pending';
alter table staygrubby.recipe_import_reservations enable row level security;
revoke all on staygrubby.recipe_import_reservations from public,anon,authenticated;

create function staygrubby.recipe_import_actor(p_user uuid,p_session uuid) returns uuid
language sql volatile security definer set search_path='' as $$
 select a.id from staygrubby.auth_account_links l
 join staygrubby.accounts a on a.id=l.account_id
 join auth.users u on u.id=l.auth_user_id
 join auth.sessions s on s.user_id=u.id and s.id=p_session
 where l.auth_user_id=p_user and a.status='active' and u.deleted_at is null
 and not coalesce(u.is_anonymous,false) and (s.not_after is null or s.not_after>now())
$$;
revoke all on function staygrubby.recipe_import_actor(uuid,uuid) from public,anon,authenticated;
create function api.begin_recipe_import(p_user uuid,p_session uuid,p_request uuid) returns text
language plpgsql security definer set search_path='' as $$
declare actor uuid:=staygrubby.recipe_import_actor(p_user,p_session);
 d timestamptz:=date_trunc('day',now() at time zone 'UTC') at time zone 'UTC'; n integer; pending integer;
begin
 if actor is null or p_request is null then raise insufficient_privilege using message='Account unavailable'; end if;
 -- Reuse existing global/account attempt caps and their fixed lock order.
 if not api.reserve_recipe_import(p_user,p_session) then return 'attempt_limit'; end if;
 select successes into n from staygrubby.recipe_import_usage where bucket=actor::text||'-day' and window_start=d for update;
 if staygrubby.recipe_import_actor(p_user,p_session) is distinct from actor then raise insufficient_privilege using message='Account unavailable';end if;
 if n>=5 then return 'daily_limit'; end if;
 select count(*) into pending from staygrubby.recipe_import_reservations where account_id=actor and day_start=d and state='pending' and expires_at>now();
 if n+pending>=5 then return 'attempt_limit'; end if;
 insert into staygrubby.recipe_import_reservations(id,account_id,day_start,expires_at) values(p_request,actor,d,now()+interval '120 seconds');
 delete from staygrubby.recipe_import_reservations where day_start<d-interval '2 days';
 return 'allowed';
end $$;
create function api.finish_recipe_import(p_user uuid,p_session uuid,p_request uuid,p_success boolean) returns boolean
language plpgsql security definer set search_path='' as $$
declare actor uuid:=staygrubby.recipe_import_actor(p_user,p_session); receipt staygrubby.recipe_import_reservations%rowtype;
begin
 if actor is null then raise insufficient_privilege using message='Account unavailable'; end if;
 select * into receipt from staygrubby.recipe_import_reservations where id=p_request and account_id=actor;
 if not found then return false; end if;
 -- Account-day before receipt: the same order used by begin and all finish calls.
 perform 1 from staygrubby.recipe_import_usage where bucket=actor::text||'-day' and window_start=receipt.day_start for update;
 select * into receipt from staygrubby.recipe_import_reservations where id=p_request and account_id=actor for update;
 if staygrubby.recipe_import_actor(p_user,p_session) is distinct from actor then raise insufficient_privilege using message='Account unavailable';end if;
 if receipt.state='succeeded' then return p_success; end if;
 if receipt.state<>'pending' then return not p_success; end if;
 if receipt.expires_at<=now() then
  update staygrubby.recipe_import_reservations set state='expired' where id=p_request;return false;
 end if;
 update staygrubby.recipe_import_reservations set state=case when p_success then 'succeeded' else 'failed' end where id=p_request;
 if p_success then update staygrubby.recipe_import_usage set successes=successes+1 where bucket=actor::text||'-day' and window_start=receipt.day_start;end if;
 return true;
end $$;
revoke all on function api.begin_recipe_import(uuid,uuid,uuid),api.finish_recipe_import(uuid,uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function api.begin_recipe_import(uuid,uuid,uuid),api.finish_recipe_import(uuid,uuid,uuid,boolean) to service_role;
commit;
-- Owner policy: no StayGrubby daily/monthly allowance; provider quota is authoritative.
-- Retain only a short per-account burst guard. Never disables cloud by date.
begin;
create or replace function api.reserve_recipe_import(p_user uuid,p_session uuid) returns boolean
language plpgsql security definer set search_path='' as $$
declare actor uuid:=staygrubby.recipe_import_actor(p_user,p_session); w timestamptz:=date_trunc('minute',now()); n integer;
begin
 if actor is null then raise insufficient_privilege using message='Account unavailable';end if;
 insert into staygrubby.recipe_import_usage(bucket,window_start,account_id) values(actor::text||'-minute',w,actor) on conflict do nothing;
 select attempts into n from staygrubby.recipe_import_usage where bucket=actor::text||'-minute' and window_start=w for update;
 if staygrubby.recipe_import_actor(p_user,p_session) is distinct from actor then raise insufficient_privilege using message='Account unavailable';end if;
 if n>=3 then return false;end if;
 update staygrubby.recipe_import_usage set attempts=attempts+1 where bucket=actor::text||'-minute' and window_start=w;
 delete from staygrubby.recipe_import_usage where window_start<now()-interval '2 days';
 return true;
end $$;
-- Compatibility for the briefly deployed allowance function: no seats, success
-- counting or daily checks. Kept server-only while clients/functions roll forward.
create or replace function api.begin_recipe_import(p_user uuid,p_session uuid,p_request uuid) returns text
language plpgsql security definer set search_path='' as $$
begin
 if api.reserve_recipe_import(p_user,p_session) then return 'allowed';end if;return 'attempt_limit';
end $$;
create or replace function api.finish_recipe_import(p_user uuid,p_session uuid,p_request uuid,p_success boolean) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if staygrubby.recipe_import_actor(p_user,p_session) is null then raise insufficient_privilege using message='Account unavailable';end if;
 return true;
end $$;
-- Historical ledger/column are inert, private, and cascade on account erasure.
-- Do not destroy any valid in-flight bookkeeping during the policy transition.
commit;
-- Optional Recipe-revision metadata only. No Dish/attempt/tag/ranking migration.
begin;
alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_creator;
revoke all on function staygrubby.recipe_content_before_creator(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_creator(value); a jsonb; x jsonb; k text; v jsonb;
 codes text[]:=array['peanuts','treeNuts','sesame','milk','egg','wheat','soy','fish','shellfish'];
begin
 if value ? 'elapsedMinutes' and value->'elapsedMinutes'<>'null'::jsonb then
  v:=value->'elapsedMinutes';
  if jsonb_typeof(v)<>'number' or (v::text)::numeric not between 0 and 10080 or trunc((v::text)::numeric)<>(v::text)::numeric then raise exception 'Invalid elapsed time' using errcode='22023';end if;
  if (v::text)::integer<greatest(coalesce((clean->>'prepMinutes')::integer,0),coalesce((clean->>'cookMinutes')::integer,0)) then raise exception 'Invalid elapsed workflow' using errcode='22023';end if;
  clean:=clean||jsonb_build_object('elapsedMinutes',(v::text)::integer);
 end if;
 if value ? 'metadataOrigins' and value->'metadataOrigins'<>'null'::jsonb then
  v:=value->'metadataOrigins';
  if jsonb_typeof(v)<>'object' then raise exception 'Invalid origins' using errcode='22023';end if;
  for k,x in select key,val from jsonb_each(v) as e(key,val) loop
   if k not in('yield','prepMinutes','cookMinutes','totalMinutes','cuisine') or jsonb_typeof(x)<>'string' or (x#>>'{}') not in('provided','derived','estimated','unknown') then raise exception 'Invalid origin' using errcode='22023';end if;
  end loop;
  clean:=clean||jsonb_build_object('metadataOrigins',v);
 end if;
 if value ? 'allergens' and value->'allergens'<>'null'::jsonb then
  a:=value->'allergens';
  if jsonb_typeof(a)<>'object' or exists(select 1 from jsonb_object_keys(a) as fields(key) where fields.key not in('contains','possible','reviewIngredients')) then raise exception 'Invalid allergen information' using errcode='22023';end if;
  foreach k in array array['contains','possible','reviewIngredients'] loop
   v:=a->k;
   if jsonb_typeof(v) is distinct from 'array' or jsonb_array_length(v)>(case when k='reviewIngredients' then 100 else 9 end) then raise exception 'Invalid allergen list' using errcode='22023';end if;
   for x in select item from jsonb_array_elements(v) item loop
    if jsonb_typeof(x)<>'string' or length(x#>>'{}')>500 or (k<>'reviewIngredients' and not ((x#>>'{}')=any(codes))) then raise exception 'Invalid allergen code' using errcode='22023';end if;
   end loop;
  end loop;
  clean:=clean||jsonb_build_object('allergens',a);
 end if;
 if octet_length(clean::text)>40000 then raise exception 'Recipe too large' using errcode='22023';end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;
-- Add elapsed time to the already-authorized compact cookbook cards. No new
-- discovery, Recipe/Dish relationship or filtering behavior.
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_creator_metadata;
revoke all on function staygrubby.recipe_api_before_creator_metadata(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare result jsonb; cards jsonb;
begin
 result:=staygrubby.recipe_api_before_creator_metadata(action,payload);
 if action='cookbook_index' then
  select coalesce(jsonb_agg(e.value||jsonb_strip_nulls(jsonb_build_object('elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins')) order by e.ordinality),'[]'::jsonb)
   into cards from jsonb_array_elements(result->'entries') with ordinality e(value,ordinality)
   join staygrubby.recipes r on r.id=(e.value->>'recipeID')::uuid;
  result:=jsonb_set(result,'{entries}',cards);
 end if;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
commit;
-- Independent Food Bible objects; existing Recipe/Dish/cooking/evidence rows stay untouched.
begin;
create table staygrubby.recipe_photos (
 id uuid primary key, owner_id uuid not null references staygrubby.accounts(id) on delete cascade,
 path text not null unique, sha256 text not null check(sha256 ~ '^[0-9a-f]{64}$'),
 byte_count integer not null check(byte_count between 1 and 2097152), ready boolean not null default false,
 created_at timestamptz not null default now(), unique(owner_id,id),
 check(path=owner_id::text||'/'||id::text||'.jpg')
);
create index recipe_photos_owner on staygrubby.recipe_photos(owner_id,created_at);
alter table staygrubby.recipe_photos enable row level security;
revoke all on staygrubby.recipe_photos from public,anon,authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('recipe-photos','recipe-photos',false,2097152,array['image/jpeg']);

-- A removed current photo may still belong to immutable history/a completed cook.
create function staygrubby.recipe_photo_referenced(asset uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes where content->>'photoID'=asset::text)
 or exists(select 1 from staygrubby.recipe_revisions where content->>'photoID'=asset::text)
 or exists(select 1 from staygrubby.recipe_cooks where snapshot->>'photoID'=asset::text)
$$;
revoke all on function staygrubby.recipe_photo_referenced(uuid) from public,anon,authenticated;
create index recipes_photo_reference on staygrubby.recipes((content->>'photoID')) where content ? 'photoID';
create index recipe_revisions_photo_reference on staygrubby.recipe_revisions((content->>'photoID')) where content ? 'photoID';
create index recipe_cooks_photo_reference on staygrubby.recipe_cooks((snapshot->>'photoID')) where snapshot ? 'photoID';

create function staygrubby.recipe_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; asset staygrubby.recipe_photos%rowtype;
begin
 if bucket is distinct from 'recipe-photos' or mode not in('read','write','delete') then return false; end if;
 actor:=staygrubby.media_owner(); if actor is null then return false; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.media_owner() is distinct from actor then return false; end if;
 select * into asset from staygrubby.recipe_photos p where p.path=recipe_object_allowed.path;
 if asset.id is null then return false; end if;
 if mode<>'read' then perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe-photo:'||asset.id::text,0));
  select * into asset from staygrubby.recipe_photos p where p.path=recipe_object_allowed.path;
 end if;
 if mode='read' then
  return asset.owner_id=actor or (asset.ready and exists(select 1 from staygrubby.recipes r
    where r.content->>'photoID'=asset.id::text and staygrubby.recipe_visible(actor,r.id)));
 elsif mode='write' then return asset.owner_id=actor and not asset.ready;
 else return asset.owner_id=actor and not staygrubby.recipe_photo_referenced(asset.id);
 end if;
end $$;
revoke all on function staygrubby.recipe_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.recipe_object_allowed(text,text,text) to authenticated;
create policy recipe_photo_read on storage.objects for select to authenticated using(staygrubby.recipe_object_allowed(bucket_id,name,'read'));
create policy recipe_photo_insert on storage.objects for insert to authenticated with check(staygrubby.recipe_object_allowed(bucket_id,name,'write'));
-- No UPDATE policy: published immutable paths cannot be replaced, even by the owner.
create policy recipe_photo_delete on storage.objects for delete to authenticated using(staygrubby.recipe_object_allowed(bucket_id,name,'delete'));

alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_independent;
revoke all on function staygrubby.recipe_content_before_independent(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_independent(value);
begin
 if value ? 'photoID' and value->'photoID'<>'null'::jsonb then
  if jsonb_typeof(value->'photoID')<>'string' then raise exception 'Invalid recipe photo' using errcode='22023'; end if;
  clean:=clean||jsonb_build_object('photoID',(value->>'photoID')::uuid::text);
 end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_independent;
revoke all on function staygrubby.recipe_api_before_independent(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); rid uuid:=(payload->>'recipeID')::uuid; asset uuid:=(payload->>'assetID')::uuid;
 result jsonb; value jsonb; photo staygrubby.recipe_photos%rowtype; recipe staygrubby.recipes%rowtype; source_revision integer;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='library_index' then
  -- Recipe UUID is both identity and cursor. One card even with multiple Dish links.
  select coalesce(jsonb_agg(card order by id),'[]'::jsonb) into result from (
   select r.id,jsonb_build_object('recipeID',r.id,'dishID',d.id,'dishTitle',coalesce(d.name,r.content->>'title'),
    'recipeTitle',r.content->>'title','course',coalesce(r.content->>'course',d.default_course_code),
    'cuisine',coalesce(r.content->>'cuisine',d.cuisine->>'label'),'revision',r.revision,'updatedAt',extract(epoch from r.updated_at),
    'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
    'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins','source',r.content->>'source',
    'photoID',r.content->>'photoID','searchText',concat_ws(' ',r.content->>'title',d.name,r.content->>'description',
      r.content->>'cuisine',d.cuisine->>'label',r.content->>'source',r.content->>'originalCreator',
      (select string_agg(x,' ') from jsonb_array_elements_text(coalesce(r.content->'ingredients','[]')) x))) card
   from staygrubby.recipes r left join lateral (
    select dish.* from staygrubby.dish_recipes l join staygrubby.dishes dish on dish.account_id=actor and dish.id=l.dish_id and dish.deleted_at is null
     where l.account_id=actor and l.recipe_id=r.id order by l.created_at,dish.id limit 1
   ) d on true
   where staygrubby.recipe_visible(actor,r.id) and (r.owner_id=actor or d.id is not null)
    and (payload->>'beforeID' is null or r.id>(payload->>'beforeID')::uuid)
   order by r.id limit 50
  ) page;
  return jsonb_build_object('entries',result);
 elsif action='history' then
  if not exists(select 1 from staygrubby.recipes r where r.id=rid and r.owner_id=actor) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  select coalesce(jsonb_agg(card order by revision desc),'[]'::jsonb) into result from (
   select v.revision,jsonb_build_object('revision',v.revision,'createdAt',extract(epoch from v.created_at),'title',v.content->>'title') card
   from staygrubby.recipe_revisions v where v.recipe_id=rid and (payload->>'expectedRevision' is null or v.revision<(payload->>'expectedRevision')::integer)
   order by v.revision desc limit 50) page;
  return jsonb_build_object('versions',result);
 elsif action='restore' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));
  select * into recipe from staygrubby.recipes r where r.id=rid and r.owner_id=actor for update;
  if recipe.id is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  source_revision:=(payload->>'sourceRevision')::integer;
  select v.content into value from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=source_revision;
  if value is null then raise exception 'Revision unavailable' using errcode='22023'; end if;
  if recipe.revision is distinct from (payload->>'expectedRevision')::integer then raise exception 'Recipe changed; reload' using errcode='40001'; end if;
  update staygrubby.recipes set content=value,revision=revision+1,updated_at=now() where id=rid;
  return staygrubby.recipe_card(actor,rid);
 elsif action='prepare_photo' then
  if asset is null or length(coalesce(payload->>'photoHash',''))<>64 or coalesce((payload->>'photoBytes')::integer,0) not between 1 and 2097152 then raise exception 'Invalid photo' using errcode='22023'; end if;
  insert into staygrubby.recipe_photos(id,owner_id,path,sha256,byte_count)
   values(asset,actor,actor::text||'/'||asset::text||'.jpg',payload->>'photoHash',(payload->>'photoBytes')::integer) on conflict(id) do nothing;
  select * into photo from staygrubby.recipe_photos p where p.id=asset and p.owner_id=actor;
  if photo.id is null or photo.sha256 is distinct from payload->>'photoHash' or photo.byte_count is distinct from (payload->>'photoBytes')::integer then raise exception 'Photo unavailable' using errcode='42501'; end if;
  return jsonb_build_object('id',photo.id,'path',photo.path,'sha256',photo.sha256,'ready',photo.ready);
 elsif action='complete_photo' then
  select * into photo from staygrubby.recipe_photos p where p.id=asset and p.owner_id=actor for update;
  if photo.id is null then raise exception 'Photo unavailable' using errcode='42501'; end if;
  if not exists(select 1 from storage.objects where bucket_id='recipe-photos' and name=photo.path and metadata->>'mimetype'='image/jpeg' and (metadata->>'size')::bigint=photo.byte_count) then raise exception 'Upload required' using errcode='55000'; end if;
  update staygrubby.recipe_photos set ready=true where id=asset;
  return jsonb_build_object('id',photo.id,'path',photo.path,'sha256',photo.sha256,'ready',true);
 elsif action='photo' then
  select * into photo from staygrubby.recipe_photos p where p.id=asset and staygrubby.recipe_object_allowed('recipe-photos',p.path,'read');
  if photo.id is null then raise exception 'Photo unavailable' using errcode='42501'; end if;
  return jsonb_build_object('id',photo.id,'path',photo.path,'sha256',photo.sha256,'ready',photo.ready);
 elsif action='cleanup_photos' then
  select coalesce(jsonb_agg(path),'[]'::jsonb) into result from (select p.path from staygrubby.recipe_photos p where p.owner_id=actor and p.created_at<now()-interval '1 day' and not staygrubby.recipe_photo_referenced(p.id) order by p.created_at limit 25) paths;
  return jsonb_build_object('paths',result);
 elsif action='save' then
  -- JSON photo ownership is checked in addition to Storage authorization; old clients cannot erase a photo silently.
  select * into recipe from staygrubby.recipes r where r.id=rid;
  if recipe.id is null and payload->>'expectedRevision' is not null then raise exception 'Recipe was deleted; save explicitly as a new Recipe' using errcode='40001'; end if;
  if recipe.content ? 'photoID' and not (payload->'recipe' ? 'photoID') and coalesce(payload->>'removeRecipePhoto','false')<>'true' then
   payload:=jsonb_set(payload,'{recipe,photoID}',recipe.content->'photoID');
  end if;
  asset:=nullif(payload->'recipe'->>'photoID','')::uuid;
  if asset is not null then
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe-photo:'||asset::text,0));
   if not exists(select 1 from staygrubby.recipe_photos p join storage.objects o on o.bucket_id='recipe-photos' and o.name=p.path and o.metadata->>'mimetype'='image/jpeg' and (o.metadata->>'size')::bigint=p.byte_count where p.id=asset and p.owner_id=actor and p.ready) then raise exception 'Photo upload required' using errcode='42501'; end if;
  end if;
 elsif action='associate_cook' then
  -- Explicit association only: never guess/backfill what an old cook used from its current Dish link.
  select * into recipe from staygrubby.recipes r where r.id=rid and staygrubby.recipe_visible(actor,r.id) for share;
  if recipe.id is null or recipe.revision is distinct from (payload->>'expectedRevision')::integer then raise exception 'Recipe changed; review first' using errcode='40001'; end if;
  if not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=actor and a.id=(payload->>'attemptID')::uuid and a.ranked_item_id=(payload->>'targetID')::uuid and a.deleted_at is null) then raise exception 'Cook unavailable' using errcode='42501'; end if;
  insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,attempt_id,snapshot,recipe_revision,completed_at)
   values((payload->>'originID')::uuid,actor,rid,(payload->>'targetID')::uuid,(payload->>'attemptID')::uuid,recipe.content,recipe.revision,now()) on conflict(account_id,item_id) do nothing;
  if not exists(select 1 from staygrubby.recipe_cooks c where c.account_id=actor and c.item_id=(payload->>'targetID')::uuid and c.recipe_id=rid and c.recipe_revision=recipe.revision) then raise exception 'Cook already has a different Recipe snapshot' using errcode='40001'; end if;
  return staygrubby.recipe_api_before_independent('provenance',payload);
 end if;
 return staygrubby.recipe_api_before_independent(action,payload);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
revoke all on function api.recipes(text,jsonb) from public,anon;
grant execute on function api.recipes(text,jsonb) to authenticated;

-- Extend the existing fail-closed account cleanup gate to Recipe bytes.
create or replace function staygrubby.erase_account_data(target_auth_user uuid) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 if job.state='account_erased' then return jsonb_build_object('accountID',job.account_id,'state',job.state); end if;
 if job.state<>'storage_cleared' then raise exception 'Storage cleanup required' using errcode='55000'; end if;
 if exists(select 1 from storage.objects where bucket_id in ('cooking-photos','social-photos','profile-photos','recipe-photos')
           and (name=job.account_id::text or name like job.account_id::text || '/%'))
 then raise exception 'Storage cleanup incomplete' using errcode='55000'; end if;
 delete from staygrubby.accounts where id=job.account_id and status='deleting';
 if found or not exists(select 1 from staygrubby.accounts where id=job.account_id) then
  update staygrubby.account_deletion_jobs set state='account_erased',updated_at=clock_timestamp()
   where auth_user_id=target_auth_user returning * into job;
 else raise exception 'Account deletion refused' using errcode='55000';
 end if;
 return jsonb_build_object('accountID',job.account_id,'state',job.state);
end $$;
notify pgrst,'reload schema';
commit;
-- Explicitly authorized development identity, not an application login path.
-- No public issuer, passwords, email-provider changes, or arbitrary user targets.
begin;
create schema development;
revoke all on schema development from public,anon,authenticated,service_role;
create table development.recipe_test_identity (
 singleton boolean primary key default true check(singleton),
 auth_user_id uuid unique references auth.users(id) on delete set null
);
insert into development.recipe_test_identity(singleton) values(true);
create table development.recipe_test_login (
 id uuid primary key,
 proof_hash text not null check(proof_hash ~ '^[0-9a-f]{64}$'),
 expires_at timestamptz not null default (now()+interval '5 minutes'),
 consumed_at timestamptz
);
alter table development.recipe_test_identity enable row level security;
alter table development.recipe_test_login enable row level security;
revoke all on all tables in schema development from public,anon,authenticated,service_role;

-- Only a project administrator/owner connection can issue a capability.
-- The random 256-bit preimage remains on the developer's machine, never in SQL.
create function development.issue_recipe_test_login(p_id uuid,p_hash text) returns void
language sql security invoker set search_path='' as $$
 insert into development.recipe_test_login(id,proof_hash) values(p_id,p_hash);
$$;
revoke all on function development.issue_recipe_test_login(uuid,text) from public,anon,authenticated,service_role;

-- Definers are necessary to keep both tables unexposed and inaccessible to
-- ordinary clients. EXECUTE is service-role only; neither accepts a real target.
create function api.consume_recipe_test_login(p_id uuid,p_hash text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 update development.recipe_test_login set consumed_at=clock_timestamp()
 where id=p_id and proof_hash=p_hash and consumed_at is null and expires_at>clock_timestamp();
 if not found then raise insufficient_privilege using message='Development authorization unavailable';end if;
 return (select jsonb_build_object('userID',auth_user_id) from development.recipe_test_identity where singleton);
end $$;
create function api.bind_recipe_test_identity(p_request uuid,p_user uuid) returns void
language plpgsql security definer set search_path='' as $$
declare existing uuid;
begin
 if not exists(select 1 from development.recipe_test_login where id=p_request and consumed_at is not null and expires_at>clock_timestamp())
 or not exists(select 1 from auth.users u where u.id=p_user and not u.is_anonymous and u.deleted_at is null
   and to_jsonb(u)->>'email'='recipe-validation@staygrubby.invalid'
   and to_jsonb(u)->'raw_app_meta_data'->>'staygrubby_development_identity'='recipe-validation')
 then raise insufficient_privilege using message='Development identity unavailable';end if;
 select auth_user_id into existing from development.recipe_test_identity where singleton for update;
 if existing is not null and existing<>p_user then raise insufficient_privilege using message='Development identity mismatch';end if;
 update development.recipe_test_identity set auth_user_id=p_user where singleton;
end $$;
revoke all on function api.consume_recipe_test_login(uuid,text),api.bind_recipe_test_identity(uuid,uuid) from public,anon,authenticated;
grant execute on function api.consume_recipe_test_login(uuid,text),api.bind_recipe_test_identity(uuid,uuid) to service_role;
commit;
-- Deliberate social Recipe attachment; no backfill or private cooking mutations.
begin;
create table staygrubby.post_recipes (
 post_id uuid primary key references staygrubby.social_posts(id) on delete cascade,
 recipe_id uuid not null, recipe_revision integer not null,
 created_at timestamptz not null default now(),
 foreign key(recipe_id,recipe_revision) references staygrubby.recipe_revisions(recipe_id,revision) on delete cascade
);
create index post_recipes_recipe on staygrubby.post_recipes(recipe_id,recipe_revision);
create table staygrubby.recipe_forks (
 recipe_id uuid primary key references staygrubby.recipes(id) on delete cascade,
 source_recipe_id uuid references staygrubby.recipes(id) on delete set null,
 source_revision integer not null, source_owner_id uuid references staygrubby.accounts(id) on delete set null,
 source_post_id uuid references staygrubby.social_posts(id) on delete set null,
 created_at timestamptz not null default now()
);
alter table staygrubby.post_recipes enable row level security;
alter table staygrubby.recipe_forks enable row level security;
revoke all on staygrubby.post_recipes,staygrubby.recipe_forks from public,anon,authenticated;

-- Social reads use ONLY an intentionally shared archived revision. No private history API.
create function staygrubby.shared_recipe_card(viewer uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('postID',p.id,'recipeID',r.id,'revision',s.recipe_revision,'content',v.content,
 'creator',staygrubby.social_person(viewer,r.owner_id),'cook',staygrubby.social_person(viewer,p.author_id),
 'photoPath',case when p.photo_ready then p.photo_path end,'isAuthor',p.author_id=viewer)
 from staygrubby.post_recipes s join staygrubby.social_posts p on p.id=s.post_id
 join staygrubby.recipes r on r.id=s.recipe_id and r.owner_id=p.author_id
 join staygrubby.recipe_revisions v on v.recipe_id=s.recipe_id and v.revision=s.recipe_revision
 where s.post_id=post and r.visibility='friends' and staygrubby.recipe_visible(viewer,r.id)
 and staygrubby.social_can_view(viewer,p.id)
$$;
revoke all on function staygrubby.shared_recipe_card(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_recipe_sharing;
revoke all on function staygrubby.social_post_card_before_recipe_sharing(uuid,uuid) from public,anon,authenticated;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_recipe_sharing(viewer,post); shared jsonb;
begin
 if card is null then return null; end if;
 shared:=staygrubby.shared_recipe_card(viewer,post);
 -- Overrides the legacy implicit cook association; absent explicit consent means no Recipe.
 return card||jsonb_build_object('recipeID',shared->'recipeID','recipeRevision',shared->'revision',
  'recipeAttachmentPresent',case when (card->>'isAuthor')::boolean then exists(select 1 from staygrubby.post_recipes where post_id=post) else shared is not null end);
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;

-- Only the author can choose a Recipe they own. A borrowed/shared cook cannot delegate ownership.
create function staygrubby.share_post_recipe(actor uuid,pid uuid,rid uuid,version integer) returns void
language plpgsql volatile security definer set search_path='' as $$
declare r staygrubby.recipes%rowtype;
begin
 perform 1 from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null and moderation_state='active' for update;
 if not found then raise exception 'Post unavailable' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));
 select * into r from staygrubby.recipes where id=rid and owner_id=actor for update;
 if staygrubby.social_actor() is distinct from actor or r.id is null or not exists(select 1 from staygrubby.recipe_revisions where recipe_id=rid and revision=version)
 then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 if exists(select 1 from staygrubby.post_recipes where post_id=pid) then
  if not exists(select 1 from staygrubby.post_recipes where post_id=pid and recipe_id=rid and recipe_revision=version)
  then raise exception 'Remove the existing attachment first' using errcode='40001'; end if;
  return;
 end if;
 -- Explicit share consent enables current-friends Recipe visibility. Content stays exact.
 if r.visibility<>'friends' then
  update staygrubby.recipes set visibility='friends',revision=revision+1,updated_at=now() where id=rid;
 end if;
 insert into staygrubby.post_recipes(post_id,recipe_id,recipe_revision) values(pid,rid,version);
end $$;
revoke all on function staygrubby.share_post_recipe(uuid,uuid,uuid,integer) from public,anon,authenticated;

alter function staygrubby.social_content(text,jsonb) rename to social_content_before_recipe_sharing;
revoke all on function staygrubby.social_content_before_recipe_sharing(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); result jsonb; pid uuid; existed boolean;
begin
 if action<>'prepare' then return staygrubby.social_content_before_recipe_sharing(action,payload); end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post-source:'||actor::text||':'||coalesce(payload->>'attemptID',''),0));
 select exists(select 1 from staygrubby.social_posts where author_id=actor and source_attempt_id=(payload->>'attemptID')::uuid and deleted_at is null) into existed;
 result:=staygrubby.social_content_before_recipe_sharing(action,payload-'recipeID'-'sourceRevision'-'includeRecipe');
 pid:=(result->'posts'->0->>'id')::uuid;
 -- Retries never change an already prepared/published attachment or its consent.
 if not existed and coalesce((payload->>'includeRecipe')::boolean,false) then
  if coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Recipe share confirmation required' using errcode='22023'; end if;
  perform staygrubby.share_post_recipe(actor,pid,(payload->>'recipeID')::uuid,(payload->>'sourceRevision')::integer);
 end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(actor,pid)));
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create or replace function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;

-- Recipe history/photos remain private unless the exact archived image is intentionally shared.
create or replace function staygrubby.recipe_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; asset staygrubby.recipe_photos%rowtype;
begin
 if bucket is distinct from 'recipe-photos' or mode is null or mode not in('read','write','delete') then return false; end if;
 actor:=staygrubby.media_owner(); if actor is null then return false; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.media_owner() is distinct from actor then return false; end if;
 select * into asset from staygrubby.recipe_photos p where p.path=recipe_object_allowed.path;
 if asset.id is null then return false; end if;
 if mode<>'read' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe-photo:'||asset.id::text,0));
  select * into asset from staygrubby.recipe_photos p where p.path=recipe_object_allowed.path;
 end if;
 if mode='read' then
  return asset.owner_id=actor or (asset.ready and (exists(select 1 from staygrubby.recipes r
   where r.content->>'photoID'=asset.id::text and staygrubby.recipe_visible(actor,r.id))
   or exists(select 1 from staygrubby.post_recipes s join staygrubby.recipe_revisions v on v.recipe_id=s.recipe_id and v.revision=s.recipe_revision
    where v.content->>'photoID'=asset.id::text and staygrubby.shared_recipe_card(actor,s.post_id) is not null)));
 elsif mode='write' then return asset.owner_id=actor and not asset.ready;
 else return asset.owner_id=actor and not staygrubby.recipe_photo_referenced(asset.id);
 end if;
end $$;
revoke all on function staygrubby.recipe_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.recipe_object_allowed(text,text,text) to authenticated;
-- Preserve the same policy entry point and immutable upload/deletion rules.
alter policy recipe_photo_read on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'read'));
alter policy recipe_photo_insert on storage.objects with check(staygrubby.recipe_object_allowed(bucket_id,name,'write'));
alter policy recipe_photo_delete on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'delete'));

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_social;
revoke all on function staygrubby.recipe_api_before_social(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); pid uuid:=(payload->>'postID')::uuid; rid uuid:=(payload->>'recipeID')::uuid;
 result jsonb; shared jsonb; content jsonb; r staygrubby.recipes%rowtype; c staygrubby.recipe_cooks%rowtype; attempt uuid:=(payload->>'attemptID')::uuid;
 fork_id uuid:=(payload->>'targetID')::uuid; version integer; source_owner uuid;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='share_options' then
  if pid is not null then
   select source_attempt_id into attempt from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null;
  end if;
  if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=attempt and deleted_at is null) then raise exception 'Cook unavailable' using errcode='42501'; end if;
  select * into c from staygrubby.recipe_cooks where account_id=actor and attempt_id=attempt and completed_at is not null;
  if c.id is not null then rid:=c.recipe_id; version:=c.recipe_revision;
  else
   select l.recipe_id into rid from staygrubby.dish_recipes l join staygrubby.cooking_attempts a on a.account_id=actor and a.dish_id=l.dish_id
   where l.account_id=actor and a.id=attempt;
   select revision into version from staygrubby.recipes where id=rid;
  end if;
  select * into r from staygrubby.recipes where id=rid and owner_id=actor;
  if r.id is null then return jsonb_build_object('recipe',null); end if;
  select v.content into content from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=version;
  return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)||jsonb_build_object('content',content,'revision',version),'fromCookSnapshot',c.id is not null);
 elsif action='shared_post' then
  shared:=staygrubby.shared_recipe_card(actor,pid);
  if shared is null then raise exception 'Recipe unavailable' using errcode='42501'; end if; return shared;
 elsif action in('share_post','unshare_post') then
  if coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Confirm sharing change' using errcode='22023'; end if;
  perform 1 from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null and moderation_state='active' for update;
  if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Post unavailable' using errcode='42501'; end if;
  if action='unshare_post' then delete from staygrubby.post_recipes where post_id=pid;
  else perform staygrubby.share_post_recipe(actor,pid,rid,(payload->>'sourceRevision')::integer); end if;
  return '{}';
 elsif action in('fork_post','fork') then
  if fork_id is null or coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Confirm independent copy' using errcode='22023'; end if;
  if action='fork_post' then
   shared:=staygrubby.shared_recipe_card(actor,pid);
   if shared is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
   rid:=(shared->>'recipeID')::uuid;version:=(shared->>'revision')::integer;content:=shared->'content';
  else
   select * into r from staygrubby.recipes where id=rid and staygrubby.recipe_visible(actor,id);
   if r.id is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
   version:=r.revision;content:=r.content;
  end if;
  select owner_id into source_owner from staygrubby.recipes where id=rid;
  -- No foreign media ownership/reference transfer. The recipient may add their own photo.
  content:=content-'photoID';
  content:=jsonb_set(content,'{originalCreator}',to_jsonb(coalesce(content->>'originalCreator',staygrubby.social_person(actor,source_owner)->>'displayName','Original creator')));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||fork_id::text,0));
  if staygrubby.social_actor() is distinct from actor or not staygrubby.recipe_visible(actor,rid) or (action='fork_post' and staygrubby.shared_recipe_card(actor,pid) is null)
  then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  if exists(select 1 from staygrubby.recipes where id=fork_id) then
   if not exists(select 1 from staygrubby.recipes x join staygrubby.recipe_forks f on f.recipe_id=x.id where x.id=fork_id and x.owner_id=actor and f.source_recipe_id=rid and f.source_revision=version and f.source_post_id is not distinct from pid)
   then raise exception 'Copy identity unavailable' using errcode='42501'; end if;
  else
   insert into staygrubby.recipes(id,owner_id,content,visibility) values(fork_id,actor,content,'private');
   insert into staygrubby.recipe_forks(recipe_id,source_recipe_id,source_revision,source_owner_id,source_post_id) values(fork_id,rid,version,source_owner,pid);
  end if;
  return staygrubby.recipe_card(actor,fork_id);
 elsif action='fork_provenance' then
  if not exists(select 1 from staygrubby.recipes where id=rid and owner_id=actor) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  select jsonb_build_object('sourceRecipeID',case when staygrubby.recipe_visible(actor,f.source_recipe_id) then f.source_recipe_id end,
   'sourceRevision',f.source_revision,'creator',case when f.source_owner_id=actor or staygrubby.shared_friends(actor,f.source_owner_id) then staygrubby.social_person(actor,f.source_owner_id) end,
   'postID',case when staygrubby.social_can_view(actor,f.source_post_id) then f.source_post_id end) into result from staygrubby.recipe_forks f where f.recipe_id=rid;
  return jsonb_build_object('provenance',result);
 end if;
 return staygrubby.recipe_api_before_social(action,payload);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;

-- Bypass only the old implicit Recipe transfer; preserve the actual social-origin implementation.
alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_explicit_recipe;
revoke all on function staygrubby.social_cooking_before_explicit_recipe(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); result jsonb; shared jsonb; pid uuid;
 c staygrubby.recipe_cooks%rowtype;
begin
 if action not in('recreate','claim') then return staygrubby.social_cooking_before_explicit_recipe(action,payload); end if;
 result:=staygrubby.social_cooking_before_recipes(action,payload);
 if action='recreate' then pid:=(payload->>'postID')::uuid;
 else
  select p.id into pid from staygrubby.shared_cooks e join staygrubby.social_posts p on p.author_id=e.owner_id and p.source_attempt_id=e.source_attempt_id
  where e.id=(payload->>'eventID')::uuid and staygrubby.shared_recipe_card(actor,p.id) is not null order by p.created_at desc limit 1;
 end if;
 shared:=staygrubby.shared_recipe_card(actor,pid);
 if shared is not null then
  insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,snapshot,recipe_revision)
   values((result->>'id')::uuid,actor,(shared->>'recipeID')::uuid,(result->>'itemID')::uuid,shared->'content',(shared->>'revision')::integer)
   on conflict(account_id,item_id) do nothing;
  select * into c from staygrubby.recipe_cooks where account_id=actor and item_id=(result->>'itemID')::uuid;
  result:=result||jsonb_build_object('recipeOriginID',c.id,'recipeSnapshot',c.snapshot);
 end if;
 return result;
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create or replace function api.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb language sql volatile security invoker set search_path='' as $$ select staygrubby.social_cooking(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- A foreign historical cook snapshot must not hide a separately owned linked copy.
-- Preserve both the deployed integration migration and every existing snapshot.
begin;
create function staygrubby.owned_recipe_share_option(payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); attempt uuid:=(payload->>'attemptID')::uuid;
 rid uuid; version integer; content jsonb; historical boolean:=false;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if payload->>'postID' is not null then
  select source_attempt_id into attempt from staygrubby.social_posts where id=(payload->>'postID')::uuid and author_id=actor and deleted_at is null;
 end if;
 if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=attempt and deleted_at is null)
 then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select c.recipe_id,c.recipe_revision into rid,version from staygrubby.recipe_cooks c
 join staygrubby.recipes r on r.id=c.recipe_id and r.owner_id=actor
 where c.account_id=actor and c.attempt_id=attempt and c.completed_at is not null;
 historical:=found;
 if not historical then
  select r.id,r.revision into rid,version from staygrubby.dish_recipes l
  join staygrubby.cooking_attempts a on a.account_id=actor and a.dish_id=l.dish_id and a.id=attempt
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor;
 end if;
 if rid is null then return jsonb_build_object('recipe',null); end if;
 select v.content into content from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=version;
 return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)||jsonb_build_object('content',content,'revision',version),'fromCookSnapshot',historical);
end $$;
revoke all on function staygrubby.owned_recipe_share_option(jsonb) from public,anon,authenticated;
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_owned_copy_options;
revoke all on function staygrubby.recipe_api_before_owned_copy_options(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
begin
 if action='share_options' then return staygrubby.owned_recipe_share_option(payload); end if;
 return staygrubby.recipe_api_before_owned_copy_options(action,payload);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Stage 1 additive Dish text and bounded existing cook-owned photo collections.
-- No backfill, copying, Storage mutation or changes to ranking/Recipe/social functions.
begin;
alter table staygrubby.dishes add column public_description text;
alter table staygrubby.dishes add column private_notes text;
alter table staygrubby.dishes add constraint dish_public_description_length check (char_length(public_description)<=2000);
alter table staygrubby.dishes add constraint dish_private_notes_length check (char_length(private_notes)<=8000);
comment on column staygrubby.dishes.private_notes is 'Owner-only Dish notes. Never include in social snapshots, links, Recipe claims or exports.';

create or replace function staygrubby.apply_cooking_operation(envelope jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 owner uuid; revision bigint; operation uuid; installation uuid; predecessor uuid; expected bigint;
 payload_bytes bytea; changes jsonb; row jsonb; data jsonb; entity text; identity text; target text;
 existing staygrubby.sync_operations%rowtype; prior staygrubby.sync_operations%rowtype; result jsonb; known boolean;
begin
 owner := (staygrubby.provision_account()->>'account_id')::uuid;
 select sync_revision into revision from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck live session after the account lock wait.
 if (envelope->>'accountID')::uuid is distinct from owner then
  raise exception 'Account mismatch' using errcode='42501'; end if;
 if not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null)
 then raise exception 'Restore required' using errcode='55000'; end if;
 operation := (envelope->>'operationID')::uuid; installation := (envelope->>'storeID')::uuid;
 expected := (envelope->>'expectedRevision')::bigint; predecessor := (envelope->>'predecessorID')::uuid;
 if operation is null or installation is null or expected is null or expected<0 or coalesce(envelope->>'kind','')=''
 then raise exception 'Invalid operation' using errcode='22023'; end if;
 payload_bytes := decode(envelope->>'payload','base64');
 if payload_bytes is null or octet_length(payload_bytes)>8388608
  or encode(sha256(payload_bytes),'hex') is distinct from envelope->>'payloadHash'
 then raise exception 'Invalid payload hash or size' using errcode='22023'; end if;
 select * into existing from staygrubby.sync_operations where account_id=owner and operation_id=operation;
 if found then
  if (existing.store_id,existing.kind,existing.payload_hash,existing.expected_revision,existing.predecessor_id)
   is distinct from (installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor)
  then raise exception 'Operation identity reused' using errcode='23505'; end if;
  return existing.receipt;
 end if;
 if predecessor is not null then
  select * into prior from staygrubby.sync_operations where account_id=owner and operation_id=predecessor and store_id=installation;
  if not found then raise exception 'Invalid predecessor' using errcode='22023'; end if;
 end if;
 if expected<>revision and not (predecessor is not null and prior.accepted_revision=revision
   and expected between prior.expected_revision and prior.accepted_revision)
 then raise exception 'Revision conflict' using errcode='40001'; end if;
 changes := convert_from(payload_bytes,'UTF8')::jsonb;
 if jsonb_typeof(changes->'upserts') is distinct from 'array' or jsonb_typeof(changes->'deletions') is distinct from 'array'
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')>20000
  or jsonb_array_length(changes->'upserts')+jsonb_array_length(changes->'deletions')=0
 then raise exception 'Invalid change set' using errcode='22023'; end if;
 if exists(select 1 from jsonb_array_elements(changes->'upserts') r group by r->'reference' having count(*)>1)
  or exists(select 1 from jsonb_array_elements(changes->'deletions') r group by r having count(*)>1)
 then raise exception 'Duplicate reference' using errcode='22023'; end if;
 -- Legacy editors replaced all photos. Once a cook has a gallery, require
 -- the additive capability before a partial media edit; normal cook deletion remains valid.
 if changes->>'photoCollectionVersion' is distinct from '1' and envelope->>'kind' <> 'deleteCook'
  and exists(select 1 from jsonb_array_elements(changes->'deletions') d
   join staygrubby.media m on d->>'entity'='media' and m.account_id=owner and m.id=case when d->>'entity'='media' then (d->>'key')::uuid end and m.deleted_at is null
   where (select count(*) from staygrubby.media p where p.account_id=owner and p.attempt_id=m.attempt_id and p.deleted_at is null)>1)
 then raise exception 'Update required to edit this photo collection' using errcode='55000'; end if;
 -- Deletions first: free active Source/version uniqueness, never physically remove identities.
 for row in select value from jsonb_array_elements(changes->'deletions') loop
  entity := row->>'entity'; identity := row->>'key';
  target := case entity when 'dish' then 'dishes' when 'source' then 'dish_sources'
   when 'attempt' then 'cooking_attempts' when 'rankedItem' then 'ranked_items'
   when 'comparison' then 'comparisons' when 'media' then 'media' when 'tag' then 'tags' end;
  if target is null then raise exception 'Infrastructure deletion forbidden' using errcode='22023'; end if;
  if entity='tag' then
   update staygrubby.tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
   if not found and not exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity)
   then raise exception 'Unknown deletion' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and tag_key=identity and deleted_at is null;
  else
   execute format('update staygrubby.%I set deleted_at=clock_timestamp() where account_id=$1 and id=$2 and deleted_at is null',target) using owner,identity::uuid;
   execute format('select exists(select 1 from staygrubby.%I where account_id=$1 and id=$2)',target) into known using owner,identity::uuid;
   if not known then raise exception 'Unknown deletion' using errcode='22023'; end if;
   if entity='attempt' then
    update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid and deleted_at is null;
   end if;
  end if;
 end loop;
 for row in select value from jsonb_array_elements(changes->'upserts') loop
  entity := row->'reference'->>'entity'; identity := row->'reference'->>'key';
  data := convert_from(decode(row->>'data','base64'),'UTF8')::jsonb;
  if identity is null or (entity<>'legacyArchive' and jsonb_typeof(data) is distinct from 'object')
  then raise exception 'Invalid record' using errcode='22023'; end if;
  case entity
  when 'ranking' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.rankings where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.rankings as current(account_id,id,name,created_at_ref,role)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,'historical')
    on conflict(account_id,id) do update set name=excluded.name,created_at_ref=excluded.created_at_ref
    where (current.name,current.created_at_ref) is distinct from (excluded.name,excluded.created_at_ref);
  when 'dish' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dishes where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   if (data ? 'publicDescription' and jsonb_typeof(data->'publicDescription') not in ('string','null'))
     or (data ? 'privateNotes' and jsonb_typeof(data->'privateNotes') not in ('string','null'))
   then raise exception 'Invalid Dish text' using errcode='22023'; end if;
   insert into staygrubby.dishes as current(account_id,id,name,default_course_code,created_at_ref,source_id,cuisine,public_description,private_notes)
    values(owner,(data->>'id')::uuid,(data->>'name')::text,(data->>'defaultCategoryCode')::text,(data->>'createdAt')::double precision,(data->>'sourceID')::uuid,nullif(data->'cuisine','null'::jsonb),data->>'publicDescription',data->>'privateNotes')
    on conflict(account_id,id) do update set name=excluded.name,default_course_code=excluded.default_course_code,created_at_ref=excluded.created_at_ref,source_id=excluded.source_id,cuisine=case when data ? 'cuisine' then excluded.cuisine else current.cuisine end,
     public_description=case when data ? 'publicDescription' then excluded.public_description else current.public_description end,
     private_notes=case when data ? 'privateNotes' then excluded.private_notes else current.private_notes end
    where (current.name,current.default_course_code,current.created_at_ref,current.source_id,current.cuisine,current.public_description,current.private_notes) is distinct from (excluded.name,excluded.default_course_code,excluded.created_at_ref,excluded.source_id,case when data ? 'cuisine' then excluded.cuisine else current.cuisine end,case when data ? 'publicDescription' then excluded.public_description else current.public_description end,case when data ? 'privateNotes' then excluded.private_notes else current.private_notes end);
  when 'source' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.dish_sources where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.dish_sources as current(account_id,id,type_code,created_at_ref,updated_at_ref,dish_id,cookbook_title,cookbook_authors,cookbook_recipe_name,cookbook_page,restaurant_name,restaurant_dish_name,restaurant_location,online_recipe_name,online_website,online_url,social_creator,social_platform,social_url,social_dish_name,friend_name,friend_note,other_name,other_details)
    values(owner,(data->>'id')::uuid,(data->>'typeCode')::text,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'dishID')::uuid,(data->>'cookbookTitle')::text,(data->>'cookbookAuthors')::text,(data->>'cookbookRecipeName')::text,(data->>'cookbookPage')::text,(data->>'restaurantName')::text,(data->>'restaurantDishName')::text,(data->>'restaurantLocation')::text,(data->>'onlineRecipeName')::text,(data->>'onlineWebsite')::text,(data->>'onlineURL')::text,(data->>'socialCreator')::text,(data->>'socialPlatform')::text,(data->>'socialURL')::text,(data->>'socialDishName')::text,(data->>'friendName')::text,(data->>'friendNote')::text,(data->>'otherName')::text,(data->>'otherDetails')::text)
    on conflict(account_id,id) do update set type_code=excluded.type_code,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,dish_id=excluded.dish_id,cookbook_title=excluded.cookbook_title,cookbook_authors=excluded.cookbook_authors,cookbook_recipe_name=excluded.cookbook_recipe_name,cookbook_page=excluded.cookbook_page,restaurant_name=excluded.restaurant_name,restaurant_dish_name=excluded.restaurant_dish_name,restaurant_location=excluded.restaurant_location,online_recipe_name=excluded.online_recipe_name,online_website=excluded.online_website,online_url=excluded.online_url,social_creator=excluded.social_creator,social_platform=excluded.social_platform,social_url=excluded.social_url,social_dish_name=excluded.social_dish_name,friend_name=excluded.friend_name,friend_note=excluded.friend_note,other_name=excluded.other_name,other_details=excluded.other_details
    where (current.type_code,current.created_at_ref,current.updated_at_ref,current.dish_id,current.cookbook_title,current.cookbook_authors,current.cookbook_recipe_name,current.cookbook_page,current.restaurant_name,current.restaurant_dish_name,current.restaurant_location,current.online_recipe_name,current.online_website,current.online_url,current.social_creator,current.social_platform,current.social_url,current.social_dish_name,current.friend_name,current.friend_note,current.other_name,current.other_details) is distinct from (excluded.type_code,excluded.created_at_ref,excluded.updated_at_ref,excluded.dish_id,excluded.cookbook_title,excluded.cookbook_authors,excluded.cookbook_recipe_name,excluded.cookbook_page,excluded.restaurant_name,excluded.restaurant_dish_name,excluded.restaurant_location,excluded.online_recipe_name,excluded.online_website,excluded.online_url,excluded.social_creator,excluded.social_platform,excluded.social_url,excluded.social_dish_name,excluded.friend_name,excluded.friend_note,excluded.other_name,excluded.other_details);
  when 'rankedItem' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.ranked_items where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.ranked_items as current(account_id,id,ranking_id,name,created_at_ref,strength,uncertainty,session_diagnostics)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'name')::text,(data->>'createdAt')::double precision,(data->>'strength')::double precision,(data->>'uncertainty')::double precision,decode(data->>'sessionDiagnosticsData','base64'))
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,name=excluded.name,created_at_ref=excluded.created_at_ref,strength=excluded.strength,uncertainty=excluded.uncertainty,session_diagnostics=excluded.session_diagnostics
    where (current.ranking_id,current.name,current.created_at_ref,current.strength,current.uncertainty,current.session_diagnostics) is distinct from (excluded.ranking_id,excluded.name,excluded.created_at_ref,excluded.strength,excluded.uncertainty,excluded.session_diagnostics);
  when 'attempt' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.cooking_attempts where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.cooking_attempts as current(account_id,id,dish_id,ranked_item_id,cooked_at_ref,version_title,notes,course_code,sequence_number,created_at_ref,updated_at_ref,is_legacy_import)
    values(owner,(data->>'id')::uuid,(data->>'dishID')::uuid,(data->>'rankedItemID')::uuid,(data->>'cookedAt')::double precision,(data->>'versionTitle')::text,(data->>'notes')::text,(data->>'categoryCode')::text,(data->>'sequenceNumber')::integer,(data->>'createdAt')::double precision,(data->>'updatedAt')::double precision,(data->>'isLegacyImport')::boolean)
    on conflict(account_id,id) do update set dish_id=excluded.dish_id,ranked_item_id=excluded.ranked_item_id,cooked_at_ref=excluded.cooked_at_ref,version_title=excluded.version_title,notes=excluded.notes,course_code=excluded.course_code,sequence_number=excluded.sequence_number,created_at_ref=excluded.created_at_ref,updated_at_ref=excluded.updated_at_ref,is_legacy_import=excluded.is_legacy_import
    where (current.dish_id,current.ranked_item_id,current.cooked_at_ref,current.version_title,current.notes,current.course_code,current.sequence_number,current.created_at_ref,current.updated_at_ref,current.is_legacy_import) is distinct from (excluded.dish_id,excluded.ranked_item_id,excluded.cooked_at_ref,excluded.version_title,excluded.notes,excluded.course_code,excluded.sequence_number,excluded.created_at_ref,excluded.updated_at_ref,excluded.is_legacy_import);
   if jsonb_typeof(data->'tagKeys') is distinct from 'array' then raise exception 'Invalid memberships' using errcode='22023'; end if;
   update staygrubby.attempt_tags set deleted_at=clock_timestamp() where account_id=owner and attempt_id=identity::uuid
    and deleted_at is null and not (data->'tagKeys' ? tag_key);
   insert into staygrubby.attempt_tags as current(account_id,attempt_id,tag_key)
    select owner,identity::uuid,value from jsonb_array_elements_text(data->'tagKeys')
    on conflict(account_id,attempt_id,tag_key) do update set deleted_at=null where current.deleted_at is not null;
  when 'comparison' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.comparisons where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.comparisons as current(account_id,id,ranking_id,first_item_id,second_item_id,preferred_item_id,is_tie,timestamp_ref)
    values(owner,(data->>'id')::uuid,(data->>'rankingID')::uuid,(data->>'firstItemID')::uuid,(data->>'secondItemID')::uuid,(data->>'preferredItemID')::uuid,(data->>'isTie')::boolean,(data->>'timestamp')::double precision)
    on conflict(account_id,id) do update set ranking_id=excluded.ranking_id,first_item_id=excluded.first_item_id,second_item_id=excluded.second_item_id,preferred_item_id=excluded.preferred_item_id,is_tie=excluded.is_tie,timestamp_ref=excluded.timestamp_ref
    where (current.ranking_id,current.first_item_id,current.second_item_id,current.preferred_item_id,current.is_tie,current.timestamp_ref) is distinct from (excluded.ranking_id,excluded.first_item_id,excluded.second_item_id,excluded.preferred_item_id,excluded.is_tie,excluded.timestamp_ref);
  when 'media' then
   if (data->>'id')::uuid is distinct from identity::uuid then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.media where account_id=owner and id=identity::uuid and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.media as current(account_id,id,attempt_id,kind_code,display_filename,thumbnail_filename,pixel_width,pixel_height,sort_order,created_at_ref)
    values(owner,(data->>'id')::uuid,(data->>'attemptID')::uuid,(data->>'kindCode')::text,(data->>'displayFilename')::text,(data->>'thumbnailFilename')::text,(data->>'pixelWidth')::integer,(data->>'pixelHeight')::integer,(data->>'sortOrder')::integer,(data->>'createdAt')::double precision)
    on conflict(account_id,id) do update set attempt_id=excluded.attempt_id,kind_code=excluded.kind_code,display_filename=excluded.display_filename,thumbnail_filename=excluded.thumbnail_filename,pixel_width=excluded.pixel_width,pixel_height=excluded.pixel_height,sort_order=excluded.sort_order,created_at_ref=excluded.created_at_ref
    where (current.attempt_id,current.kind_code,current.display_filename,current.thumbnail_filename,current.pixel_width,current.pixel_height,current.sort_order,current.created_at_ref) is distinct from (excluded.attempt_id,excluded.kind_code,excluded.display_filename,excluded.thumbnail_filename,excluded.pixel_width,excluded.pixel_height,excluded.sort_order,excluded.created_at_ref);
  when 'tag' then
   if data->>'key' is distinct from identity then raise exception 'Identity mismatch' using errcode='22023'; end if;
   if exists(select 1 from staygrubby.tags where account_id=owner and tag_key=identity and deleted_at is not null)
   then raise exception 'Deleted identity' using errcode='55000'; end if;
   insert into staygrubby.tags as current(account_id,tag_key,kind_code,value,label)
    values(owner,identity,data->>'kindCode',data->>'value',data->>'label')
    on conflict(account_id,tag_key) do update set kind_code=excluded.kind_code,value=excluded.value,label=excluded.label
    where (current.kind_code,current.value,current.label) is distinct from (excluded.kind_code,excluded.value,excluded.label);
  when 'library' then
   if identity<>'local' or data->>'key' is distinct from 'local' or (data->>'bridgeVersion')::integer is distinct from 1
    or not exists(select 1 from staygrubby.account_libraries where account_id=owner and deleted_at is null
     and global_ranking_id=(data->>'globalRankingID')::uuid)
   then raise exception 'Library identity immutable' using errcode='55000'; end if;
  when 'legacyArchive' then
   if identity<>'items' or jsonb_typeof(data) is distinct from 'array'
    or exists(select 1 from jsonb_array_elements(data) v where jsonb_typeof(v)<>'number')
   then raise exception 'Invalid legacy archive' using errcode='22023'; end if;
   update staygrubby.account_libraries set legacy_item_dates=data where account_id=owner and legacy_item_dates is distinct from data;
  else raise exception 'Unknown entity' using errcode='22023';
  end case;
 end loop;
 -- A complete live graph may not reference any absent or tombstoned parent.
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id and r.role='global' and r.deleted_at is null
    where l.account_id=owner and l.deleted_at is null)
 then raise exception 'Invalid global library' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null and (r.source_id is not null and not exists(select 1 from staygrubby.dish_sources p where p.account_id=owner and p.id=r.source_id and p.dish_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.source_id=r.id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.rankings p where p.account_id=owner and p.id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.dishes p where p.account_id=owner and p.id=r.dish_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.ranked_item_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.first_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null) or not exists(select 1 from staygrubby.ranked_items p where p.account_id=owner and p.id=r.second_item_id and p.ranking_id=r.ranking_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.media r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner and r.deleted_at is null and (not exists(select 1 from staygrubby.cooking_attempts p where p.account_id=owner and p.id=r.attempt_id and p.deleted_at is null) or not exists(select 1 from staygrubby.tags p where p.account_id=owner and p.tag_key=r.tag_key and p.deleted_at is null)))
 then raise exception 'Invalid active relationships' using errcode='55000'; end if;
 if exists(select 1 from staygrubby.ranked_items r join staygrubby.account_libraries l on l.account_id=r.account_id and l.global_ranking_id=r.ranking_id
 where r.account_id=owner and r.deleted_at is null and not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.ranked_item_id=r.id and a.deleted_at is null))
 then raise exception 'Orphan cooking item' using errcode='55000'; end if;
 update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner returning sync_revision into revision;
 result := jsonb_build_object('operationID',operation,'storeID',installation,'accountID',owner,'payloadHash',envelope->>'payloadHash','revision',revision);
 insert into staygrubby.sync_operations(account_id,operation_id,store_id,kind,payload_hash,expected_revision,predecessor_id,accepted_revision,receipt)
  values(owner,operation,installation,envelope->>'kind',envelope->>'payloadHash',expected,predecessor,revision,result);
 return result;
end $$;
create or replace function staygrubby.open_account_library() returns jsonb
language plpgsql volatile security definer set search_path = '' set extra_float_digits=3 as $$
declare
 receipt jsonb; owner uuid; ranking uuid; graph jsonb;
begin
 -- Same authenticated identity/live-session check and per-user lock as provisioning.
 receipt := staygrubby.provision_account(); owner := (receipt->>'account_id')::uuid;
 perform 1 from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Recheck session after snapshot/apply serialization.
 if not exists(select 1 from staygrubby.account_libraries l where l.account_id=owner) then
  if exists(select 1 from staygrubby.rankings r where r.account_id=owner)
   or exists(select 1 from staygrubby.dishes r where r.account_id=owner)
   or exists(select 1 from staygrubby.cooking_attempts r where r.account_id=owner)
   or exists(select 1 from staygrubby.ranked_items r where r.account_id=owner)
   or exists(select 1 from staygrubby.comparisons r where r.account_id=owner)
   or exists(select 1 from staygrubby.dish_sources r where r.account_id=owner)
   or exists(select 1 from staygrubby.tags r where r.account_id=owner)
   or exists(select 1 from staygrubby.media r where r.account_id=owner)
   or exists(select 1 from staygrubby.attempt_tags r where r.account_id=owner)
  then raise exception 'Account library is incomplete; initialization refused' using errcode='55000'; end if;
  ranking := gen_random_uuid();
  insert into staygrubby.rankings(account_id,id,name,created_at_ref,role)
   values(owner,ranking,'My Cooking',extract(epoch from (now()-timestamptz '2001-01-01 00:00:00+00')),'global');
  insert into staygrubby.account_libraries(account_id,library_key,global_ranking_id,bridge_version)
   values(owner,'local',ranking,1);
  update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner;
 end if;
 if not exists(select 1 from staygrubby.account_libraries l join staygrubby.rankings r
    on r.account_id=l.account_id and r.id=l.global_ranking_id
    where l.account_id=owner and l.deleted_at is null and r.deleted_at is null and r.role='global')
 then raise exception 'Account library unavailable' using errcode='55000'; end if;
 receipt := staygrubby.provision_account();
 select jsonb_build_object('formatVersion',1,'accountID',owner,'deletions',coalesce((select jsonb_agg(jsonb_build_object('entity',d.entity,'key',d.key)) from (select 'ranking'::text entity,id::text key from staygrubby.rankings where account_id=owner and deleted_at is not null union all select 'dish'::text entity,id::text key from staygrubby.dishes where account_id=owner and deleted_at is not null union all select 'attempt'::text entity,id::text key from staygrubby.cooking_attempts where account_id=owner and deleted_at is not null union all select 'rankedItem'::text entity,id::text key from staygrubby.ranked_items where account_id=owner and deleted_at is not null union all select 'comparison'::text entity,id::text key from staygrubby.comparisons where account_id=owner and deleted_at is not null union all select 'source'::text entity,id::text key from staygrubby.dish_sources where account_id=owner and deleted_at is not null union all select 'tag'::text entity,tag_key::text key from staygrubby.tags where account_id=owner and deleted_at is not null union all select 'media'::text entity,id::text key from staygrubby.media where account_id=owner and deleted_at is not null) d),'[]'::jsonb),
 'libraries',coalesce((select jsonb_agg(jsonb_build_object('key',r.library_key,'globalRankingID',r.global_ranking_id,'bridgeVersion',r.bridge_version)) from staygrubby.account_libraries r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'rankings',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref)) from staygrubby.rankings r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'dishes',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'defaultCategoryCode',r.default_course_code,'createdAt',r.created_at_ref,'sourceID',r.source_id,'cuisine',r.cuisine,'publicDescription',r.public_description,'privateNotes',r.private_notes)) from staygrubby.dishes r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'rankedItemID',r.ranked_item_id,'cookedAt',r.cooked_at_ref,'versionTitle',r.version_title,'notes',r.notes,'categoryCode',r.course_code,'sequenceNumber',r.sequence_number,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'isLegacyImport',r.is_legacy_import,'dishID',r.dish_id,'tagKeys',coalesce((select jsonb_agg(t.tag_key order by t.tag_key) from staygrubby.attempt_tags t where t.account_id=owner and t.attempt_id=r.id and t.deleted_at is null),'[]'::jsonb))) from staygrubby.cooking_attempts r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'items',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.name,'createdAt',r.created_at_ref,'strength',r.strength,'uncertainty',r.uncertainty,'sessionDiagnosticsData',replace(encode(r.session_diagnostics,'base64'),E'\n',''),'rankingID',r.ranking_id)) from staygrubby.ranked_items r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'comparisons',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'firstItemID',r.first_item_id,'secondItemID',r.second_item_id,'preferredItemID',r.preferred_item_id,'isTie',r.is_tie,'timestamp',r.timestamp_ref,'rankingID',r.ranking_id)) from staygrubby.comparisons r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'tags',coalesce((select jsonb_agg(jsonb_build_object('key',r.tag_key,'kindCode',r.kind_code,'value',r.value,'label',r.label)) from staygrubby.tags r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'media',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'kindCode',r.kind_code,'displayFilename',r.display_filename,'thumbnailFilename',r.thumbnail_filename,'pixelWidth',r.pixel_width,'pixelHeight',r.pixel_height,'sortOrder',r.sort_order,'createdAt',r.created_at_ref,'attemptID',r.attempt_id)) from staygrubby.media r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'typeCode',r.type_code,'createdAt',r.created_at_ref,'updatedAt',r.updated_at_ref,'dishID',r.dish_id,'cookbookTitle',r.cookbook_title,'cookbookAuthors',r.cookbook_authors,'cookbookRecipeName',r.cookbook_recipe_name,'cookbookPage',r.cookbook_page,'restaurantName',r.restaurant_name,'restaurantDishName',r.restaurant_dish_name,'restaurantLocation',r.restaurant_location,'onlineRecipeName',r.online_recipe_name,'onlineWebsite',r.online_website,'onlineURL',r.online_url,'socialCreator',r.social_creator,'socialPlatform',r.social_platform,'socialURL',r.social_url,'socialDishName',r.social_dish_name,'friendName',r.friend_name,'friendNote',r.friend_note,'otherName',r.other_name,'otherDetails',r.other_details)) from staygrubby.dish_sources r where r.account_id=owner and r.deleted_at is null),'[]'::jsonb),
 'legacyItemDates',(select l.legacy_item_dates from staygrubby.account_libraries l where l.account_id=owner)) into graph;
 return jsonb_build_object('account',receipt,'graph',graph);
end $$;

-- Existing media ownership/RLS, immutable manifests and Storage policies remain unchanged.
create index media_active_attempt_order on staygrubby.media(account_id,attempt_id,sort_order,created_at_ref,id) where deleted_at is null;
-- Account serialization in apply_cooking_operation makes this per-cook bound race-safe.
create function staygrubby.enforce_cook_photo_limit() returns trigger
language plpgsql set search_path='' as $$
begin
 if (select count(*) from staygrubby.media m where m.account_id=new.account_id and m.attempt_id=new.attempt_id and m.deleted_at is null)>6
 then raise exception 'Photo limit reached' using errcode='23514'; end if;
 return null;
end $$;
revoke all on function staygrubby.enforce_cook_photo_limit() from public,anon,authenticated,service_role;
create constraint trigger cook_photo_limit after insert or update on staygrubby.media
 deferrable initially deferred for each row execute function staygrubby.enforce_cook_photo_limit();
notify pgrst,'reload schema';
commit;
-- Stage 3 directed pointers through existing Order Up!; no chat, content copy or access grant.
alter table staygrubby.social_notifications drop constraint social_notifications_kind_check;
alter table staygrubby.social_notifications add constraint social_notifications_kind_check
 check(kind in('request','accepted','invited','joined','recreated','like','comment','recipe_shared','post_shared'));

create or replace function staygrubby.social_notice_visible(viewer uuid,notice uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_notifications n where n.id=notice and n.recipient_id=viewer and not staygrubby.social_blocked(viewer,n.actor_id)
 and exists(select 1 from staygrubby.profiles p join staygrubby.accounts a on a.id=p.account_id where p.account_id=n.actor_id and p.social_state='active' and p.deleted_at is null and a.status='active')
 and case n.kind
 when 'request' then exists(select 1 from staygrubby.friendships f where f.low_id=least(viewer,n.actor_id) and f.high_id=greatest(viewer,n.actor_id) and f.state='pending' and f.requester_id=n.actor_id)
 when 'accepted' then staygrubby.shared_friends(viewer,n.actor_id)
 when 'invited' then staygrubby.shared_access(viewer,n.target_id)
 when 'joined' then staygrubby.shared_access(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
 when 'like' then staygrubby.social_can_view(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
  and exists(select 1 from staygrubby.social_likes l where l.post_id=n.target_id and l.account_id=n.actor_id)
 when 'recreated' then staygrubby.social_can_view(viewer,n.target_id) and staygrubby.shared_friends(viewer,n.actor_id)
 when 'comment' then exists(select 1 from staygrubby.social_comments c where c.id=n.target_id and c.deleted_at is null and c.moderation_state='active' and staygrubby.social_can_view(viewer,c.post_id) and staygrubby.social_participant(viewer,c.author_id,c.post_id))
 when 'recipe_shared' then staygrubby.shared_friends(viewer,n.actor_id) and staygrubby.recipe_visible(viewer,n.target_id) and staygrubby.recipe_visible(n.actor_id,n.target_id)
 when 'post_shared' then staygrubby.shared_friends(viewer,n.actor_id) and staygrubby.social_can_view(viewer,n.target_id) and staygrubby.social_can_view(n.actor_id,n.target_id)
 else false end)
$$;
revoke all on function staygrubby.social_notice_visible(uuid,uuid) from public,anon,authenticated;

create function staygrubby.social_send_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); object_id uuid; peer uuid; source_owner uuid;
 content_kind text:=payload->>'targetType'; origin uuid; search text:=lower(btrim(coalesce(payload->>'query','')));
 result jsonb; cursor text; dedupe text; existing staygrubby.social_notifications; pair_key text;
begin
 if octet_length(payload::text)>4096 or content_kind is null or content_kind not in('recipe','post') or length(search)>50 then
  raise exception 'Invalid share request' using errcode='22023'; end if;
 object_id:=(payload->>'targetID')::uuid;
 if object_id is null or not (case content_kind when 'recipe' then staygrubby.recipe_visible(owner,object_id) else staygrubby.social_can_view(owner,object_id) end) then
  raise exception 'Shared content unavailable' using errcode='42501'; end if;
 if action='recipients' then
  select coalesce(jsonb_agg(person order by username),'[]'::jsonb) into result from (
   select p.username,staygrubby.social_person(owner,p.account_id) person from staygrubby.profiles p
   where staygrubby.shared_friends(owner,p.account_id)
   and (payload->>'afterUsername' is null or p.username>payload->>'afterUsername')
   and (search='' or position(search in lower(p.username))>0 or position(search in lower(p.display_name))>0)
   and case content_kind when 'recipe' then staygrubby.recipe_visible(p.account_id,object_id) else staygrubby.social_can_view(p.account_id,object_id) end
   order by p.username limit 51) people;
  if jsonb_array_length(result)>50 then cursor:=result->49->>'username'; result:=result-50; end if;
  return jsonb_build_object('people',result,'nextCursor',cursor);
 elsif action<>'send' then raise exception 'Unknown share action' using errcode='22023'; end if;
 peer:=(payload->>'peerID')::uuid; origin:=(payload->>'originID')::uuid;
 if peer is null or origin is null or peer=owner then raise exception 'Choose a Sous Chef' using errcode='22023'; end if;
 if content_kind='recipe' then select owner_id into source_owner from staygrubby.recipes where id=object_id;
 else select author_id into source_owner from staygrubby.social_posts where id=object_id; end if;
 -- Match existing friendship/block pair locks, in a deterministic order for multi-party authorization.
 for pair_key in select distinct 'staygrubby:pair:'||least(a,b)::text||':'||greatest(a,b)::text
  from unnest(array[owner,peer,source_owner]) a cross join unnest(array[owner,peer,source_owner]) b
  where a is not null and b is not null and a<>b order by 1
 loop perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(pair_key,0)); end loop;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:direct-share:'||owner::text,0));
 perform staygrubby.social_actor();
 if not staygrubby.shared_friends(owner,peer)
 or not (case content_kind when 'recipe' then staygrubby.recipe_visible(owner,object_id) and staygrubby.recipe_visible(peer,object_id)
 else staygrubby.social_can_view(owner,object_id) and staygrubby.social_can_view(peer,object_id) end) then
  raise exception 'Shared content or recipient unavailable' using errcode='42501'; end if;
 dedupe:='direct:'||owner::text||':'||origin::text;
 select * into existing from staygrubby.social_notifications where dedupe_key=dedupe;
 if found then
  if existing.recipient_id<>peer or existing.target_id<>object_id or existing.kind<>(content_kind||'_shared') then
   raise exception 'Share request changed' using errcode='40001'; end if;
  return jsonb_build_object('sent',true);
 end if;
 -- Security burst bound, not a product allowance. Retries do not spend another slot.
 if (select count(*) from staygrubby.social_notifications where actor_id=owner and kind in('recipe_shared','post_shared') and created_at>now()-interval '1 hour')>=100 then
  raise exception 'Sharing cooldown' using errcode='54000'; end if;
 perform staygrubby.social_notice(peer,owner,content_kind||'_shared',object_id,dedupe);
 return jsonb_build_object('sent',true);
end $$;
revoke all on function staygrubby.social_send_api(text,jsonb) from public,anon;
grant execute on function staygrubby.social_send_api(text,jsonb) to authenticated;
create function api.social_send(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_send_api(action,payload) $$;
revoke all on function api.social_send(text,jsonb) from public,anon;
grant execute on function api.social_send(text,jsonb) to authenticated;
-- Explicit owner-private current association, separate from immutable Recipe-used snapshots
-- and preserved legacy Dish-family links. No backfill or cooking/content mutation.
begin;
create table staygrubby.recipe_cook_links (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 attempt_id uuid not null,
 created_at timestamptz not null default now(),
 primary key(account_id,recipe_id),unique(account_id,attempt_id),
 foreign key(account_id,attempt_id) references staygrubby.cooking_attempts(account_id,id) on delete cascade
);
alter table staygrubby.recipe_cook_links enable row level security;
revoke all on staygrubby.recipe_cook_links from public,anon,authenticated;

-- Preserve current card fields and only expose the viewer's own association IDs.
alter function staygrubby.recipe_card(uuid,uuid) rename to recipe_card_before_cook_links;
revoke all on function staygrubby.recipe_card_before_cook_links(uuid,uuid) from public,anon,authenticated;
create function staygrubby.recipe_card(viewer uuid,recipe uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb; chosen uuid; dish uuid;
begin
 result:=staygrubby.recipe_card_before_cook_links(viewer,recipe);
 if result is null then return null; end if;
 select attempt_id into chosen from staygrubby.recipe_cook_links where account_id=viewer and recipe_id=recipe;
 if found then
  select dish_id into dish from staygrubby.cooking_attempts where account_id=viewer and id=chosen and deleted_at is null;
  result:=result||jsonb_build_object('linkedAttemptID',chosen,'linkedDishID',dish);
 end if;
 return result;
end $$;
revoke all on function staygrubby.recipe_card(uuid,uuid) from public,anon,authenticated;

create function staygrubby.recipe_link_cook(action text,payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); rid uuid:=(payload->>'recipeID')::uuid;
 chosen uuid:=(payload->>'attemptID')::uuid; previous uuid; existing_recipe uuid;
begin
 if octet_length(payload::text)>60000 or rid is null then raise exception 'Invalid link' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='link_cook' and not staygrubby.recipe_visible(actor,rid) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 -- Serialize an account's association edits; cooking graph and Recipe content are never changed.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe-cook-link:'||actor::text,0));
 select attempt_id into previous from staygrubby.recipe_cook_links where account_id=actor and recipe_id=rid;
 if previous is distinct from (payload->>'previousAttemptID')::uuid then raise exception 'Link changed; reload' using errcode='40001'; end if;
 if action='unlink_cook' then
  delete from staygrubby.recipe_cook_links where account_id=actor and recipe_id=rid;
 elsif action='link_cook' then
  if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=chosen and deleted_at is null) then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
  select recipe_id into existing_recipe from staygrubby.recipe_cook_links where account_id=actor and attempt_id=chosen;
  if existing_recipe is not null and existing_recipe<>rid then raise exception 'Cook already linked; unlink first' using errcode='40001'; end if;
  insert into staygrubby.recipe_cook_links(account_id,recipe_id,attempt_id) values(actor,rid,chosen)
   on conflict(account_id,recipe_id) do update set attempt_id=excluded.attempt_id;
 else raise exception 'Unknown link action' using errcode='22023'; end if;
 return staygrubby.recipe_card(actor,rid);
end $$;
revoke all on function staygrubby.recipe_link_cook(text,jsonb) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_stage4;
revoke all on function staygrubby.recipe_api_before_stage4(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); rid uuid; result jsonb; legacy boolean:=false; exact_link boolean:=false; used jsonb; used_id uuid; completed staygrubby.recipe_cooks%rowtype;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action in('link_cook','unlink_cook') then return staygrubby.recipe_link_cook(action,payload);
 elsif action='cook' then
  if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=(payload->>'attemptID')::uuid and deleted_at is null) then raise exception 'Cook unavailable' using errcode='42501'; end if;
  select recipe_id into rid from staygrubby.recipe_cook_links where account_id=actor and attempt_id=(payload->>'attemptID')::uuid;
  exact_link:=found;
  select c.recipe_id,jsonb_build_object('id',c.id,'recipeID',c.recipe_id,'snapshot',c.snapshot,'revision',c.recipe_revision)
   into used_id,used from staygrubby.recipe_cooks c where c.account_id=actor and c.attempt_id=(payload->>'attemptID')::uuid and c.completed_at is not null;
  if not exact_link and used is not null then rid:=used_id;
  elsif not exact_link then
   select l.recipe_id into rid from staygrubby.dish_recipes l join staygrubby.cooking_attempts a on a.account_id=actor and a.dish_id=l.dish_id
    where l.account_id=actor and a.id=(payload->>'attemptID')::uuid and a.deleted_at is null;
   legacy:=rid is not null;
  end if;
  return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid),'legacyFamilyLink',legacy,'linkedRecipeID',rid,'exactCookLink',exact_link,'usedRecipe',used);
 elsif action='library_index' then
  -- Keep Recipe UUID pagination/deduplication; metadata is Recipe-owned, never guessed.
  select coalesce(jsonb_agg(card order by id),'[]'::jsonb) into result from (
   select r.id,jsonb_build_object('recipeID',r.id,'dishID',coalesce(a.dish_id,d.id),'linkedAttemptID',l.attempt_id,
    'dishTitle',coalesce(ad.name,d.name,r.content->>'title'),'recipeTitle',r.content->>'title',
    'course',coalesce(r.content->>'course',a.course_code,d.default_course_code),
    'cuisine',coalesce(r.content->>'cuisine',ad.cuisine->>'label',d.cuisine->>'label'),
    'revision',r.revision,'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
    'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
    'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins','source',r.content->>'source',
    'allergens',r.content->'allergens','photoID',r.content->>'photoID',
    'searchText',concat_ws(' ',r.content->>'title',ad.name,d.name,r.content->>'description',r.content->>'cuisine',r.content->>'source',r.content->>'originalCreator',
     (select string_agg(x,' ') from jsonb_array_elements_text(coalesce(r.content->'ingredients','[]')) x))) card
   from staygrubby.recipes r
   left join staygrubby.recipe_cook_links l on l.recipe_id=r.id and l.account_id=actor
   left join staygrubby.cooking_attempts a on a.account_id=actor and a.id=l.attempt_id and a.deleted_at is null
   left join staygrubby.dishes ad on ad.account_id=actor and ad.id=a.dish_id and ad.deleted_at is null
   left join lateral (select dish.* from staygrubby.dish_recipes old join staygrubby.dishes dish on dish.account_id=actor and dish.id=old.dish_id and dish.deleted_at is null
    where old.account_id=actor and old.recipe_id=r.id and l.attempt_id is null order by old.created_at,dish.id limit 1) d on true
   where staygrubby.recipe_visible(actor,r.id) and (r.owner_id=actor or d.id is not null or a.id is not null)
    and (payload->>'beforeID' is null or r.id>(payload->>'beforeID')::uuid)
   order by r.id limit 50) page;
  return jsonb_build_object('entries',result);
 elsif action='complete' then
  result:=staygrubby.recipe_api_before_stage4(action,payload);
  select * into completed from staygrubby.recipe_cooks where account_id=actor and id=(payload->>'originID')::uuid and completed_at is not null;
  if completed.recipe_id is not null and staygrubby.recipe_visible(actor,completed.recipe_id)
   and exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=completed.attempt_id and deleted_at is null) then
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe-cook-link:'||actor::text,0));
   -- A fresh explicit Recipe cook may establish its link, never move an already chosen cook.
   insert into staygrubby.recipe_cook_links(account_id,recipe_id,attempt_id) values(actor,completed.recipe_id,completed.attempt_id) on conflict do nothing;
  end if;
  return result;
 elsif action='save' and payload->>'attemptID' is not null then
  result:=staygrubby.recipe_api_before_stage4(action,payload-'dishID'-'attemptID');
  return staygrubby.recipe_link_cook('link_cook',payload);
 end if;
 return staygrubby.recipe_api_before_stage4(action,payload);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
create or replace function staygrubby.owned_recipe_share_option(payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); attempt uuid:=(payload->>'attemptID')::uuid;
 rid uuid; version integer; content jsonb; historical boolean:=false;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if payload->>'postID' is not null then
  select source_attempt_id into attempt from staygrubby.social_posts where id=(payload->>'postID')::uuid and author_id=actor and deleted_at is null;
 end if;
 if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=attempt and deleted_at is null)
 then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select c.recipe_id,c.recipe_revision into rid,version from staygrubby.recipe_cooks c
 join staygrubby.recipes r on r.id=c.recipe_id and r.owner_id=actor
 where c.account_id=actor and c.attempt_id=attempt and c.completed_at is not null;
 historical:=found;
 if not historical then
  select r.id,r.revision into rid,version from staygrubby.recipe_cook_links l
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor and l.attempt_id=attempt;
 end if;
 if not historical and rid is null then
  select r.id,r.revision into rid,version from staygrubby.dish_recipes l
  join staygrubby.cooking_attempts a on a.account_id=actor and a.dish_id=l.dish_id and a.id=attempt
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor;
 end if;
 if rid is null then return jsonb_build_object('recipe',null); end if;
 select v.content into content from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=version;
 return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)||jsonb_build_object('content',content,'revision',version),'fromCookSnapshot',historical);
end $$;
revoke all on function staygrubby.owned_recipe_share_option(jsonb) from public,anon,authenticated;

notify pgrst,'reload schema';
commit;
-- Bounded profile Recipe summaries. Existing Recipe visibility remains authoritative.
-- No data changes, new tables, grants to raw data or public Recipe catalog.
begin;
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_stage5;
revoke all on function staygrubby.recipe_api_before_stage5(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); owner uuid:=coalesce((payload->>'peerID')::uuid,actor); result jsonb;
begin
 if action<>'profile_index' then return staygrubby.recipe_api_before_stage5(action,payload); end if;
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(card order by id),'[]'::jsonb) into result from (
  select r.id,jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title',
   'dishID',coalesce(a.dish_id,old.dish_id),'linkedAttemptID',l.attempt_id,
   'course',r.content->>'course','cuisine',r.content->>'cuisine','revision',r.revision,
   'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
   'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
   'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins',
   'photoID',r.content->>'photoID','source',r.content->>'source') card
  from staygrubby.recipes r
  left join staygrubby.recipe_cook_links l on actor=owner and l.account_id=actor and l.recipe_id=r.id
  left join staygrubby.cooking_attempts a on a.account_id=actor and a.id=l.attempt_id and a.deleted_at is null
  left join lateral (select x.dish_id from staygrubby.dish_recipes x join staygrubby.dishes d on d.account_id=actor and d.id=x.dish_id and d.deleted_at is null
   where actor=owner and x.account_id=actor and x.recipe_id=r.id and l.attempt_id is null order by x.created_at,x.dish_id limit 1) old on true
  where r.owner_id=owner and staygrubby.recipe_visible(actor,r.id)
   and (payload->>'beforeID' is null or r.id>(payload->>'beforeID')::uuid)
  order by r.id limit 25) page;
 return jsonb_build_object('entries',result);
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Explicit Recipe activity is not a cook, score or public discovery record.
begin;
create table staygrubby.recipe_activity (
 id uuid primary key default gen_random_uuid(),
 recipe_id uuid not null unique references staygrubby.recipes(id) on delete cascade,
 created_at timestamptz not null default now()
);
alter table staygrubby.recipe_activity enable row level security;
revoke all on staygrubby.recipe_activity from public,anon,authenticated;
create index recipe_activity_order on staygrubby.recipe_activity(created_at desc,id desc);
create function staygrubby.record_recipe_activity() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.visibility='friends' and (tg_op='INSERT' or old.visibility is distinct from new.visibility) then
  insert into staygrubby.recipe_activity(recipe_id) values(new.id) on conflict(recipe_id) do nothing;
 end if;
 return new;
end $$;
revoke all on function staygrubby.record_recipe_activity() from public,anon,authenticated;
create trigger record_recipe_activity after insert or update of visibility on staygrubby.recipes
 for each row execute function staygrubby.record_recipe_activity();

-- Creator credit is private historical attribution, separate from immutable Recipe content.
-- No backfill/rewriting of existing snapshots or self-credit.
alter table staygrubby.recipe_cooks add column creator_name text;
create function staygrubby.pin_recipe_creator() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 select case when r.owner_id<>new.account_id then staygrubby.social_person(new.account_id,r.owner_id)->>'displayName' end
 into new.creator_name from staygrubby.recipes r where r.id=new.recipe_id;
 return new;
end $$;
revoke all on function staygrubby.pin_recipe_creator() from public,anon,authenticated;
create trigger pin_recipe_creator before insert on staygrubby.recipe_cooks for each row execute function staygrubby.pin_recipe_creator();

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_closeout;
revoke all on function staygrubby.recipe_api_before_closeout(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); rid uuid:=(payload->>'recipeID')::uuid; result jsonb; credit text;
begin
 if action='save' and payload->>'visibility' is null then
  -- New owner-authored Recipes default to Sous Chefs, never globally Public.
  -- Existing private Recipes retain their current audience; fork remains explicitly private.
  payload:=payload||jsonb_build_object('visibility',coalesce((select r.visibility from staygrubby.recipes r where r.id=rid and r.owner_id=actor),'friends'));
 end if;
 result:=staygrubby.recipe_api_before_closeout(action,payload);
 if action='provenance' then
  select coalesce(jsonb_agg(e.value||jsonb_build_object('creatorName',c.creator_name) order by e.ordinality),'[]'::jsonb)
   into result from jsonb_array_elements(result->'cooks') with ordinality e(value,ordinality)
   left join staygrubby.recipe_cooks c on c.id=(e.value->>'id')::uuid and c.account_id=actor;
  return jsonb_build_object('cooks',result);
 elsif action='cook' and result->>'usedRecipe' is not null then
  select c.creator_name into credit from staygrubby.recipe_cooks c where c.id=(result->'usedRecipe'->>'id')::uuid and c.account_id=actor;
  result:=jsonb_set(result,'{usedRecipe,creatorName}',coalesce(to_jsonb(credit),'null'::jsonb));
 end if;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
 language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;

-- New action preserves old clients' page/profile/post contracts without pretending Recipes are cooks.
alter function staygrubby.social_feed(text,jsonb) rename to social_feed_before_recipe_activity;
revoke all on function staygrubby.social_feed_before_recipe_activity(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if action<>'activity_page' then return staygrubby.social_feed_before_recipe_activity(action,payload); end if;
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=viewer and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from viewer then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select * from (
   select p.id,p.created_at,jsonb_build_object('kind','cook','post',staygrubby.social_post_card(viewer,p.id)) card
   from staygrubby.social_posts p where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_can_view(viewer,p.id)
   union all
   select a.id,a.created_at,jsonb_build_object('kind','recipe_created','recipe',jsonb_build_object(
    'id',a.id,'isAuthor',r.owner_id=viewer,'createdAt',extract(epoch from a.created_at),'author',staygrubby.social_person(viewer,r.owner_id),
    'entry',jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title','revision',r.revision,
      'updatedAt',extract(epoch from r.updated_at),'createdAt',extract(epoch from r.created_at),
      'course',r.content->>'course','cuisine',r.content->>'cuisine','yield',r.content->>'yield',
      'prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes','elapsedMinutes',r.content->'elapsedMinutes',
      'photoID',r.content->>'photoID'))) card
   from staygrubby.recipe_activity a join staygrubby.recipes r on r.id=a.recipe_id
   where r.visibility='friends' and staygrubby.recipe_visible(viewer,r.id) and staygrubby.social_person(viewer,r.owner_id) is not null
    and exists(select 1 from staygrubby.profiles p where p.account_id=r.owner_id and p.social_state='active' and p.deleted_at is null)
  ) visible where payload->>'beforeTime' is null or (created_at,id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid)
  order by created_at desc,id desc limit 25
 ) page;
 return jsonb_build_object('activities',result);
end $$;
revoke all on function staygrubby.social_feed(text,jsonb) from public,anon;
grant execute on function staygrubby.social_feed(text,jsonb) to authenticated;
create or replace function api.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
 language sql volatile security invoker set search_path='' as $$ select staygrubby.social_feed(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Preserve the accepted writer; guard incompatible clients before any mutation.
-- No backfill, table/Storage changes, ranking fit, or evidence rewrite.
begin;
alter function staygrubby.apply_cooking_operation(jsonb) rename to apply_cooking_operation_model_legacy;
revoke all on function staygrubby.apply_cooking_operation_model_legacy(jsonb) from public,anon,authenticated;

create function staygrubby.apply_cooking_operation(envelope jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 owner uuid; payload_bytes bytea; changes jsonb; needs_model boolean;
 marker bytea := convert_to('"rankingAssessments"','UTF8');
begin
 owner := (staygrubby.provision_account()->>'account_id')::uuid;
 perform 1 from staygrubby.accounts where id=owner for update;
 perform staygrubby.provision_account(); -- Revalidate the live session after waiting.
 if (envelope->>'accountID')::uuid is distinct from owner then
  raise exception 'Account mismatch' using errcode='42501'; end if;
 -- Already accepted operations are read-only retries. The original writer checks
 -- their complete operation identity/hash and returns the original receipt.
 if exists(select 1 from staygrubby.sync_operations where account_id=owner and operation_id=(envelope->>'operationID')::uuid) then
  return staygrubby.apply_cooking_operation_model_legacy(envelope); end if;
 payload_bytes := decode(envelope->>'payload','base64');
 if payload_bytes is null or octet_length(payload_bytes)>8388608
  or encode(sha256(payload_bytes),'hex') is distinct from envelope->>'payloadHash' then
  raise exception 'Invalid payload hash or size' using errcode='22023'; end if;
 changes := convert_from(payload_bytes,'UTF8')::jsonb;
 if changes ? 'rankingAssessmentVersion' and changes->'rankingAssessmentVersion' not in ('null'::jsonb,'1'::jsonb) then
  raise exception 'Ranking client update required' using errcode='0A000'; end if;
 if changes->'rankingAssessmentVersion' is distinct from '1'::jsonb then
  -- Conservative byte marker avoids parsing arbitrary historical opaque JSON.
  -- Deleted rows are included so a late old-device write cannot bypass adoption.
  needs_model := exists(select 1 from staygrubby.ranked_items where account_id=owner
                        and position(marker in session_diagnostics)>0);
  if not needs_model then
   select exists(select 1 from jsonb_array_elements(changes->'upserts') r
    where r->'reference'->>'entity'='rankedItem'
      and position(marker in decode(convert_from(decode(r->>'data','base64'),'UTF8')::jsonb->>'sessionDiagnosticsData','base64'))>0)
    into needs_model;
  end if;
  if needs_model then raise exception 'Ranking client update required' using errcode='0A000'; end if;
 end if;
 return staygrubby.apply_cooking_operation_model_legacy(envelope);
end $$;
revoke all on function staygrubby.apply_cooking_operation(jsonb) from public,anon;
grant execute on function staygrubby.apply_cooking_operation(jsonb) to authenticated;
-- Rebind the public invoker wrapper to the guarded writer, not the renamed core.
create or replace function api.apply_cooking_operation(envelope jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.apply_cooking_operation(envelope) $$;
revoke all on function api.apply_cooking_operation(jsonb) from public,anon;
grant execute on function api.apply_cooking_operation(jsonb) to authenticated;
comment on function staygrubby.apply_cooking_operation(jsonb) is 'Requires rankingAssessmentVersion=1 for assessment-aware data; rejects old writers atomically. Original immutable operations remain retryable.';
commit;
-- Reconcile an owner's exact cook and capture only the authorized ranking snapshot.
begin;
alter table staygrubby.social_posts
 add column rank_at_sharing integer,
 add column ranked_count_at_sharing integer,
 add constraint valid_rank_at_sharing check (
  (rank_at_sharing is null and ranked_count_at_sharing is null) or
  (rank_at_sharing is not null and ranked_count_at_sharing is not null and
   score_text is not null and rank_at_sharing between 1 and ranked_count_at_sharing)
 );

alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_rank_snapshot;
revoke all on function staygrubby.social_post_card_before_rank_snapshot(uuid,uuid) from public,anon,authenticated;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_rank_snapshot(viewer,post); p staygrubby.social_posts%rowtype;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 if p.rank_at_sharing is not null then
  card:=card||jsonb_build_object('rankAtSharing',p.rank_at_sharing,'rankedCountAtSharing',p.ranked_count_at_sharing);
 end if;
 return card;
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.social_content(text,jsonb) rename to social_content_before_rank_snapshot;
revoke all on function staygrubby.social_content_before_rank_snapshot(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; cook uuid; pid uuid; existing uuid; result jsonb; position integer; total integer;
begin
 if action not in ('source','cancelDraft','prepare') then return staygrubby.social_content_before_rank_snapshot(action,payload); end if;
 owner:=staygrubby.social_actor();
 if owner is null or octet_length(payload::text)>8192 then raise exception 'Invalid post' using errcode='42501'; end if;
 if action='cancelDraft' then
  pid:=(payload->>'postID')::uuid;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post:'||pid::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
  update staygrubby.social_posts set deleted_at=now()
   where author_id=owner and id=pid and not published and deleted_at is null;
  return jsonb_build_object('posts','[]'::jsonb);
 end if;
 cook:=(payload->>'attemptID')::uuid;
 if action='source' then
  select id into pid from staygrubby.social_posts
   where author_id=owner and source_attempt_id=cook and deleted_at is null and published;
  result:=staygrubby.social_post_card(owner,pid);
  return jsonb_build_object('posts',case when result is null then '[]'::jsonb else jsonb_build_array(result) end);
 end if;

 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post-source:'||owner::text||':'||coalesce(cook::text,''),0));
 select id into existing from staygrubby.social_posts where author_id=owner and source_attempt_id=cook and deleted_at is null;
 result:=staygrubby.social_content_before_rank_snapshot(action,payload);
 pid:=(result->'posts'->0->>'id')::uuid;
 if existing is not null or pid is null then return result; end if;
 if payload->>'omitScore'='true' then
  update staygrubby.social_posts set score_text=null where id=pid and author_id=owner;
 end if;
 -- The delegated prepare holds the account lock and verified expectedRevision.
 -- Require the global list and eligible attempt order to agree before exposing a position.
 with ordered as (
  select i.id,a.id attempt_id,row_number() over(order by round(i.strength::numeric*10000000) desc,i.created_at_ref,i.id) as pos,
   count(*) over() as list_count,count(a.id) over() as eligible_count
  from staygrubby.ranked_items i
  join staygrubby.account_libraries l on l.account_id=i.account_id and l.global_ranking_id=i.ranking_id and l.deleted_at is null
  join staygrubby.rankings r on r.account_id=i.account_id and r.id=i.ranking_id and r.deleted_at is null
  left join (staygrubby.cooking_attempts a join staygrubby.dishes d
    on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null)
    on a.account_id=i.account_id and a.ranked_item_id=i.id and a.deleted_at is null
  where i.account_id=owner and i.deleted_at is null
 )
 select pos,eligible_count into position,total from ordered where attempt_id=cook and list_count=eligible_count;
 if position is not null and payload->'includeRankSnapshot'='true'::jsonb then
  update staygrubby.social_posts set rank_at_sharing=position,ranked_count_at_sharing=total
   where id=pid and author_id=owner and score_text is not null;
 end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;
create or replace function api.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_content(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Edit only the owner's invitations/attribution. The private cooking graph is untouched.
begin;
alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_participant_edit;
revoke all on function staygrubby.social_cooking_before_participant_edit(text,jsonb) from public,anon,authenticated;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; cook uuid; item uuid; eid uuid; peer uuid; metadata jsonb;
 selected uuid[]; desired uuid[]; version_token text; response jsonb;
 search_text text; people jsonb;
begin
 if action not in ('edit_selection','update_selection','eligible_selection') then
  return staygrubby.social_cooking_before_participant_edit(action,payload);
 end if;
 owner:=staygrubby.social_actor();
 if owner is null or octet_length(payload::text)>8192 then raise exception 'Invalid cook selection' using errcode='42501'; end if;
 if action='update_selection' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:shared:'||owner::text,0));
 end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='eligible_selection' then
  search_text:=lower(btrim(coalesce(payload->>'query','')));
  if length(search_text)>50 then raise exception 'Search is too long' using errcode='22023'; end if;
  select coalesce(jsonb_agg(card order by username),'[]'::jsonb) into people from (
   select p.username,staygrubby.social_person(owner,p.account_id) card
   from staygrubby.friendships f join staygrubby.profiles p
    on p.account_id=case when f.low_id=owner then f.high_id else f.low_id end
   where owner in (f.low_id,f.high_id) and f.state='friends'
    and p.username>coalesce(payload->>'afterUsername','')
    and staygrubby.shared_friends(owner,p.account_id)
    and (position(ltrim(search_text,'@') in p.username)>0 or position(search_text in lower(p.display_name))>0)
   order by p.username limit 50
  ) matches where card is not null;
  return jsonb_build_object('people',people,'nextCursor',case when jsonb_array_length(people)=50 then people->49->>'username' end);
 end if;
 cook:=(payload->>'attemptID')::uuid;
 select a.ranked_item_id into item from staygrubby.cooking_attempts a
 where a.account_id=owner and a.id=cook and a.deleted_at is null;
 metadata:=staygrubby.shared_cook_metadata(owner,cook);
 if item is null or metadata is null then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select id into eid from staygrubby.shared_cooks where owner_id=owner and source_attempt_id=cook for update;
 select coalesce(array_agg(s.account_id order by s.account_id) filter (
   where s.state in ('pending','joining','joined') and staygrubby.shared_friends(owner,s.account_id)),array[]::uuid[]),
  encode(sha256(convert_to(coalesce(jsonb_agg(jsonb_build_array(s.account_id,s.state,s.updated_at) order by s.account_id)::text,'[]'),'UTF8')),'hex')
 into selected,version_token from staygrubby.shared_participants s where s.event_id=eid;
 if action='update_selection' then
  if payload->'confirmed' is distinct from 'true'::jsonb
   or jsonb_typeof(payload->'participantIDs') is distinct from 'array'
   or jsonb_array_length(payload->'participantIDs')>8
  then raise exception 'Invalid cook selection' using errcode='22023'; end if;
  select coalesce(array_agg(distinct x::uuid order by x::uuid),array[]::uuid[]) into desired
   from jsonb_array_elements_text(payload->'participantIDs') x;
  if cardinality(desired)<>jsonb_array_length(payload->'participantIDs') or array_position(desired,null) is not null
  then raise exception 'Duplicate or missing Sous Chef' using errcode='22023'; end if;
  -- Identical retries (including lost replies) do not create another invitation or Ticket.
  if desired is distinct from selected then
   if payload->>'selectionToken' is distinct from version_token
   then raise exception 'Sous Chef selection changed' using errcode='40001'; end if;
   for peer in select unnest(desired) loop
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||least(owner,peer)::text||':'||greatest(owner,peer)::text,0));
    if not staygrubby.shared_friends(owner,peer) then raise exception 'Choose current Sous Chefs' using errcode='42501'; end if;
   end loop;
   if eid is null then
    response:=staygrubby.social_cooking_before_participant_edit('create',payload||jsonb_build_object('eventID',item));
    eid:=(response->>'id')::uuid;
   else
    update staygrubby.shared_participants set state='removed',updated_at=clock_timestamp()
     where event_id=eid and account_id=any(selected) and not(account_id=any(desired));
    for peer in select unnest(desired) except select unnest(selected) loop
     insert into staygrubby.shared_participants(event_id,account_id) values(eid,peer)
      on conflict(event_id,account_id) do update set state='pending',updated_at=clock_timestamp();
     perform staygrubby.social_notice(peer,owner,'invited',eid,'invite:'||eid::text||':'||peer::text);
    end loop;
   end if;
   return staygrubby.social_cooking('edit_selection',jsonb_build_object('attemptID',cook));
  end if;
 end if;
 return jsonb_build_object('selectionToken',version_token,'selectedIDs',to_jsonb(selected),'event',staygrubby.shared_event_card(owner,eid));
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create or replace function api.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_cooking(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Finalize the existing reservation in the same transaction as the synced cook.
-- Retire current links when a cook is deleted, independently of its frozen snapshot.
begin;

create function staygrubby.reconcile_recipe_cook() returns trigger
language plpgsql set search_path='' as $$
declare source_recipe uuid;
begin
 if tg_op='UPDATE' then
  delete from staygrubby.recipe_cook_links where account_id=new.account_id and attempt_id=new.id;
  return new;
 end if;
 -- Take the Recipe lock before changing its reservation so source deletion
 -- can finish its FK updates without competing for locks in the reverse order.
 select r.id into source_recipe from staygrubby.recipe_cooks c
 join staygrubby.recipes r on r.id=c.recipe_id
 where c.account_id=new.account_id and c.item_id=new.ranked_item_id and c.completed_at is null
  and staygrubby.recipe_visible(new.account_id,r.id)
 for key share of r;
 update staygrubby.recipe_cooks
 set attempt_id=new.id,completed_at=statement_timestamp()
 where account_id=new.account_id and item_id=new.ranked_item_id and completed_at is null;
 -- A new explicit Recipe-origin cook can fill an empty current link.
 -- Revocation/deletion leaves the private snapshot intact without exposing the source.
 if found and source_recipe is not null then
  insert into staygrubby.recipe_cook_links(account_id,recipe_id,attempt_id)
  values(new.account_id,source_recipe,new.id) on conflict do nothing;
 end if;
 return new;
end $$;
revoke all on function staygrubby.reconcile_recipe_cook() from public,anon,authenticated;

create trigger reconcile_recipe_cook_insert after insert on staygrubby.cooking_attempts
 for each row when (new.deleted_at is null) execute function staygrubby.reconcile_recipe_cook();
create trigger retire_recipe_cook_link after update of deleted_at on staygrubby.cooking_attempts
 for each row when (old.deleted_at is null and new.deleted_at is not null) execute function staygrubby.reconcile_recipe_cook();

-- Repair only provable matches. The original completion time is unknown.
-- Existing complete snapshots, chosen live links, and family links are preserved.
update staygrubby.recipe_cooks c set attempt_id=a.id,completed_at=statement_timestamp()
from staygrubby.cooking_attempts a
where c.completed_at is null and a.account_id=c.account_id
 and a.ranked_item_id=c.item_id and a.deleted_at is null;
delete from staygrubby.recipe_cook_links l using staygrubby.cooking_attempts a
where a.account_id=l.account_id and a.id=l.attempt_id and a.deleted_at is not null;

-- Existing app builds still send the completion RPC. Keep its owner-scoped
-- acknowledgement, but retries may never recreate a removed association.
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_cook_lifecycle;
revoke all on function staygrubby.recipe_api_before_cook_lifecycle(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid;
begin
 if action is distinct from 'complete' then
  return staygrubby.recipe_api_before_cook_lifecycle(action,payload);
 end if;
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 actor:=staygrubby.social_actor();
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then
  raise exception 'Account unavailable' using errcode='42501';
 end if;
 if not exists(select 1 from staygrubby.recipe_cooks where id=(payload->>'originID')::uuid and account_id=actor) then
  raise exception 'Recipe origin unavailable' using errcode='42501';
 end if;
 if not exists(select 1 from staygrubby.recipe_cooks c
  join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id
   and a.ranked_item_id=c.item_id and a.deleted_at is null
  where c.id=(payload->>'originID')::uuid and c.account_id=actor and c.completed_at is not null) then
  raise exception 'Wait for cooking sync' using errcode='40001';
 end if;
 return '{}'::jsonb;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- D1 Unified Dish foundation (FOOD_ARCHITECTURE §3, §5). Additive only.
-- A Dish may relate to several Recipes and may have one chosen Main Recipe.
-- Exact cook use (recipe_cooks) and current cook links stay separate claims;
-- no ranking, evidence, Recipe content or legacy row is rewritten.
begin;

create table staygrubby.dish_recipe_links (
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 dish_id uuid not null,
 recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 is_main boolean not null default false,
 created_at timestamptz not null default now(),
 primary key(account_id,dish_id,recipe_id),
 foreign key(account_id,dish_id) references staygrubby.dishes(account_id,id) on delete cascade
);
create unique index dish_recipe_links_one_main on staygrubby.dish_recipe_links(account_id,dish_id) where is_main;
create index dish_recipe_links_recipe on staygrubby.dish_recipe_links(recipe_id);
alter table staygrubby.dish_recipe_links enable row level security;
revoke all on staygrubby.dish_recipe_links from public,anon,authenticated;

-- Copy each legacy family link once. It is not marked Main: the default rule
-- already prefers the legacy link, so an explicit choice stays the user's.
insert into staygrubby.dish_recipe_links(account_id,dish_id,recipe_id,created_at)
 select account_id,dish_id,recipe_id,created_at from staygrubby.dish_recipes
 on conflict do nothing;

-- One serialized association path. Auto-main: the first Recipe related to a
-- Dish with no other related Recipe becomes its chosen Main.
create function staygrubby.associate_dish_recipe(owner uuid,dish uuid,recipe uuid) returns void
language plpgsql set search_path='' as $$
begin
 if owner is null or dish is null or recipe is null or not staygrubby.recipe_visible(owner,recipe) then return; end if;
 if not exists(select 1 from staygrubby.dishes d where d.account_id=owner and d.id=dish and d.deleted_at is null) then return; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:dish-recipe:'||owner::text||dish::text,0));
 insert into staygrubby.dish_recipe_links(account_id,dish_id,recipe_id,is_main)
 values(owner,dish,recipe,not exists(select 1 from staygrubby.dish_recipe_ids(owner,dish) x where x.recipe_id<>recipe))
 on conflict do nothing;
end $$;

-- Related Recipes of a Dish (§3.1): Dish Recipes and the legacy family link,
-- Recipes exact-linked to its active cooks, and Recipes its cooks used.
create function staygrubby.dish_recipe_ids(owner uuid,dish uuid) returns table(recipe_id uuid)
language sql stable set search_path='' as $$
 select l.recipe_id from staygrubby.dish_recipe_links l where l.account_id=owner and l.dish_id=dish
 union select l.recipe_id from staygrubby.dish_recipes l where l.account_id=owner and l.dish_id=dish
 union select l.recipe_id from staygrubby.recipe_cook_links l
  join staygrubby.cooking_attempts a on a.account_id=l.account_id and a.id=l.attempt_id and a.deleted_at is null
  where l.account_id=owner and a.dish_id=dish
 union select c.recipe_id from staygrubby.recipe_cooks c
  join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
  where c.account_id=owner and a.dish_id=dish and c.completed_at is not null and c.recipe_id is not null
$$;

-- Effective Main (§3.2): the chosen Main, else the legacy family link, else the
-- oldest related Recipe by creation time with UUID tie-break. Never ranking.
create function staygrubby.dish_main_recipe(owner uuid,dish uuid) returns uuid
language sql stable set search_path='' as $$
 select coalesce(
  (select l.recipe_id from staygrubby.dish_recipe_links l where l.account_id=owner and l.dish_id=dish and l.is_main
    and staygrubby.recipe_visible(owner,l.recipe_id)),
  (select l.recipe_id from staygrubby.dish_recipes l where l.account_id=owner and l.dish_id=dish
    and staygrubby.recipe_visible(owner,l.recipe_id)),
  (select r.id from staygrubby.dish_recipe_ids(owner,dish) x join staygrubby.recipes r on r.id=x.recipe_id
    where staygrubby.recipe_visible(owner,r.id) order by r.created_at,r.id limit 1))
$$;
revoke all on function staygrubby.associate_dish_recipe(uuid,uuid,uuid),staygrubby.dish_recipe_ids(uuid,uuid),
 staygrubby.dish_main_recipe(uuid,uuid) from public,anon,authenticated;

-- Legacy writes from existing app builds stay mirrored, so the new relation is
-- the complete Dish-level association. An explicit legacy detach removes it.
create function staygrubby.mirror_legacy_dish_recipe() returns trigger
language plpgsql set search_path='' as $$
begin
 if tg_op='INSERT' then
  perform staygrubby.associate_dish_recipe(new.account_id,new.dish_id,new.recipe_id); return new;
 end if;
 delete from staygrubby.dish_recipe_links where account_id=old.account_id and dish_id=old.dish_id and recipe_id=old.recipe_id;
 return old;
end $$;
create trigger mirror_legacy_dish_recipe after insert or delete on staygrubby.dish_recipes
 for each row execute function staygrubby.mirror_legacy_dish_recipe();

-- Automatic association for explicit provenance (§3.3): an exact cook link
-- and a completed Recipe-origin cook both relate the Recipe to that cook's Dish.
create function staygrubby.associate_cook_recipe() returns trigger
language plpgsql set search_path='' as $$
declare dish uuid;
begin
 select a.dish_id into dish from staygrubby.cooking_attempts a
  where a.account_id=new.account_id and a.id=new.attempt_id and a.deleted_at is null;
 perform staygrubby.associate_dish_recipe(new.account_id,dish,new.recipe_id);
 return new;
end $$;
create trigger associate_linked_cook_recipe after insert on staygrubby.recipe_cook_links
 for each row execute function staygrubby.associate_cook_recipe();
create trigger associate_used_cook_recipe after update of completed_at on staygrubby.recipe_cooks
 for each row when (old.completed_at is null and new.completed_at is not null and new.attempt_id is not null and new.recipe_id is not null)
 execute function staygrubby.associate_cook_recipe();
revoke all on function staygrubby.mirror_legacy_dish_recipe(),staygrubby.associate_cook_recipe() from public,anon,authenticated;

-- Recipe Diet as written (§5): author-selected, optional, never Certification.
alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_dietary;
revoke all on function staygrubby.recipe_content_before_dietary(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_dietary(value); v jsonb:=value->'dietary'; x jsonb; codes text[]:='{}';
begin
 if value ? 'dietary' and v<>'null'::jsonb then
  if jsonb_typeof(v)<>'array' or jsonb_array_length(v)>4 then raise exception 'Invalid diet' using errcode='22023'; end if;
  for x in select item from jsonb_array_elements(v) item loop
   if jsonb_typeof(x)<>'string' or (x#>>'{}') not in('dairyFree','glutenFree','vegan','vegetarian') or (x#>>'{}')=any(codes)
   then raise exception 'Invalid diet' using errcode='22023'; end if;
   codes:=array_append(codes,x#>>'{}');
  end loop;
  if cardinality(codes)>0 then
   clean:=clean||jsonb_build_object('dietary',(select to_jsonb(array_agg(c order by c)) from unnest(codes) c));
  end if;
 end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_dish_recipes;
revoke all on function staygrubby.recipe_api_before_dish_recipes(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; did uuid; rid uuid; chosen uuid; result jsonb;
begin
 if action not in('dish_recipes','link_dish_recipe','unlink_dish_recipe','set_main_recipe') then
  return staygrubby.recipe_api_before_dish_recipes(action,payload);
 end if;
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 actor:=staygrubby.social_actor();
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 did:=(payload->>'dishID')::uuid; rid:=(payload->>'recipeID')::uuid;
 -- Only the actor's own synced Dish; this never writes the cooking graph.
 perform 1 from staygrubby.dishes d where d.account_id=actor and d.id=did and d.deleted_at is null for share;
 if not found then raise exception 'Wait for cooking sync' using errcode='40001'; end if;
 if action<>'dish_recipes' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:dish-recipe:'||actor::text||did::text,0));
 end if;
 if action='link_dish_recipe' then
  if rid is null or not staygrubby.recipe_visible(actor,rid) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  perform staygrubby.associate_dish_recipe(actor,did,rid);
 elsif action='unlink_dish_recipe' then
  -- Removes the Dish-level association only. Cook links and used snapshots
  -- are separate claims and stay; the legacy row goes with an explicit unlink.
  delete from staygrubby.dish_recipe_links where account_id=actor and dish_id=did and recipe_id=rid;
  delete from staygrubby.dish_recipes where account_id=actor and dish_id=did and recipe_id=rid;
 elsif action='set_main_recipe' then
  select l.recipe_id into chosen from staygrubby.dish_recipe_links l where l.account_id=actor and l.dish_id=did and l.is_main;
  -- Compare-and-swap against the chosen Main the client last saw (null = none chosen).
  if chosen is distinct from (payload->>'expectedMainID')::uuid then raise exception 'Main Recipe changed; reload' using errcode='40001'; end if;
  if rid is not null then
   if not staygrubby.recipe_visible(actor,rid) or not exists(select 1 from staygrubby.dish_recipe_ids(actor,did) x where x.recipe_id=rid)
   then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  end if;
  update staygrubby.dish_recipe_links set is_main=false where account_id=actor and dish_id=did and is_main;
  if rid is not null then
   insert into staygrubby.dish_recipe_links(account_id,dish_id,recipe_id,is_main) values(actor,did,rid,true)
   on conflict(account_id,dish_id,recipe_id) do update set is_main=true;
  end if;
 end if;
 select jsonb_build_object('dishID',did,'mainRecipeID',staygrubby.dish_main_recipe(actor,did),
  'chosenMainRecipeID',(select l.recipe_id from staygrubby.dish_recipe_links l where l.account_id=actor and l.dish_id=did and l.is_main),
  'recipes',coalesce(jsonb_agg(jsonb_build_object('recipe',staygrubby.recipe_card(actor,r.id),
   'dishLinked',exists(select 1 from staygrubby.dish_recipe_links l where l.account_id=actor and l.dish_id=did and l.recipe_id=r.id),
   'legacy',exists(select 1 from staygrubby.dish_recipes l where l.account_id=actor and l.dish_id=did and l.recipe_id=r.id),
   'linkedAttemptIDs',(select coalesce(jsonb_agg(l.attempt_id order by l.attempt_id),'[]'::jsonb) from staygrubby.recipe_cook_links l
     join staygrubby.cooking_attempts a on a.account_id=l.account_id and a.id=l.attempt_id and a.deleted_at is null
     where l.account_id=actor and l.recipe_id=r.id and a.dish_id=did),
   'usedByAttemptIDs',(select coalesce(jsonb_agg(distinct c.attempt_id),'[]'::jsonb) from staygrubby.recipe_cooks c
     join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
     where c.account_id=actor and c.recipe_id=r.id and a.dish_id=did and c.completed_at is not null))
   order by r.created_at,r.id),'[]'::jsonb))
 into result
 from staygrubby.dish_recipe_ids(actor,did) x join staygrubby.recipes r on r.id=x.recipe_id
 where staygrubby.recipe_visible(actor,r.id);
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- D2 Unified Dish Detail (FOOD_ARCHITECTURE §6). Read path only: no table,
-- row, ranking or Recipe content changes. Food Bible cards name one Dish per
-- Recipe: the Dish whose Main Recipe it is, else the Dish of its exact-linked
-- cook, else the first related Dish by name. `cooked` says whether that Dish
-- has an active cook, so Recipe-only Dishes read as not cooked yet.
begin;

create function staygrubby.recipe_primary_dish(owner uuid,recipe uuid) returns uuid
language sql stable set search_path='' as $$
 select coalesce(
  (select d.id from staygrubby.dish_recipe_links l
    join staygrubby.dishes d on d.account_id=owner and d.id=l.dish_id and d.deleted_at is null
    where l.account_id=owner and l.recipe_id=recipe and staygrubby.dish_main_recipe(owner,d.id)=recipe
    order by d.name,d.id limit 1),
  (select d.id from staygrubby.recipe_cook_links l
    join staygrubby.cooking_attempts a on a.account_id=l.account_id and a.id=l.attempt_id and a.deleted_at is null
    join staygrubby.dishes d on d.account_id=owner and d.id=a.dish_id and d.deleted_at is null
    where l.account_id=owner and l.recipe_id=recipe limit 1),
  (select d.id from staygrubby.dish_recipe_links l
    join staygrubby.dishes d on d.account_id=owner and d.id=l.dish_id and d.deleted_at is null
    where l.account_id=owner and l.recipe_id=recipe order by d.name,d.id limit 1),
  (select d.id from staygrubby.dish_recipes l
    join staygrubby.dishes d on d.account_id=owner and d.id=l.dish_id and d.deleted_at is null
    where l.account_id=owner and l.recipe_id=recipe order by d.name,d.id limit 1))
$$;
revoke all on function staygrubby.recipe_primary_dish(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_food_bible_dishes;
revoke all on function staygrubby.recipe_api_before_food_bible_dishes(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb;
begin
 result:=staygrubby.recipe_api_before_food_bible_dishes(action,payload);
 if action is distinct from 'library_index' or jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 -- The predecessor already authenticated the active actor for this call.
 actor:=staygrubby.social_actor();
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(
   e||jsonb_build_object(
    'dishID',coalesce(p.dish_id::text,e->>'dishID'),
    'dishTitle',coalesce(d.name,e->>'dishTitle'),
    'cooked',(e->>'linkedAttemptID') is not null or exists(
      select 1 from staygrubby.cooking_attempts a
      join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
      where a.account_id=actor and a.dish_id=coalesce(p.dish_id,(e->>'dishID')::uuid) and a.deleted_at is null))
   order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join lateral (select staygrubby.recipe_primary_dish(actor,(t.e->>'recipeID')::uuid) dish_id) p on true
 left join staygrubby.dishes d on d.account_id=actor and d.id=p.dish_id and d.deleted_at is null;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Dish identity for Recipes (FOOD_ARCHITECTURE §2–§3, November 8 owner decision).
-- Dish and Recipe are two views of one Dish. A Recipe's `dish_id` is the Dish
-- identity it belongs to; each Dish has at most one owned Recipe. The Dish row
-- itself is client-synced and may arrive after the Recipe (or not yet exist for
-- a Recipe that was never cooked), so `dish_id` is an owner-scoped identity, not
-- a foreign key. Exact cook provenance (`recipe_cooks`) is unchanged. Additive:
-- no ranking, evidence, Recipe content or relationship rows are rewritten.
begin;

alter table staygrubby.recipes add column dish_id uuid;
-- Recipe History archives content revisions. Assigning a Dish identity is not a
-- revision, so the archive fires only when revision or content change (every
-- existing write path changes the revision with its content).
drop trigger archive_recipe_revision on staygrubby.recipes;
create trigger archive_recipe_revision after insert or update of revision,content on staygrubby.recipes
 for each row execute function staygrubby.archive_recipe_revision();
create unique index recipes_owner_dish on staygrubby.recipes(owner_id,dish_id) where dish_id is not null;

-- Backfill from the D2 resolution (Main-Recipe Dish, exact-linked cook's Dish,
-- related Dish, legacy family link). If two Recipes resolve to one Dish, the
-- Dish's Main keeps it and the others stay unassigned (a later cook claims one).
with ranked as (
 select r.id,x.dish,row_number() over (partition by r.owner_id,x.dish
   order by (staygrubby.dish_main_recipe(r.owner_id,x.dish)=r.id) desc,r.created_at,r.id) n
 from staygrubby.recipes r
 cross join lateral (select staygrubby.recipe_primary_dish(r.owner_id,r.id) dish) x
 where x.dish is not null)
update staygrubby.recipes r set dish_id=ranked.dish from ranked where ranked.id=r.id and ranked.n=1;

-- True when the owner's Dish identity can hold this Recipe: no other owned
-- Recipe claims it, and it is not a Dish the owner already removed.
create function staygrubby.recipe_dish_available(owner uuid,dish uuid,recipe uuid) returns boolean
language sql stable set search_path='' as $$
 select dish is not null
  and not exists(select 1 from staygrubby.recipes r where r.owner_id=owner and r.dish_id=dish and r.id<>recipe)
  and not exists(select 1 from staygrubby.dishes d where d.account_id=owner and d.id=dish and d.deleted_at is not null)
$$;
-- The Recipe's Dish when that Dish is not removed (the row may not have synced yet).
create function staygrubby.recipe_live_dish(owner uuid,recipe uuid) returns uuid
language sql stable set search_path='' as $$
 select r.dish_id from staygrubby.recipes r
 where r.id=recipe and r.owner_id=owner and r.dish_id is not null
  and not exists(select 1 from staygrubby.dishes d where d.account_id=owner and d.id=r.dish_id and d.deleted_at is not null)
$$;
revoke all on function staygrubby.recipe_dish_available(uuid,uuid,uuid),staygrubby.recipe_live_dish(uuid,uuid) from public,anon,authenticated;

-- A completed cook of an owned Recipe gives a Recipe without a live Dish its Dish.
create function staygrubby.claim_recipe_dish_from_cook() returns trigger
language plpgsql set search_path='' as $$
declare dish uuid;
begin
 select a.dish_id into dish from staygrubby.cooking_attempts a
  where a.account_id=new.account_id and a.id=new.attempt_id and a.deleted_at is null;
 if dish is null then return new; end if;
 update staygrubby.recipes r set dish_id=dish
 where r.id=new.recipe_id and r.owner_id=new.account_id
  and staygrubby.recipe_live_dish(r.owner_id,r.id) is null
  and staygrubby.recipe_dish_available(r.owner_id,dish,r.id);
 return new;
end $$;
revoke all on function staygrubby.claim_recipe_dish_from_cook() from public,anon,authenticated;
create trigger claim_recipe_dish_from_cook after update of completed_at on staygrubby.recipe_cooks
 for each row when (old.completed_at is null and new.completed_at is not null and new.attempt_id is not null and new.recipe_id is not null)
 execute function staygrubby.claim_recipe_dish_from_cook();

-- Recipe cards carry the viewer's own Dish identity only (never another account's).
alter function staygrubby.recipe_card(uuid,uuid) rename to recipe_card_before_dish_identity;
revoke all on function staygrubby.recipe_card_before_dish_identity(uuid,uuid) from public,anon,authenticated;
create function staygrubby.recipe_card(viewer uuid,recipe uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb:=staygrubby.recipe_card_before_dish_identity(viewer,recipe);
begin
 if result is null then return null; end if;
 return result||jsonb_build_object('dishID',staygrubby.recipe_live_dish(viewer,recipe));
end $$;
revoke all on function staygrubby.recipe_card(uuid,uuid) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_dish_identity;
revoke all on function staygrubby.recipe_api_before_dish_identity(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb; rid uuid:=(payload->>'recipeID')::uuid; claim uuid:=(payload->>'recipeDishID')::uuid; did uuid:=(payload->>'dishID')::uuid;
begin
 if action not in('save','set_dish','dish','library_index') then
  return staygrubby.recipe_api_before_dish_identity(action,payload);
 end if;
 if action in('save','set_dish','dish') then
  if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
  actor:=staygrubby.social_actor();
  perform 1 from staygrubby.accounts where id=actor and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 end if;
 if action='dish' then
  -- The Dish's own Recipe first; older family links remain a fallback.
  select r.id into rid from staygrubby.recipes r where r.owner_id=actor and r.dish_id=did and did is not null;
  if found then return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)); end if;
  return staygrubby.recipe_api_before_dish_identity(action,payload);
 end if;
 if action='set_dish' or (action='save' and claim is not null) then
  if claim is null or rid is null then raise exception 'Invalid request' using errcode='22023'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:dish-recipe:'||actor::text||claim::text,0));
  if action='set_dish' and not exists(select 1 from staygrubby.recipes where id=rid and owner_id=actor) then
   raise exception 'Recipe unavailable' using errcode='42501';
  end if;
  if not staygrubby.recipe_dish_available(actor,claim,rid) then raise exception 'This Dish already has a Recipe' using errcode='40001'; end if;
 end if;
 if action='set_dish' then
  update staygrubby.recipes set dish_id=claim where id=rid and owner_id=actor;
  return staygrubby.recipe_card(actor,rid);
 end if;
 result:=staygrubby.recipe_api_before_dish_identity(action,payload);
 if action='save' then
  -- A new Recipe takes its Dish identity at creation; an existing one only
  -- fills a missing or removed Dish, never moves away from a live one.
  if claim is not null then
   update staygrubby.recipes r set dish_id=claim
   where r.id=rid and r.owner_id=actor and staygrubby.recipe_live_dish(actor,r.id) is null;
  end if;
  if jsonb_typeof(result)='object' and result ? 'id' then
   result:=result||jsonb_build_object('dishID',staygrubby.recipe_live_dish(actor,(result->>'id')::uuid));
  end if;
  return result;
 end if;
 -- library_index: owned Recipes are their Dish; `cooked` follows that Dish.
 actor:=staygrubby.social_actor();
 if jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(
   case when r.id is null then e
   else e||jsonb_build_object(
    'dishID',live.dish,
    'dishTitle',coalesce(d.name,e->>'recipeTitle'),
    'cooked',live.dish is not null and exists(
      select 1 from staygrubby.cooking_attempts a
      join staygrubby.ranked_items i on i.account_id=a.account_id and i.id=a.ranked_item_id and i.deleted_at is null
      where a.account_id=actor and a.dish_id=live.dish and a.deleted_at is null)) end
   order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join staygrubby.recipes r on r.id=(t.e->>'recipeID')::uuid and r.owner_id=actor
 left join lateral (select staygrubby.recipe_live_dish(actor,r.id) dish) live on true
 left join staygrubby.dishes d on d.account_id=actor and d.id=live.dish and d.deleted_at is null;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Feature flag foundation (FOOD_ARCHITECTURE §10; STAYGRUBBY_ARCHITECTURE "Feature flags").
-- Global enable/disable now; `audience` reserves internal/beta cohorts for later
-- (a future membership table resolves them; today only 'everyone' can be on).
-- Flags are server-managed (SQL/dashboard by the owner), never client-writable,
-- and default to off. A flag never authorizes shipping an unfinished feature.
begin;

create table staygrubby.feature_flags (
 key text primary key check (key ~ '^[a-z][a-z0-9_]{1,62}$'),
 enabled boolean not null default false,
 audience text not null default 'everyone' check (audience in ('everyone','internal','beta')),
 description text not null default '' check (length(description)<=500),
 updated_at timestamptz not null default now()
);
alter table staygrubby.feature_flags enable row level security;
revoke all on staygrubby.feature_flags from public,anon,authenticated;

-- The flags on for this account. Cohort audiences resolve to off until a reviewed
-- membership model exists; adding one changes only this function.
create function staygrubby.feature_flag_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor();
begin
 if action is distinct from 'get' or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024 then
  raise exception 'Invalid request' using errcode='22023';
 end if;
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501';
 end if;
 return jsonb_build_object('enabled',coalesce((select jsonb_agg(f.key order by f.key) from staygrubby.feature_flags f
  where f.enabled and f.audience='everyone'),'[]'::jsonb));
end $$;
revoke all on function staygrubby.feature_flag_api(text,jsonb) from public,anon;
grant execute on function staygrubby.feature_flag_api(text,jsonb) to authenticated;
create function api.feature_flags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$ select staygrubby.feature_flag_api(action,payload) $$;
revoke all on function api.feature_flags(text,jsonb) from public,anon;
grant execute on function api.feature_flags(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Stage F (FOOD_ARCHITECTURE §5, §6.1): Food Bible filters Recipes by Diet as written.
-- Read path only: `library_index` entries gain the Recipe's own `dietary` codes (already
-- part of Recipe content visible to the viewer). No rows, ranking or content change.
begin;
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_diet_index;
revoke all on function staygrubby.recipe_api_before_diet_index(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb;
begin
 result:=staygrubby.recipe_api_before_diet_index(action,payload);
 if action is distinct from 'library_index' or jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 actor:=staygrubby.social_actor();
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(
   case when r.id is not null and jsonb_typeof(r.content->'dietary')='array'
    then t.e||jsonb_build_object('dietary',r.content->'dietary') else t.e end order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join staygrubby.recipes r on r.id=(t.e->>'recipeID')::uuid and staygrubby.recipe_visible(actor,r.id);
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
set transaction read write;
-- P0 incident, November 11 2026. PostgREST runs every RPC inside a transaction that it
-- retries automatically, without limit, when PostgreSQL reports SQLSTATE 40001
-- (serialization_failure). StayGrubby functions used 40001 for deterministic business
-- conflicts ("Link changed; reload", "Media not accepted", "Wait for cooking sync", ...),
-- so one such request never returned: PostgREST re-ran it hundreds of times a second
-- forever, pinning a pooled connection, holding account locks, writing ~7 GB/day of WAL,
-- and eventually pushing the project's disk to 95% (read-only mode).
--
-- Deterministic conflicts now use PT409: PostgREST returns HTTP 409 with code PT409 once
-- and never retries it. Function bodies, owners, SECURITY DEFINER, search_path and grants
-- are otherwise unchanged (CREATE OR REPLACE of each function's own definition).
-- A guard fails the migration if any StayGrubby function still raises a retryable class-40 code.
do $$
declare f record;
begin
 for f in
  select p.oid from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname in ('staygrubby','api') and p.prokind='f' and p.prosrc like '%errcode=''40001''%'
 loop
  execute replace(pg_catalog.pg_get_functiondef(f.oid), 'errcode=''40001''', 'errcode=''PT409''');
 end loop;
 if exists(
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname in ('staygrubby','api','development')
   and (p.prosrc ~* 'errcode\s*=\s*''40(001|P01)''' or p.prosrc ~* 'using\s+errcode\s*=\s*''(serialization_failure|deadlock_detected)'''))
 then raise exception 'A StayGrubby function still raises a PostgREST-retried SQLSTATE'; end if;
end $$;
-- Cooking photo manifests survive ordinary media tombstones. Remove them only
-- during verified account erasure, after the Storage API has removed the bytes.
begin;

create or replace function staygrubby.erase_account_data(target_auth_user uuid) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare job staygrubby.account_deletion_jobs%rowtype; account_status text;
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:delete:' || target_auth_user::text,0));
 select * into job from staygrubby.account_deletion_jobs where auth_user_id=target_auth_user for update;
 if not found then raise exception 'Deletion job unavailable' using errcode='55000'; end if;
 if job.state='account_erased' then return jsonb_build_object('accountID',job.account_id,'state',job.state); end if;
 if job.state<>'storage_cleared' then raise exception 'Storage cleanup required' using errcode='55000'; end if;

 select status into account_status from staygrubby.accounts where id=job.account_id for update;
 if found and account_status<>'deleting' then
  raise exception 'Account deletion refused' using errcode='55000';
 end if;
 if exists(select 1 from storage.objects where bucket_id in ('cooking-photos','social-photos','profile-photos','recipe-photos')
           and (name=job.account_id::text or name like job.account_id::text || '/%'))
 then raise exception 'Storage cleanup incomplete' using errcode='55000'; end if;

 -- Keep the immediate composite FK. Clearing manifests and cascading the
 -- account graph must commit together with the Auth-cleanup checkpoint.
 delete from staygrubby.media_backups where account_id=job.account_id;
 delete from staygrubby.accounts where id=job.account_id;
 update staygrubby.account_deletion_jobs set state='account_erased',updated_at=clock_timestamp()
  where auth_user_id=target_auth_user returning * into job;
 return jsonb_build_object('accountID',job.account_id,'state',job.state);
end $$;

notify pgrst,'reload schema';
commit;
-- Private, operational capacity telemetry. One rolling row (no user identifiers).
-- Cron's own completed run metadata expires after seven days in batches of 192.
-- Product tables, sync receipts, tombstones and Storage objects have no new retention.
begin;

create schema operations;
revoke all on schema operations from public, anon, authenticated, service_role;

create table operations.capacity_state (
 singleton boolean primary key default true check (singleton),
 sampled_at timestamptz not null,
 stats_epoch timestamptz not null,
 metrics jsonb not null,
 signals jsonb not null,
 last_alert_at timestamptz
);
alter table operations.capacity_state enable row level security;
revoke all on table operations.capacity_state from public, anon, authenticated, service_role;

create function operations.capacity_signals(sample jsonb) returns jsonb
language sql immutable set search_path='' as $$
 select coalesce(jsonb_object_agg(metric,
   case when actual >= critical then 'critical' when actual >= incident then 'incident' else 'warning' end), '{}'::jsonb)
 from (values
  ('database_bytes', 262144000::bigint, null::bigint, 419430400::bigint),
  ('wal_bytes', 314572800, null, 629145600),
  -- A conservative floor for a 2 GB disk. System overhead is not visible to PostgreSQL.
  ('visible_disk_bytes', 1200000000, 1400000000, 1600000000),
  ('storage_bytes', 700000000, null, 900000000),
  ('storage_unknown_sizes', 1, null, null),
  ('app_rows_per_minute', 1000, null, 5000),
  ('wal_generated_bytes_per_minute', 33554432, null, 134217728),
  ('excess_rollbacks_per_minute', 60, null, 300),
  ('long_or_idle_api_transactions', 1, null, 3)
 ) as thresholds(metric, warning, incident, critical)
 cross join lateral (select (sample->>metric)::numeric as actual) as measured
 where actual >= warning
$$;
revoke all on function operations.capacity_signals(jsonb) from public, anon, authenticated, service_role;

create function operations.sample_capacity() returns jsonb
language plpgsql volatile set search_path='' as $$
declare
 previous operations.capacity_state%rowtype;
 measured_at timestamptz := clock_timestamp();
 epoch timestamptz;
 metrics jsonb;
 signals jsonb;
 alert_at timestamptz;
 minutes numeric;
 commits bigint;
 rollbacks bigint;
 app_rows numeric;
 wal_generated numeric;
begin
 if not pg_try_advisory_xact_lock(hashtextextended('staygrubby-capacity-monitor', 0)) then
  return null;
 end if;

 select * into previous from operations.capacity_state;
 with db as (
  select (select sum(pg_database_size(oid)) from pg_database) bytes,
   greatest(stats_reset, pg_postmaster_start_time()) epoch, xact_commit, xact_rollback
  from pg_stat_database where datname = current_database()
 ), wal as (
  select coalesce(sum(size),0) bytes, (select wal_bytes from pg_stat_wal) generated from pg_ls_waldir()
 ), app as (
  select coalesce(sum(pg_total_relation_size(relid)),0) bytes,
   coalesce(sum(n_tup_ins::numeric + n_tup_upd + n_tup_del),0) row_changes
  from pg_stat_user_tables where schemaname = 'staygrubby'
 ), buckets as (
  select bucket_id, count(*) objects, coalesce(sum(size_bytes),0) bytes,
   count(*) filter (where size_bytes is null) unknown_sizes
  from (
   select bucket_id, case when metadata->>'size' ~ '^[0-9]{1,18}$' then (metadata->>'size')::bigint end size_bytes
   from storage.objects
  ) objects
  group by bucket_id
 ), storage_totals as (
  select coalesce(sum(objects),0) objects, coalesce(sum(bytes),0) bytes,
   coalesce(sum(unknown_sizes),0) unknown_sizes,
   coalesce(jsonb_object_agg(bucket_id,jsonb_build_object('objects',objects,'bytes',bytes,'unknown_sizes',unknown_sizes)),
    '{}'::jsonb) by_bucket
  from buckets
 ), logs as (
  select coalesce(sum(size),0) bytes from pg_ls_logdir()
 )
 select db.epoch, jsonb_build_object(
  'database_bytes', db.bytes, 'wal_bytes', wal.bytes, 'postgres_log_bytes', logs.bytes,
  'visible_disk_bytes', db.bytes + wal.bytes + logs.bytes,
  'app_relation_bytes', app.bytes, 'app_row_changes', app.row_changes,
  'storage_bytes', s.bytes, 'storage_objects', s.objects, 'storage_unknown_sizes', s.unknown_sizes,
  'storage_by_bucket', s.by_bucket, 'commits', db.xact_commit, 'rollbacks', db.xact_rollback,
  'wal_generated_bytes', wal.generated,
  'long_or_idle_api_transactions', (
   select count(*) from pg_stat_activity where usename = 'authenticator' and (
    (state = 'active' and measured_at - xact_start > interval '30 seconds')
    or (state like 'idle in transaction%' and measured_at - state_change > interval '30 seconds'))
  )
 ) into epoch, metrics
 from db cross join wal cross join app cross join storage_totals s cross join logs;

 minutes := extract(epoch from measured_at - previous.sampled_at) / 60;
 if epoch = previous.stats_epoch and minutes between 1 and 30 then
  commits := (metrics->>'commits')::bigint - (previous.metrics->>'commits')::bigint;
  rollbacks := (metrics->>'rollbacks')::bigint - (previous.metrics->>'rollbacks')::bigint;
  app_rows := (metrics->>'app_row_changes')::numeric - (previous.metrics->>'app_row_changes')::numeric;
  wal_generated := (metrics->>'wal_generated_bytes')::numeric - (previous.metrics->>'wal_generated_bytes')::numeric;
  metrics := metrics || jsonb_build_object(
   'app_rows_per_minute', case when app_rows >= 0 then round(app_rows / minutes, 2) end,
   'wal_generated_bytes_per_minute', case when wal_generated >= 0 then round(wal_generated / minutes, 2) end,
   'excess_rollbacks_per_minute', case when commits >= 0 and rollbacks >= 0 then round(greatest(0, rollbacks - commits) / minutes, 2) end,
   'app_relation_growth_bytes', (metrics->>'app_relation_bytes')::bigint - (previous.metrics->>'app_relation_bytes')::bigint,
   'storage_growth_bytes', (metrics->>'storage_bytes')::bigint - (previous.metrics->>'storage_bytes')::bigint
  );
 end if;

 signals := operations.capacity_signals(metrics);
 alert_at := previous.last_alert_at;
 if previous.sampled_at is null or signals <> previous.signals
   or (signals <> '{}'::jsonb and (alert_at is null or measured_at - alert_at >= interval '6 hours')) then
  raise log 'staygrubby_capacity signals=% previous=% database_bytes=% wal_bytes=% storage_bytes=%',
   signals, previous.signals, metrics->>'database_bytes', metrics->>'wal_bytes', metrics->>'storage_bytes';
  alert_at := measured_at;
 end if;
 insert into operations.capacity_state(singleton,sampled_at,stats_epoch,metrics,signals,last_alert_at)
 values(true, measured_at, epoch, metrics, signals, alert_at)
 on conflict (singleton) do update set sampled_at=excluded.sampled_at, stats_epoch=excluded.stats_epoch,
  metrics=excluded.metrics, signals=excluded.signals, last_alert_at=excluded.last_alert_at;

 -- pg_cron owns this table. Prune only this job's old, finished diagnostic rows.
 if to_regclass('cron.job_run_details') is not null then
  delete from cron.job_run_details where runid in (
   select run.runid from cron.job_run_details run join cron.job job using (jobid)
   where job.jobname = 'staygrubby-capacity' and job.username = current_user
    and run.end_time < measured_at - interval '7 days' order by run.runid limit 192
  );
 end if;
 return signals;
end $$;
revoke all on function operations.sample_capacity() from public, anon, authenticated, service_role;

-- Supabase supplies pg_cron. Disposable runtimes without the extension can replay the schema.
do $$
begin
 if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
  create extension if not exists pg_cron with schema pg_catalog;
  perform cron.schedule('staygrubby-capacity', '*/5 * * * *',
   'set statement_timeout = ''12s''; set lock_timeout = ''2s''; select operations.sample_capacity()');
 end if;
end $$;

commit;
-- Keep RPC signatures, validations, permissions and response shapes. Avoid writing
-- an identical read flag or manifest flag when an acknowledged request is replayed.
begin;
create or replace function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null) card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;

create or replace function staygrubby.media_backup(action text,manifest jsonb default null) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; mid uuid; stored_media staygrubby.media%rowtype; stored_backup staygrubby.media_backups%rowtype; result jsonb;
begin
 owner := staygrubby.media_owner();
 if owner is null then raise exception 'Authenticated account required' using errcode='42501'; end if;
 if action='list' then perform 1 from staygrubby.accounts where id=owner for share;
 else perform 1 from staygrubby.accounts where id=owner for update; end if;
 if staygrubby.media_owner() is distinct from owner then raise exception 'Session unavailable' using errcode='42501'; end if;
 if action is null or action not in ('list','register','complete','cleaned') then raise exception 'Invalid action' using errcode='22023'; end if;
 if action<>'list' then
  if (manifest->>'accountID')::uuid is distinct from owner then raise exception 'Account mismatch' using errcode='42501'; end if;
  mid := (manifest->>'mediaID')::uuid;
  select * into stored_media from staygrubby.media where account_id=owner and id=mid;
  if not found then raise exception 'Media not accepted' using errcode='PT409'; end if;
  if action in ('register','complete') and (stored_media.deleted_at is not null or not exists(
    select 1 from staygrubby.cooking_attempts a join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id
    where a.account_id=owner and a.id=stored_media.attempt_id and a.deleted_at is null and d.deleted_at is null))
  then raise exception 'Media retired' using errcode='PT409'; end if;
  if action='register' then
   if manifest->>'displayHash' !~ '^[0-9a-f]{64}$' or manifest->>'thumbnailHash' !~ '^[0-9a-f]{64}$'
    or (manifest->>'displayBytes')::integer not between 1 and 2097152
    or (manifest->>'thumbnailBytes')::integer not between 1 and 2097152
   then raise exception 'Invalid integrity manifest' using errcode='22023'; end if;
   insert into staygrubby.media_backups(account_id,media_id,display_hash,thumbnail_hash,display_bytes,thumbnail_bytes,display_key,thumbnail_key)
   values(owner,mid,manifest->>'displayHash',manifest->>'thumbnailHash',(manifest->>'displayBytes')::integer,(manifest->>'thumbnailBytes')::integer,
    owner::text || '/' || mid::text || '/display-' || (manifest->>'displayHash') || '.jpg',
    owner::text || '/' || mid::text || '/thumbnail-' || (manifest->>'thumbnailHash') || '.jpg')
   on conflict(account_id,media_id) do nothing;
  end if;
  select * into stored_backup from staygrubby.media_backups where account_id=owner and media_id=mid;
  if not found then raise exception 'Manifest missing' using errcode='55000'; end if;
  if (stored_backup.display_hash,stored_backup.thumbnail_hash,stored_backup.display_bytes,stored_backup.thumbnail_bytes) is distinct from
   (manifest->>'displayHash',manifest->>'thumbnailHash',(manifest->>'displayBytes')::integer,(manifest->>'thumbnailBytes')::integer)
  then raise exception 'Immutable manifest mismatch' using errcode='23505'; end if;
  if action='complete' then
   if not exists(select 1 from storage.objects where bucket_id='cooking-photos' and name=stored_backup.display_key
     and (metadata->>'size')::bigint=stored_backup.display_bytes and metadata->>'mimetype'='image/jpeg')
    or not exists(select 1 from storage.objects where bucket_id='cooking-photos' and name=stored_backup.thumbnail_key
     and (metadata->>'size')::bigint=stored_backup.thumbnail_bytes and metadata->>'mimetype'='image/jpeg')
   then raise exception 'Bytes not backed up' using errcode='55000'; end if;
   update staygrubby.media_backups set ready=true where account_id=owner and media_id=mid and not ready;
  elsif action='cleaned' then
   if stored_media.deleted_at is null then raise exception 'Active media cannot be cleaned' using errcode='PT409'; end if;
   if exists(select 1 from storage.objects where bucket_id='cooking-photos' and name in (stored_backup.display_key,stored_backup.thumbnail_key))
   then raise exception 'Storage cleanup pending' using errcode='55000'; end if;
   update staygrubby.media_backups set cleaned=true where account_id=owner and media_id=mid and not cleaned;
  end if;
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('accountID',b.account_id,'mediaID',b.media_id,
  'displayHash',b.display_hash,'thumbnailHash',b.thumbnail_hash,'displayBytes',b.display_bytes,'thumbnailBytes',b.thumbnail_bytes,
  'displayKey',b.display_key,'thumbnailKey',b.thumbnail_key,'state',
  case when m.deleted_at is not null then 'deleted' when b.ready
   and exists(select 1 from storage.objects o where o.bucket_id='cooking-photos' and o.name=b.display_key and (o.metadata->>'size')::bigint=b.display_bytes and o.metadata->>'mimetype'='image/jpeg')
   and exists(select 1 from storage.objects o where o.bucket_id='cooking-photos' and o.name=b.thumbnail_key and (o.metadata->>'size')::bigint=b.thumbnail_bytes and o.metadata->>'mimetype'='image/jpeg')
   then 'ready' else 'pending' end) order by b.media_id),'[]'::jsonb)
 into result from staygrubby.media_backups b join staygrubby.media m on m.account_id=b.account_id and m.id=b.media_id
 where b.account_id=owner and not b.cleaned and (action='list' or b.media_id=mid);
 return jsonb_build_object('accountID',owner,'backups',result);
end $$;

commit;
-- Smart Collections (November 18, 2026; FOOD_ARCHITECTURE §11).
-- A collection is an organizational label on a Dish ("Risotto", "Holiday Cooking"),
-- never a folder record: membership and counts are derived from Dishes. One column
-- on the existing canonical `dishes` row, synced through the existing cooking
-- outbox only when the Dish changes. Growth: at most 20 short labels per Dish
-- (bounded by the check below); canonical Dish data, retained with the Dish.
-- Older clients omit `collections`, which leaves the stored value unchanged. The Dish
-- upsert lives in apply_cooking_operation_model_legacy (wrapped by the ranking guard).
-- Restore sends `collections` (null when empty); its absence means an older server.
begin;

create function staygrubby.valid_dish_collections(value text[]) returns boolean
language sql immutable set search_path='' as $$
 select coalesce(cardinality(value),0)<=20 and not exists(
  select 1 from unnest(coalesce(value,'{}'::text[])) label
  where label is null or length(btrim(label))=0 or length(label)>40 or label<>btrim(label))
$$;
revoke all on function staygrubby.valid_dish_collections(text[]) from public,anon,authenticated;
alter table staygrubby.dishes add column collections text[] not null default '{}'
 check (staygrubby.valid_dish_collections(collections));

do $apply$
declare apply_body text:=pg_get_functiondef('staygrubby.apply_cooking_operation_model_legacy(jsonb)'::regprocedure);
 open_body text:=pg_get_functiondef('staygrubby.open_account_library()'::regprocedure);
 columns constant text:='source_id,cuisine,public_description,private_notes)';
 vals constant text:=$v$data->>'publicDescription',data->>'privateNotes')$v$;
 notes_update constant text:=$u$private_notes=case when data ? 'privateNotes' then excluded.private_notes else current.private_notes end
$u$;
 current_tuple constant text:='current.public_description,current.private_notes) is distinct from';
 excluded_tuple constant text:=$t$case when data ? 'privateNotes' then excluded.private_notes else current.private_notes end);$t$;
 text_guard constant text:=$g$then raise exception 'Invalid Dish text' using errcode='22023'; end if;$g$;
 export constant text:=$e$'publicDescription',r.public_description,'privateNotes',r.private_notes)$e$;
begin
 if strpos(apply_body,columns)=0 or strpos(apply_body,vals)=0 or strpos(apply_body,notes_update)=0
  or strpos(apply_body,current_tuple)=0 or strpos(apply_body,excluded_tuple)=0 or strpos(apply_body,text_guard)=0
  or strpos(open_body,export)=0 then
  raise exception 'Unexpected cooking sync predecessor';
 end if;
 apply_body:=replace(apply_body,text_guard,text_guard||$c$
   if data ? 'collections' and (jsonb_typeof(data->'collections') is distinct from 'array'
     or exists(select 1 from jsonb_array_elements(data->'collections') e where jsonb_typeof(e)<>'string')
     or not staygrubby.valid_dish_collections(array(select jsonb_array_elements_text(data->'collections'))))
   then raise exception 'Invalid Dish collections' using errcode='22023'; end if;$c$);
 apply_body:=replace(apply_body,columns,'source_id,cuisine,public_description,private_notes,collections)');
 apply_body:=replace(apply_body,vals,$v$data->>'publicDescription',data->>'privateNotes',case when data ? 'collections' then array(select jsonb_array_elements_text(data->'collections')) else '{}'::text[] end)$v$);
 apply_body:=replace(apply_body,notes_update,rtrim(notes_update,E'\n')||$u$,
     collections=case when data ? 'collections' then excluded.collections else current.collections end
$u$);
 apply_body:=replace(apply_body,current_tuple,'current.public_description,current.private_notes,current.collections) is distinct from');
 apply_body:=replace(apply_body,excluded_tuple,$t$case when data ? 'privateNotes' then excluded.private_notes else current.private_notes end,case when data ? 'collections' then excluded.collections else current.collections end);$t$);
 execute apply_body;
 execute replace(open_body,export,$e$'publicDescription',r.public_description,'privateNotes',r.private_notes,'collections',case when cardinality(r.collections)>0 then to_jsonb(r.collections) end)$e$);
end $apply$;

notify pgrst,'reload schema';
commit;
-- Dish/Recipe integrity (November 18, 2026; FOOD_ARCHITECTURE §3.1).
-- A Recipe belongs to exactly one owner Dish through `recipes.dish_id`. Three
-- transitional paths could still present a Recipe on a Dish it does not belong to:
--  1. `recipes dish` fell back to the legacy `dish_recipes` family link when the
--     Dish had no own Recipe, even when that Recipe's identity is another Dish.
--  2. `share_options` consulted the legacy link before the Dish's own Recipe.
--  3. Completing any cook of a visible Recipe (`complete`) and older builds'
--     `attach` kept writing legacy links for whatever Dish the cook landed in,
--     including another creator's Recipe.
-- This migration makes Dish identity authoritative for 1 and 3 and repairs only
-- associations that are provable. Additive and reversible: no table, Recipe,
-- revision, cook, ranking or provenance row is deleted or rewritten; legacy rows
-- stay for older builds. No new tables (growth: none). Path 2 lives in
-- 20261118160050_recipe_share_option_integrity, which needs 20261117063020's
-- share option function; this file depends only on the deployed head (split
-- November 20, 2026, before either was applied, so it deploys alone).
begin;

-- Safe repair: an owned Recipe with no Dish identity whose only legacy link is one
-- live Dish that has no own Recipe gets that Dish. Anything ambiguous (several
-- links, a Dish that already has a Recipe, several candidates for one Dish) is left
-- unassigned for the owner to link explicitly (Dish Detail → Add Recipe).
with candidates as (
 select r.id recipe,r.owner_id owner,min(l.dish_id::text)::uuid dish
 from staygrubby.recipes r
 join staygrubby.dish_recipes l on l.account_id=r.owner_id and l.recipe_id=r.id
 join staygrubby.dishes d on d.account_id=l.account_id and d.id=l.dish_id and d.deleted_at is null
 where r.dish_id is null
 group by r.id,r.owner_id
 having count(distinct l.dish_id)=1),
unique_claims as (
 select c.* from candidates c
 where not exists(select 1 from staygrubby.recipes o where o.owner_id=c.owner and o.dish_id=c.dish)
  and (select count(*) from candidates x where x.owner=c.owner and x.dish=c.dish)=1)
update staygrubby.recipes r set dish_id=u.dish from unique_claims u where r.id=u.recipe and r.dish_id is null;

-- 3. Legacy links are only kept when they agree with Dish identity: an owned Recipe
-- whose Dish is this Dish, or (older builds) an owned Recipe with no Dish yet.
create function staygrubby.legacy_dish_recipe_consistent() returns trigger
language plpgsql set search_path='' as $$
begin
 if exists(select 1 from staygrubby.recipes r where r.id=new.recipe_id
   and (r.owner_id<>new.account_id or (r.dish_id is not null and r.dish_id<>new.dish_id))) then
  return null; -- Skip silently: the write path stays compatible; identity decides.
 end if;
 return new;
end $$;
revoke all on function staygrubby.legacy_dish_recipe_consistent() from public,anon,authenticated;
create trigger legacy_dish_recipe_consistent before insert on staygrubby.dish_recipes
 for each row execute function staygrubby.legacy_dish_recipe_consistent();

-- 1. A Dish shows only a Recipe whose identity is that Dish: the `dish` action's
-- legacy family-link fallback (in the compatibility chain's `recipe_api_before_diet_index`)
-- now answers "no Recipe". Patched in place, as the rest of the chain is, so names,
-- grants and every other action stay exactly as they are (and later migrations that
-- verify this chain still find it). Equivalent to filtering the fallback's result:
-- the Dish's own Recipe is returned just above it, and the safe repair has already
-- given every provable legacy-only Recipe its Dish.
do $apply$
declare body text:=pg_get_functiondef('staygrubby.recipe_api_before_diet_index(text,jsonb)'::regprocedure);
 fallback constant text:=$f$  if found then return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)); end if;
  return staygrubby.recipe_api_before_dish_identity(action,payload);
 end if;$f$;
begin
 if (length(body)-length(replace(body,fallback,'')))/length(fallback)<>1 then
  raise exception 'Unexpected Dish Recipe predecessor';
 end if;
 execute replace(body,fallback,$f$  if found then return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)); end if;
  return jsonb_build_object('recipe',null);
 end if;$f$);
end $apply$;

notify pgrst,'reload schema';
commit;
-- Recipe Unlink and Recently Deleted (November 20, 2026; FOOD_ARCHITECTURE §3.6).
-- After an owner deleted a Recipe they only meant to unlink, deletion becomes recoverable
-- and unlinking becomes its own action.
--
-- Recently Deleted: a BEFORE DELETE trigger on `recipes` copies the Recipe and every row
-- that would cascade with it (revisions, saves, activity, cook links, Dish links, post
-- attachments, forks) plus the rows that only lose their reference (Recipe-used
-- snapshots, forks of it) into `recipe_trash`, then the existing delete proceeds
-- unchanged. Every delete path (the current `recipes delete` and older builds) is
-- covered without touching the Recipe API chain. Account erasure is excluded: the
-- trigger archives only for an `active` account, and erasure deletes Recipes through
-- the account row after marking it `deleting`.
-- Restore reinserts the same Recipe ID, content, revision number and history, and
-- only the related rows whose targets still exist. It reclaims its Dish only when that
-- Dish still exists and has no other Recipe. Recipes stay server-authoritative (never
-- in the device outbox), so no device can resurrect or erase one through sync.
--
-- recipe_trash — growth: at most one row per deleted Recipe, ~10–60 KB each (content
-- plus revision history); class: operational recoverable copy of canonical content;
-- retention: 30 days, then removed lazily by the owner's next delete or Recently
-- Deleted call (no scheduled job). Deleting permanently removes it at once. Photos stay
-- referenced (and so are not cleaned up) only while their Recipe is in the trash.
--
-- Unlink: `api.recipe_library('unlink_dish')` clears only the Recipe's Dish identity and
-- that Dish's legacy links to it. The Recipe, its revisions, photos, cook history,
-- Recipe-used snapshots and the Dish with its cooks and rankings are untouched.
-- Errors use PT409/42501/22023; never 40001/40P01.
begin;

create table staygrubby.recipe_trash (
 recipe_id uuid primary key,
 owner_id uuid not null references staygrubby.accounts(id) on delete cascade,
 title text not null,
 dish_id uuid,
 photo_id text,
 deleted_at timestamptz not null default now(),
 expires_at timestamptz not null,
 payload jsonb not null check (jsonb_typeof(payload)='object')
);
create index recipe_trash_owner on staygrubby.recipe_trash(owner_id, deleted_at desc);
create index recipe_trash_photo on staygrubby.recipe_trash(photo_id) where photo_id is not null;
alter table staygrubby.recipe_trash enable row level security;
revoke all on staygrubby.recipe_trash from public, anon, authenticated;

create function staygrubby.archive_deleted_recipe() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from staygrubby.accounts where id=old.owner_id and status='active') then return old; end if;
 delete from staygrubby.recipe_trash where owner_id=old.owner_id and expires_at<=now();
 insert into staygrubby.recipe_trash(recipe_id,owner_id,title,dish_id,photo_id,expires_at,payload)
 values(old.id, old.owner_id, left(coalesce(nullif(btrim(old.content->>'title'),''),'Untitled Recipe'),200), old.dish_id,
  nullif(old.content->>'photoID',''), now()+interval '30 days',
  jsonb_build_object(
   'recipe', to_jsonb(old),
   'revisions', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.recipe_revisions t where t.recipe_id=old.id),'[]'),
   'tickets', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.recipe_tickets t where t.recipe_id=old.id),'[]'),
   'activity', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.recipe_activity t where t.recipe_id=old.id),'[]'),
   'cookLinks', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.recipe_cook_links t where t.recipe_id=old.id),'[]'),
   'legacyLinks', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.dish_recipes t where t.recipe_id=old.id),'[]'),
   'dishLinks', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.dish_recipe_links t where t.recipe_id=old.id),'[]'),
   'postRecipes', coalesce((select jsonb_agg(to_jsonb(t)) from staygrubby.post_recipes t where t.recipe_id=old.id),'[]'),
   'fork', (select to_jsonb(t) from staygrubby.recipe_forks t where t.recipe_id=old.id),
   'forkedFrom', coalesce((select jsonb_agg(t.recipe_id) from staygrubby.recipe_forks t where t.source_recipe_id=old.id),'[]'),
   'usedSnapshots', coalesce((select jsonb_agg(t.id) from staygrubby.recipe_cooks t where t.recipe_id=old.id),'[]')))
 on conflict(recipe_id) do update set owner_id=excluded.owner_id,title=excluded.title,dish_id=excluded.dish_id,
  photo_id=excluded.photo_id,deleted_at=excluded.deleted_at,expires_at=excluded.expires_at,payload=excluded.payload;
 return old;
end $$;
revoke all on function staygrubby.archive_deleted_recipe() from public,anon,authenticated;
create trigger archive_deleted_recipe before delete on staygrubby.recipes
 for each row execute function staygrubby.archive_deleted_recipe();

-- A photo of a Recipe in Recently Deleted is still referenced, so `cleanup_photos` keeps it.
create or replace function staygrubby.recipe_photo_referenced(asset uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes where content->>'photoID'=asset::text)
 or exists(select 1 from staygrubby.recipe_revisions where content->>'photoID'=asset::text)
 or exists(select 1 from staygrubby.recipe_cooks where snapshot->>'photoID'=asset::text)
 or exists(select 1 from staygrubby.recipe_trash where photo_id=asset::text and expires_at>now())
$$;
revoke all on function staygrubby.recipe_photo_referenced(uuid) from public,anon,authenticated;

-- Reinserts stored rows of one table, skipping any whose references no longer exist.
create function staygrubby.restore_trash_rows(target regclass, rows jsonb) returns integer
language plpgsql security definer set search_path='' as $$
declare item jsonb; restored integer:=0;
begin
 for item in select * from jsonb_array_elements(coalesce(rows,'[]'::jsonb)) loop
  begin
   execute format('insert into %s select * from jsonb_populate_record(null::%s,$1) on conflict do nothing', target, target) using item;
   restored:=restored+1;
  exception when foreign_key_violation or check_violation or not_null_violation then null;
  end;
 end loop;
 return restored;
end $$;
revoke all on function staygrubby.restore_trash_rows(regclass,jsonb) from public,anon,authenticated;

create function staygrubby.recipe_library_api(action text, payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.media_owner(); rid uuid; item staygrubby.recipe_trash%rowtype; owned staygrubby.recipes%rowtype;
 stored jsonb; dish uuid; reattached boolean:=false; result jsonb;
begin
 if actor is null then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action is null or action not in ('unlink_dish','deleted','restore','purge') or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024 then
  raise exception 'Invalid request' using errcode='22023';
 end if;
 begin rid:=nullif(payload->>'recipeID','')::uuid;
 exception when invalid_text_representation then raise exception 'Invalid request' using errcode='22023'; end;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 delete from staygrubby.recipe_trash where owner_id=actor and expires_at<=now();

 if action='deleted' then
  select coalesce(jsonb_agg(jsonb_build_object('id',t.recipe_id,'title',t.title,'photoID',t.photo_id,
    'deletedAt',extract(epoch from t.deleted_at),'expiresAt',extract(epoch from t.expires_at),
    'dishID',t.dish_id,'dishName',(select d.name from staygrubby.dishes d where d.account_id=actor and d.id=t.dish_id and d.deleted_at is null))
   order by t.deleted_at desc, t.recipe_id),'[]'::jsonb) into result
  from (select * from staygrubby.recipe_trash where owner_id=actor order by deleted_at desc limit 100) t;
  return jsonb_build_object('recipes',result);
 end if;
 if rid is null then raise exception 'Invalid request' using errcode='22023'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));

 if action='unlink_dish' then
  select * into owned from staygrubby.recipes where id=rid for update;
  if owned.id is null or owned.owner_id<>actor then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  if payload ? 'dishID' and owned.dish_id is distinct from nullif(payload->>'dishID','')::uuid then
   raise exception 'Recipe is no longer on this Dish' using errcode='PT409';
  end if;
  if owned.dish_id is not null then
   delete from staygrubby.dish_recipes where account_id=actor and recipe_id=rid and dish_id=owned.dish_id;
   delete from staygrubby.dish_recipe_links where account_id=actor and recipe_id=rid and dish_id=owned.dish_id;
   update staygrubby.recipes set dish_id=null where id=rid;
  end if;
  return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid));
 end if;

 select * into item from staygrubby.recipe_trash where recipe_id=rid and owner_id=actor for update;
 if item.recipe_id is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 if action='purge' then
  delete from staygrubby.recipe_trash where recipe_id=rid;
  return '{}'::jsonb;
 end if;

 -- restore
 if exists(select 1 from staygrubby.recipes where id=rid) then raise exception 'Recipe already restored' using errcode='PT409'; end if;
 stored:=item.payload->'recipe';
 dish:=item.dish_id;
 if dish is not null and exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=dish and d.deleted_at is null)
   and not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.dish_id=dish) then reattached:=true; else dish:=null; end if;
 insert into staygrubby.recipes(id,owner_id,content,visibility,revision,created_at,updated_at,dish_id)
 values(rid,actor,stored->'content',stored->>'visibility',(stored->>'revision')::integer,
  (stored->>'created_at')::timestamptz,(stored->>'updated_at')::timestamptz,dish);
 perform staygrubby.restore_trash_rows('staygrubby.recipe_revisions',item.payload->'revisions');
 -- The insert trigger may announce the Recipe again; keep its original activity instead.
 delete from staygrubby.recipe_activity where recipe_id=rid;
 perform staygrubby.restore_trash_rows('staygrubby.recipe_activity',item.payload->'activity');
 perform staygrubby.restore_trash_rows('staygrubby.recipe_tickets',item.payload->'tickets');
 perform staygrubby.restore_trash_rows('staygrubby.recipe_cook_links',item.payload->'cookLinks');
 perform staygrubby.restore_trash_rows('staygrubby.post_recipes',item.payload->'postRecipes');
 if reattached then
  perform staygrubby.restore_trash_rows('staygrubby.dish_recipes',(select jsonb_agg(e) from jsonb_array_elements(item.payload->'legacyLinks') e where (e->>'dish_id')::uuid=dish));
  perform staygrubby.restore_trash_rows('staygrubby.dish_recipe_links',(select jsonb_agg(e) from jsonb_array_elements(item.payload->'dishLinks') e where (e->>'dish_id')::uuid=dish));
 end if;
 if jsonb_typeof(item.payload->'fork')='object' then
  perform staygrubby.restore_trash_rows('staygrubby.recipe_forks',jsonb_build_array(item.payload->'fork'));
 end if;
 update staygrubby.recipe_forks set source_recipe_id=rid
  where source_recipe_id is null and recipe_id in (select (jsonb_array_elements_text(item.payload->'forkedFrom'))::uuid);
 update staygrubby.recipe_cooks set recipe_id=rid
  where recipe_id is null and id in (select (jsonb_array_elements_text(item.payload->'usedSnapshots'))::uuid);
 delete from staygrubby.recipe_trash where recipe_id=rid;
 return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid),'dishReattached',reattached);
end $$;
revoke all on function staygrubby.recipe_library_api(text,jsonb) from public,anon,authenticated;

create function api.recipe_library(action text, payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security definer set search_path='' as $$ select staygrubby.recipe_library_api(action,payload) $$;
revoke all on function api.recipe_library(text,jsonb) from public,anon;
grant execute on function api.recipe_library(text,jsonb) to authenticated;

notify pgrst,'reload schema';
commit;
-- Additive public MVP moderation, with no content backfill.
-- moderation_reviewers: operational authorization, one row per enrolled account,
-- revoked explicitly or erased with the account.
-- moderation_actions: operational audit, at most one outcome per report, erased
-- with the report. No copied content or reporter identity. Author removal clears
-- the moderator's account reference while preserving surviving case outcomes.
begin;

alter table staygrubby.recipes add column moderation_state text not null default 'active'
 check (moderation_state in ('active','hidden'));
alter table staygrubby.social_reports drop constraint social_reports_target_type_check;
alter table staygrubby.social_reports add constraint social_reports_target_type_check
 check (target_type in ('profile','post','comment','recipe'));
alter table staygrubby.social_reports drop constraint social_reports_reporter_id_target_type_target_id_key;
alter table staygrubby.social_reports add column target_recipe_id uuid,
 add column target_recipe_revision integer,
 add constraint social_reports_recipe_revision_fk foreign key (target_recipe_id,target_recipe_revision)
 references staygrubby.recipe_revisions(recipe_id,revision) match full on delete cascade,
 add constraint social_reports_recipe_target check (
  (target_type='recipe' and target_recipe_id is not null and target_recipe_id=target_id)
  or (target_type<>'recipe' and target_recipe_id is null));
create unique index social_reports_non_recipe_dedupe on staygrubby.social_reports(reporter_id,target_type,target_id)
 where target_type<>'recipe';
create unique index social_reports_recipe_dedupe on staygrubby.social_reports(reporter_id,target_recipe_id,target_recipe_revision)
 where target_type='recipe';
create index social_reports_recipe_revision on staygrubby.social_reports(target_recipe_id,target_recipe_revision)
 where target_recipe_id is not null;
create index social_reports_reporter_recent on staygrubby.social_reports(reporter_id,created_at desc);
create index social_reports_pending_page on staygrubby.social_reports(created_at,id) where status='pending';

create table staygrubby.moderation_reviewers (
 account_id uuid primary key references staygrubby.accounts(id) on delete cascade
);
create table staygrubby.moderation_actions (
 report_id uuid primary key references staygrubby.social_reports(id) on delete cascade,
 reviewer_id uuid references staygrubby.accounts(id) on delete set null,
 decision text not null check (decision in ('hide','dismiss')),
 created_at timestamptz not null default now()
);
create index moderation_actions_reviewer on staygrubby.moderation_actions(reviewer_id);
alter table staygrubby.moderation_reviewers enable row level security;
alter table staygrubby.moderation_actions enable row level security;
revoke all on staygrubby.moderation_reviewers,staygrubby.moderation_actions from public,anon,authenticated,service_role;

-- Keep the owner's private reader and all prior snapshots. Foreign readers,
-- attachments, share routes and photo policies use this same visibility rule.
create or replace function staygrubby.recipe_visible(viewer uuid,recipe uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes r join staygrubby.accounts a on a.id=r.owner_id and a.status='active'
 where r.id=recipe and (r.owner_id=viewer or (r.moderation_state='active' and r.visibility='friends'
  and staygrubby.shared_friends(viewer,r.owner_id))))
$$;

create or replace function staygrubby.social_report(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 owner uuid := staygrubby.social_actor(); kind text := payload->>'targetType'; target uuid := (payload->>'targetID')::uuid;
 author uuid; post uuid; comment uuid; recipe_id uuid; recipe_revision integer; expected_revision integer; shared jsonb;
 note text; why text := payload->>'reason';
begin
 if action is distinct from 'report' or target is null or octet_length(payload::text)>4096 or why is null
  or why not in ('harassment','hate','spam','inappropriate','impersonation','other')
 then raise exception 'Invalid report' using errcode='22023'; end if;
 note:=nullif(btrim(regexp_replace(coalesce(payload->>'context',''),'[[:space:]]+',' ','g')),'');
 if length(note)>500 then raise exception 'Report context too long' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended('staygrubby:reports:'||owner::text,0));
 if staygrubby.social_actor() is distinct from owner then
  raise exception 'Social account unavailable' using errcode='42501';
 end if;
 if kind='profile' then
  if staygrubby.social_person(owner,target) is null then raise exception 'Person unavailable' using errcode='42501'; end if;
  author:=target;
 elsif kind='post' then
  if not staygrubby.social_can_view(owner,target) then raise exception 'Post unavailable' using errcode='42501'; end if;
  select author_id,id into author,post from staygrubby.social_posts where id=target;
 elsif kind='comment' then
  select c.author_id,c.post_id,c.id into author,post,comment from staygrubby.social_comments c
  where c.id=target and c.deleted_at is null and c.moderation_state='active'
   and staygrubby.social_participant(owner,c.author_id,c.post_id) and staygrubby.social_can_view(owner,c.post_id)
   and not staygrubby.social_blocked(owner,c.author_id);
 elsif kind='recipe' then
  select r.owner_id,r.id,r.revision into author,recipe_id,recipe_revision from staygrubby.recipes r
   where r.id=target and staygrubby.recipe_visible(owner,r.id);
  if payload->>'postID' is not null then
   shared:=staygrubby.shared_recipe_card(owner,(payload->>'postID')::uuid);
   if (shared->>'recipeID')::uuid is distinct from recipe_id or shared is null then
    raise exception 'Recipe unavailable' using errcode='42501';
   end if;
   recipe_revision:=(shared->>'revision')::integer;
  end if;
 else raise exception 'Invalid report target' using errcode='22023'; end if;
 if author is null then raise exception 'Report target unavailable' using errcode='42501'; end if;
 if author=owner then raise exception 'Cannot report yourself' using errcode='22023'; end if;
 if kind='recipe' and payload->>'sourceRevision' is not null then
  expected_revision:=(payload->>'sourceRevision')::integer;
  if expected_revision<1 then raise exception 'Invalid Recipe revision' using errcode='22023'; end if;
  if expected_revision is distinct from recipe_revision then
   raise exception 'Recipe revision changed' using errcode='PT409';
  end if;
 end if;
 if exists(select 1 from staygrubby.social_reports where reporter_id=owner and target_type=kind and target_id=target
  and target_recipe_revision is not distinct from recipe_revision)
 then return jsonb_build_object('reported',true); end if;
 if (select count(*) from staygrubby.social_reports where reporter_id=owner and created_at>now()-interval '1 day')>=50
 then raise exception 'Report limit reached' using errcode='54000'; end if;
 insert into staygrubby.social_reports(reporter_id,target_type,target_id,target_account_id,target_post_id,target_comment_id,
  target_recipe_id,target_recipe_revision,reason,context)
 values(owner,kind,target,author,post,comment,recipe_id,recipe_revision,why,note)
 on conflict do nothing;
 return jsonb_build_object('reported',true);
end $$;

create function staygrubby.require_moderation_reviewer() returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare reviewer uuid := staygrubby.social_actor();
begin
 if not exists(select 1 from staygrubby.moderation_reviewers where account_id=reviewer)
 then raise exception 'Moderator access required' using errcode='42501'; end if;
 return reviewer;
end $$;
revoke all on function staygrubby.require_moderation_reviewer() from public,anon,authenticated,service_role;

-- Projection is limited to the reported item. No profile email, private
-- cooking graph, reporter IDs, ranking evidence or signed object URLs.
create function staygrubby.moderation_subject(report staygrubby.social_reports) returns jsonb
language sql stable security definer set search_path='' as $$
 select case report.target_type
 when 'profile' then (select jsonb_build_object('displayName',p.display_name,'username',p.username,
   'state',p.social_state,'photoPath',p.avatar_path) from staygrubby.profiles p where p.account_id=report.target_id)
 when 'post' then (select jsonb_build_object('title',p.title,'description',p.post_description,'state',p.moderation_state,
   'photoPath',case when p.photo_ready then p.photo_path end) from staygrubby.social_posts p where p.id=report.target_id)
 when 'comment' then (select jsonb_build_object('body',c.body,'state',c.moderation_state)
   from staygrubby.social_comments c where c.id=report.target_id and c.deleted_at is null)
 when 'recipe' then (select jsonb_build_object('content',v.content,'revision',v.revision,'state',r.moderation_state,
   'photoPath',p.path)
   from staygrubby.recipe_revisions v join staygrubby.recipes r on r.id=v.recipe_id
   left join staygrubby.recipe_photos p on p.owner_id=r.owner_id and p.id::text=v.content->>'photoID'
   where v.recipe_id=report.target_recipe_id and v.revision=report.target_recipe_revision)
 end
$$;
revoke all on function staygrubby.moderation_subject(staygrubby.social_reports) from public,anon,authenticated,service_role;

create function staygrubby.moderation_review(action text,payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 reviewer uuid := staygrubby.require_moderation_reviewer();
 report staygrubby.social_reports%rowtype;
 outcome staygrubby.moderation_actions%rowtype;
 report_id uuid; after_id uuid; after_time timestamptz; decision text;
 result jsonb;
begin
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024
 then raise exception 'Invalid moderation request' using errcode='22023'; end if;
 if action='queue' then
  after_id:=(payload->>'afterID')::uuid;
  after_time:=(payload->>'afterTime')::timestamptz;
  if (after_id is null)<>(after_time is null) then
   raise exception 'Invalid report cursor' using errcode='22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'kind',r.target_type,'reason',r.reason,
   'createdAt',r.created_at,'status',r.status) order by r.created_at,r.id),'[]'::jsonb) into result
  from (select id,target_type,reason,created_at,status from staygrubby.social_reports
   where status='pending' and target_account_id<>reviewer
    and (after_time is null or (created_at,id)>(after_time,after_id))
   order by created_at,id limit 25) r;
  return jsonb_build_object('reports',result);
 end if;
 if action is null or action not in ('review','resolve') then
  raise exception 'Invalid moderation action' using errcode='22023';
 end if;
 report_id:=(payload->>'reportID')::uuid;
 if action='resolve' then
  decision:=payload->>'decision';
  if report_id is null or decision is null or decision not in ('dismiss','hide') then
   raise exception 'Invalid moderation decision' using errcode='22023';
  end if;
  -- Serialize staff handling without taking a report row lock before the
  -- target lock. Target deletion cascades take those locks in the other order.
  perform pg_advisory_xact_lock(hashtextextended('staygrubby:moderation:'||report_id::text,0));
  if staygrubby.require_moderation_reviewer() is distinct from reviewer then
   raise exception 'Moderator access required' using errcode='42501';
  end if;
 end if;
 select * into report from staygrubby.social_reports r where r.id=report_id and r.target_account_id<>reviewer;
 if not found then raise exception 'Report unavailable' using errcode='42501'; end if;
 select * into outcome from staygrubby.moderation_actions a where a.report_id=report.id;
 if action='review' then
  return jsonb_build_object('id',report.id,'kind',report.target_type,'reason',report.reason,
   'context',report.context,'status',report.status,'createdAt',report.created_at,
   'decision',outcome.decision,'resolvedAt',outcome.created_at,'subject',staygrubby.moderation_subject(report));
 end if;
 if outcome.decision is not null and outcome.decision=decision then
  return jsonb_build_object('status',report.status,'decision',outcome.decision,'resolvedAt',outcome.created_at);
 end if;
 if report.status<>'pending' then raise exception 'Report already resolved' using errcode='PT409'; end if;
 if decision='hide' then
  if report.target_type='recipe' then
   update staygrubby.recipes set moderation_state='hidden' where id=report.target_id and moderation_state='active';
  else
   perform api.moderate_social_content(report.target_type,report.target_id,'hidden');
  end if;
 end if;
 update staygrubby.social_reports set status=case when decision='hide' then 'reviewed' else 'dismissed' end
  where id=report.id and status='pending' returning status into report.status;
 if not found then raise exception 'Report no longer pending' using errcode='PT409'; end if;
 insert into staygrubby.moderation_actions(report_id,reviewer_id,decision)
  values(report.id,reviewer,decision) returning * into outcome;
 return jsonb_build_object('status',report.status,'decision',outcome.decision,'resolvedAt',outcome.created_at);
end $$;
revoke all on function staygrubby.moderation_review(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.moderation_review(text,jsonb) to authenticated;
create function api.moderation_review(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$
 select staygrubby.moderation_review(action,payload)
$$;
revoke all on function api.moderation_review(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.moderation_review(text,jsonb) to authenticated;

-- Normal staff operations go through the audit. Preserve the existing helper
-- for database operators and the internal moderation transaction.
revoke execute on function api.moderate_social_content(text,uuid,text) from service_role;
notify pgrst,'reload schema';
commit;
-- Extend the existing owner-authorized attachment lookup to the cook's Dish identity.
-- Depends on public MVP moderation. Hidden Recipes remain readable by their owners
-- but cannot be attached through a suggestion or an explicit Recipe ID.
-- No backfill, new tables, new grants or changes to accepted attachments.
begin;

create or replace function staygrubby.owned_recipe_share_option(payload jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); attempt uuid:=(payload->>'attemptID')::uuid;
 attempt_dish uuid; rid uuid; version integer; content jsonb; shareable boolean; historical boolean:=false;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if payload->>'postID' is not null then
  select source_attempt_id into attempt from staygrubby.social_posts where id=(payload->>'postID')::uuid and author_id=actor and deleted_at is null;
 end if;
 select dish_id into attempt_dish from staygrubby.cooking_attempts where account_id=actor and id=attempt and deleted_at is null;
 if not found then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select c.recipe_id,c.recipe_revision into rid,version from staygrubby.recipe_cooks c
 join staygrubby.recipes r on r.id=c.recipe_id and r.owner_id=actor
 where c.account_id=actor and c.attempt_id=attempt and c.completed_at is not null;
 historical:=found;
 if not historical then
  select r.id,r.revision into rid,version from staygrubby.recipe_cook_links l
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor and l.attempt_id=attempt;
 end if;
 if not historical and rid is null then
  select r.id,r.revision into rid,version from staygrubby.dish_recipes l
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor and l.dish_id=attempt_dish;
 end if;
 if rid is null then
  select r.id,r.revision into rid,version from staygrubby.recipes r
  where r.owner_id=actor and r.dish_id=attempt_dish;
 end if;
 if rid is null then return jsonb_build_object('recipe',null); end if;
 select v.content,r.moderation_state='active' into content,shareable from staygrubby.recipe_revisions v
 join staygrubby.recipes r on r.id=v.recipe_id
 where v.recipe_id=rid and v.revision=version;
 if shareable is distinct from true then return jsonb_build_object('recipe',null,'unavailable',true); end if;
 return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)||jsonb_build_object('content',content,'revision',version),'fromCookSnapshot',historical);
end $$;
revoke all on function staygrubby.owned_recipe_share_option(jsonb) from public,anon,authenticated;

create or replace function staygrubby.share_post_recipe(actor uuid,pid uuid,rid uuid,version integer) returns void
language plpgsql volatile security definer set search_path='' as $$
declare r staygrubby.recipes%rowtype;
begin
 perform 1 from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null and moderation_state='active' for update;
 if not found then raise exception 'Post unavailable' using errcode='42501'; end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));
 select * into r from staygrubby.recipes where id=rid and owner_id=actor for update;
 if staygrubby.social_actor() is distinct from actor or r.id is null or r.moderation_state<>'active'
  or not exists(select 1 from staygrubby.recipe_revisions where recipe_id=rid and revision=version)
 then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 if exists(select 1 from staygrubby.post_recipes where post_id=pid) then
  if not exists(select 1 from staygrubby.post_recipes where post_id=pid and recipe_id=rid and recipe_revision=version)
  then raise exception 'Remove the existing attachment first' using errcode='PT409'; end if;
  return;
 end if;
 -- Explicit share consent enables current-friends Recipe visibility. Content stays exact.
 if r.visibility<>'friends' then
  update staygrubby.recipes set visibility='friends',revision=revision+1,updated_at=now() where id=rid;
 end if;
 insert into staygrubby.post_recipes(post_id,recipe_id,recipe_revision) values(pid,rid,version);
end $$;
revoke all on function staygrubby.share_post_recipe(uuid,uuid,uuid,integer) from public,anon,authenticated;

notify pgrst,'reload schema';
commit;
-- Reuse the existing social publication path. Avoid rewriting unchanged
-- descriptions and setting an already-null column on new cook posts.
-- Existing grants, auth, response shapes and durable content are preserved.
begin;

create or replace function staygrubby.social_content_before_calibration(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); description text; existed boolean; result jsonb; pid uuid;
begin
 if action not in ('prepare','editDescription') then return staygrubby.social_content_before_description(action,payload); end if;
 if octet_length(payload::text)>20480 or (payload ? 'postDescription' and jsonb_typeof(payload->'postDescription') not in ('string','null'))
 then raise exception 'Invalid post description' using errcode='22023'; end if;
 description:=nullif(btrim(payload->>'postDescription',E' \t\n\r'),'');
 if length(description)>2000 or regexp_replace(description,E'[\n\r\t]','','g') ~ '[[:cntrl:]]'
 then raise exception 'Invalid post description' using errcode='22023'; end if;
 if action='editDescription' then
  pid:=(payload->>'postID')::uuid;
  if pid is null or not payload ? 'postDescription' then raise exception 'Description required' using errcode='22023'; end if;
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  perform staygrubby.social_actor();
  update staygrubby.social_posts set post_description=description
   where id=pid and author_id=owner and deleted_at is null and published and moderation_state='active'
    and post_description is distinct from description;
  -- An identical save still requires an active, published post owned by this caller.
  if not found and not exists(select 1 from staygrubby.social_posts
   where id=pid and author_id=owner and deleted_at is null and published and moderation_state='active')
  then raise exception 'Post unavailable' using errcode='42501'; end if;
 else
  -- Serialize new preparations for a cook; retries must not edit an existing snapshot.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:post-source:'||owner::text||':'||coalesce(payload->>'attemptID',''),0));
  select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=(payload->>'attemptID')::uuid and deleted_at is null) into existed;
  result:=staygrubby.social_content_before_description(action,payload-'postDescription');
  pid:=(result->'posts'->0->>'id')::uuid;
  if not existed and description is not null then
   update staygrubby.social_posts set post_description=description where id=pid and author_id=owner and deleted_at is null;
  end if;
 end if;
 return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
end $$;
commit;
-- Personal Recipe access shares the verified owner resolver used by private media.
-- The same API keeps its legacy actions, payloads, locks, ownership checks and row grants.
-- Social actions and explicit audience expansion still require social eligibility.
begin;

create function staygrubby.recipe_operation_actor(action text) returns uuid
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid;
begin
 if action in (
  'get','list','save','delete','history','revision','restore','library_index','cookbook','cookbook_index',
  'dish','dish_recipes','set_dish','attach','detach','link_dish_recipe','unlink_dish_recipe','set_main_recipe',
  'cook','link_cook','unlink_cook','begin','complete','associate_cook','provenance','fork_provenance',
  'ticket','tickets','unticket','prepare_photo','complete_photo','photo','cleanup_photos'
 ) then
  owner := staygrubby.media_owner();
  if owner is null then raise exception 'Account unavailable' using errcode='42501'; end if;
  return owner;
 end if;
 return staygrubby.social_actor();
end $$;
revoke all on function staygrubby.recipe_operation_actor(text) from public,anon,authenticated,service_role;

-- The functions below are the exact existing Recipe compatibility chain, not
-- alternate client endpoints. Change only actor resolution, plus the two
-- visibility cases below. Preserve all definitions, locks and ACLs in place.
do $apply$
declare signature record; body text; marker constant text := 'staygrubby.social_actor()';
 previous_default constant text := $target$coalesce((select r.visibility from staygrubby.recipes r where r.id=rid and r.owner_id=actor),'friends')$target$;
 safe_default constant text := $target$case when exists(
    select 1 from staygrubby.profiles where account_id=actor and deleted_at is null and social_state='active'
   ) then coalesce((select r.visibility from staygrubby.recipes r where r.id=rid and r.owner_id=actor),'friends')
   else 'private' end$target$;
 write_statement constant text := 'insert into staygrubby.recipes(id,owner_id,content,visibility) values';
begin
 for signature in select * from (values
  ('recipe_api',1), ('recipe_api_before_closeout',2), ('recipe_api_before_cook_lifecycle',1),
  ('recipe_api_before_creator_metadata',2), ('recipe_api_before_diet_index',3),
  ('recipe_api_before_dish_identity',1), ('recipe_api_before_dish_recipes',2),
  ('recipe_api_before_food_bible',2), ('recipe_api_before_food_bible_dishes',2),
  ('recipe_api_before_owned_copy_options',4), ('recipe_api_before_search_index',2),
  ('recipe_api_before_social',2), ('recipe_api_before_stage5',2), ('recipe_link_cook',2)
 ) as functions(name,actor_checks) loop
  body := pg_get_functiondef(to_regprocedure('staygrubby.'||signature.name||'(text,jsonb)'));
  if body is null or length(body)-length(replace(body,marker,'')) <> signature.actor_checks*length(marker) then
   raise exception 'Unexpected Recipe authorization predecessor: %', signature.name;
  end if;
  body := replace(body,marker,'staygrubby.recipe_operation_actor(action)');
  if signature.name='recipe_api_before_cook_lifecycle' then
   -- Omitted visibility from an older client still permits a restricted
   -- owner to save privately. Ordinary clients retain their existing default.
   if strpos(body,previous_default)=0 then raise exception 'Unexpected Recipe visibility default'; end if;
   body := replace(body,previous_default,safe_default);
  elsif signature.name='recipe_api_before_food_bible' then
   if strpos(body,write_statement)=0 then raise exception 'Unexpected Recipe save predecessor'; end if;
   body := replace(body,write_statement,
    $guard$if payload->>'visibility'='friends' then perform staygrubby.social_actor(); end if;
  $guard$||write_statement);
  end if;
  execute body;
 end loop;
end $apply$;

commit;
-- Prospective text screening on shared writes. No user text, matches or new events are stored.
-- Private recipes/notes, cooking data, existing rows and normal consent checks are preserved.
begin;

create function staygrubby.check_public_text(value text) returns void
language plpgsql immutable set search_path='' as $$
declare cleaned text;
begin
 if value is null or value='' then return; end if;
 -- Canonicalize spacing, common zero-width evasions and compatibility forms.
 -- Explicit phrases with targets avoid matching individual culinary words.
 cleaned := regexp_replace(lower(normalize(translate(value,U&'\200B\200C\200D\2060\FEFF',''),NFKC)), '[^[:alnum:]]+', ' ', 'g');
 -- An idiomatic promise to send a photo or recipe is common on The Pass.
 cleaned := regexp_replace(cleaned,'\mshoot you (a|an|the) (photo|picture|message|text|email|link|recipe)\M',' ', 'g');
 if cleaned ~ '\m(i will|we will|i am going to|we are going to|im going to) (kill|stab|shoot) (you|your family)\M'
  or cleaned ~ '\m(go|please) (kill|hang) yourself\M'
  or cleaned ~ '\m(kill all|death to) (jews|muslims|christians|hindus|sikhs|black people|gay people|trans people)\M'
  or cleaned ~ '\m(send me|sell me|trade) (child porn|child pornography)\M'
 then
  raise exception 'This text can’t be shared. Edit it and try again.' using errcode='PT422';
 end if;
end $$;
revoke all on function staygrubby.check_public_text(text) from public,anon,authenticated,service_role;

create function staygrubby.check_shared_recipe_text(content jsonb) returns void
language sql immutable set search_path='' as $$
 select staygrubby.check_public_text(t.value #>> '{}')
 from jsonb_path_query(content - array['photoID','externalURL','allergens','metadataOrigins','metadataEvidence'],
   'strict $.** ? (@.type() == "string")') t(value)
$$;
revoke all on function staygrubby.check_shared_recipe_text(jsonb) from public,anon,authenticated,service_role;

create function staygrubby.screen_outbound_text() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 case tg_table_name
 when 'social_posts' then
  if new.deleted_at is null and new.moderation_state='active' then
   if tg_op='INSERT' or (new.published and not old.published) or old.moderation_state is distinct from new.moderation_state
      or (new.title,new.version_title,new.post_description,new.safe_metadata)
         is distinct from (old.title,old.version_title,old.post_description,old.safe_metadata) then
    perform staygrubby.check_public_text(new.title);
    perform staygrubby.check_public_text(new.version_title);
    perform staygrubby.check_public_text(new.post_description);
    perform staygrubby.check_public_text(f.value #>> '{}')
     from jsonb_path_query(new.safe_metadata,'strict $.** ? (@.type() == "string")') f(value);
   end if;
   if tg_op='UPDATE' and new.published and (not old.published or old.moderation_state is distinct from new.moderation_state) then
    perform staygrubby.check_shared_recipe_text(v.content) from staygrubby.post_recipes p
     join staygrubby.recipe_revisions v on v.recipe_id=p.recipe_id and v.revision=p.recipe_revision
     where p.post_id=new.id;
   end if;
  end if;
 when 'social_comments' then
  if new.deleted_at is null and new.moderation_state='active'
     and (tg_op='INSERT' or new.body is distinct from old.body or new.moderation_state is distinct from old.moderation_state) then
   perform staygrubby.check_public_text(new.body);
  end if;
 when 'profiles' then
  -- A non-discoverable identity can still be seen by existing Sous Chefs.
  if new.username is not null and new.deleted_at is null and new.social_state='active'
     and (tg_op='INSERT' or (new.username,new.display_name,new.discoverable,new.social_state)
      is distinct from (old.username,old.display_name,old.discoverable,old.social_state)) then
   perform staygrubby.check_public_text(replace(new.username,'_',' '));
   perform staygrubby.check_public_text(new.display_name);
  end if;
 when 'recipes' then
  if new.visibility='friends' and new.moderation_state='active' then
   if tg_op='INSERT' or (new.visibility,new.content,new.moderation_state)
      is distinct from (old.visibility,old.content,old.moderation_state) then
    perform staygrubby.check_shared_recipe_text(new.content);
   end if;
   -- Widening the current audience can also re-expose an existing pinned revision.
   if tg_op='UPDATE' and (new.visibility,new.moderation_state) is distinct from (old.visibility,old.moderation_state) then
    perform staygrubby.check_shared_recipe_text(v.content) from staygrubby.recipe_revisions v
     where v.recipe_id=new.id and exists(
      select 1 from staygrubby.post_recipes s join staygrubby.social_posts p on p.id=s.post_id
      where s.recipe_id=v.recipe_id and s.recipe_revision=v.revision and p.published
       and p.deleted_at is null and p.moderation_state='active'
     );
   end if;
  end if;
 when 'post_recipes' then
  perform staygrubby.check_shared_recipe_text(v.content) from staygrubby.recipe_revisions v
   where v.recipe_id=new.recipe_id and v.revision=new.recipe_revision;
 else
  raise exception 'Unexpected social screening boundary';
 end case;
 return new;
end $$;
revoke all on function staygrubby.screen_outbound_text() from public,anon,authenticated,service_role;

create trigger screen_social_post_text
 before insert or update of published,title,version_title,post_description,safe_metadata,moderation_state
 on staygrubby.social_posts for each row execute function staygrubby.screen_outbound_text();
create trigger screen_social_comment_text
 before insert or update of body,moderation_state
 on staygrubby.social_comments for each row execute function staygrubby.screen_outbound_text();
create trigger screen_social_profile_text
 before insert or update of username,display_name,discoverable,social_state
 on staygrubby.profiles for each row execute function staygrubby.screen_outbound_text();
create trigger screen_shared_recipe_text
 before insert or update of content,visibility,moderation_state
 on staygrubby.recipes for each row execute function staygrubby.screen_outbound_text();
create trigger screen_pinned_recipe_text
 before insert or update of recipe_id,recipe_revision
 on staygrubby.post_recipes for each row execute function staygrubby.screen_outbound_text();

-- A reviewer can correlate case subjects across content types through the
-- existing approved case detail. Keep reporter identities and queue rows unchanged.
create or replace function staygrubby.moderation_subject(report staygrubby.social_reports) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('accountID',report.target_account_id) || case report.target_type
 when 'profile' then (select jsonb_build_object('displayName',p.display_name,'username',p.username,
   'state',p.social_state,'photoPath',p.avatar_path) from staygrubby.profiles p where p.account_id=report.target_id)
 when 'post' then (select jsonb_build_object('title',p.title,'description',p.post_description,'state',p.moderation_state,
   'photoPath',case when p.photo_ready then p.photo_path end) from staygrubby.social_posts p where p.id=report.target_id)
 when 'comment' then (select jsonb_build_object('body',c.body,'state',c.moderation_state)
   from staygrubby.social_comments c where c.id=report.target_id and c.deleted_at is null)
 when 'recipe' then (select jsonb_build_object('content',v.content,'revision',v.revision,'state',r.moderation_state,
   'photoPath',p.path)
   from staygrubby.recipe_revisions v join staygrubby.recipes r on r.id=v.recipe_id
   left join staygrubby.recipe_photos p on p.owner_id=r.owner_id and p.id::text=v.content->>'photoID'
   where v.recipe_id=report.target_recipe_id and v.revision=report.target_recipe_revision)
 end
$$;

commit;
-- Operational image moderation, one row per share-eligible Storage object.
-- Bounded metadata only, no image bytes, classifier text or extra event stream.
-- Kept while the original object exists; FK cleanup on object/account erasure.
-- Immutable generation + short lease prevents stale classification after replacement.
-- Deployment intentionally withholds peer image reads until screening completes.
begin;

create table staygrubby.image_reviews (
 object_id uuid primary key references storage.objects(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 generation uuid not null default gen_random_uuid(),
 state text not null default 'pending' check(state in ('pending','approved','review','rejected')),
 sha256 text check(sha256 ~ '^[0-9a-f]{64}$'),
 provider text check(provider in ('vision-v1','manual')),
 attempts integer not null default 0 check(attempts between 0 and 3),
 next_attempt_at timestamptz not null default now(),
 lease_id uuid,
 lease_until timestamptz,
 reviewed_by uuid references staygrubby.accounts(id) on delete set null,
 decided_at timestamptz,
 created_at timestamptz not null default now()
);
create index image_reviews_pending on staygrubby.image_reviews(next_attempt_at,object_id) where state='pending';
create index image_reviews_owner on staygrubby.image_reviews(account_id);
create index image_reviews_reviewer on staygrubby.image_reviews(reviewed_by) where reviewed_by is not null;
create index image_reviews_staff on staygrubby.image_reviews(created_at,object_id) where state in ('review','rejected');
alter table staygrubby.image_reviews enable row level security;
revoke all on staygrubby.image_reviews from public,anon,authenticated,service_role;

create function staygrubby.request_image_review(bucket text,path text) returns void
language plpgsql security definer set search_path='' as $$
begin
 insert into staygrubby.image_reviews(object_id,account_id)
 select o.id,a.id from storage.objects o
 join staygrubby.accounts a on split_part(o.name,'/',1)=a.id::text and a.status='active'
 where o.bucket_id=bucket and o.name=path and bucket in('social-photos','profile-photos','recipe-photos')
 on conflict(object_id) do nothing;
end $$;
revoke all on function staygrubby.request_image_review(text,text) from public,anon,authenticated,service_role;

create function staygrubby.queue_shared_image() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_table_schema='storage' then
  if tg_op='UPDATE' then
   delete from staygrubby.image_reviews where object_id=old.id;
  end if;
  if new.bucket_id in ('social-photos','profile-photos') then
   perform staygrubby.request_image_review(new.bucket_id,new.name);
  elsif new.bucket_id='recipe-photos' and (
   exists(select 1 from staygrubby.recipe_photos p join staygrubby.recipes r on r.content->>'photoID'=p.id::text
    where p.path=new.name and r.visibility='friends')
   or exists(select 1 from staygrubby.recipe_photos p join staygrubby.recipe_revisions v on v.content->>'photoID'=p.id::text
    join staygrubby.post_recipes s on s.recipe_id=v.recipe_id and s.recipe_revision=v.revision where p.path=new.name)
  ) then perform staygrubby.request_image_review(new.bucket_id,new.name); end if;
 elsif tg_table_name='recipes' then
  if new.visibility='friends' then
   perform staygrubby.request_image_review('recipe-photos',p.path)
    from staygrubby.recipe_photos p where p.id::text=new.content->>'photoID';
  end if;
 elsif tg_table_name='post_recipes' then
  perform staygrubby.request_image_review('recipe-photos',p.path)
   from staygrubby.recipe_revisions v join staygrubby.recipe_photos p on p.id::text=v.content->>'photoID'
   where v.recipe_id=new.recipe_id and v.revision=new.recipe_revision;
 end if;
 return new;
end $$;
revoke all on function staygrubby.queue_shared_image() from public,anon,authenticated,service_role;
-- Shared paths with a final approval/decision cannot be overwritten in place.
-- A replacement uses a new existing asset UUID/path and is screened independently.
create function staygrubby.protect_screened_image() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from staygrubby.image_reviews r where r.object_id=old.id
   and (r.state='approved' or r.provider='manual')) then
  raise exception 'Use a new photo path for a replacement' using errcode='PT409';
 end if;
 return new;
end $$;
revoke all on function staygrubby.protect_screened_image() from public,anon,authenticated,service_role;
create trigger protect_screened_image before update on storage.objects
 for each row execute function staygrubby.protect_screened_image();
create trigger review_uploaded_image after insert or update on storage.objects
 for each row execute function staygrubby.queue_shared_image();
create trigger review_shared_recipe_image after insert or update of visibility,content on staygrubby.recipes
 for each row execute function staygrubby.queue_shared_image();
create trigger review_pinned_recipe_image after insert or update on staygrubby.post_recipes
 for each row execute function staygrubby.queue_shared_image();

-- Queue only original shared/draft objects; private cooking and private-only Recipe bytes stay untouched.
select staygrubby.request_image_review(o.bucket_id,o.name) from storage.objects o
where o.bucket_id in ('social-photos','profile-photos') or (o.bucket_id='recipe-photos' and (
 exists(select 1 from staygrubby.recipe_photos p join staygrubby.recipes r on r.content->>'photoID'=p.id::text
  where p.path=o.name and r.visibility='friends')
 or exists(select 1 from staygrubby.recipe_photos p join staygrubby.recipe_revisions v on v.content->>'photoID'=p.id::text
  join staygrubby.post_recipes s on s.recipe_id=v.recipe_id and s.recipe_revision=v.revision where p.path=o.name)
));

create function staygrubby.image_approved(bucket text,path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from storage.objects o join staygrubby.image_reviews r on r.object_id=o.id
 where o.bucket_id=bucket and o.name=path and r.state='approved')
$$;
revoke all on function staygrubby.image_approved(text,text) from public,anon,authenticated,service_role;

-- Keep the original Storage authorization checks. Screening is an additional
-- condition only for foreign reads. Owner reads, cleanup and immutable upload checks survive.
alter function staygrubby.social_object_allowed(text,text,text) rename to social_object_before_image_review;
revoke all on function staygrubby.social_object_before_image_review(text,text,text) from public,anon,authenticated,service_role;
create function staygrubby.social_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if not staygrubby.social_object_before_image_review(bucket,path,mode) then return false; end if;
 return mode<>'read' or split_part(path,'/',1)=staygrubby.media_owner()::text or staygrubby.image_approved(bucket,path);
end $$;
revoke all on function staygrubby.social_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.social_object_allowed(text,text,text) to authenticated;
alter policy social_photo_read on storage.objects using(staygrubby.social_object_allowed(bucket_id,name,'read'));
alter policy social_photo_create on storage.objects with check(staygrubby.social_object_allowed(bucket_id,name,'write'));
alter policy social_photo_replace on storage.objects using(staygrubby.social_object_allowed(bucket_id,name,'write')) with check(staygrubby.social_object_allowed(bucket_id,name,'write'));
alter policy social_photo_remove on storage.objects using(staygrubby.social_object_allowed(bucket_id,name,'delete'));

alter function staygrubby.profile_object_allowed(text,text,text) rename to profile_object_before_image_review;
revoke all on function staygrubby.profile_object_before_image_review(text,text,text) from public,anon,authenticated,service_role;
create function staygrubby.profile_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if not staygrubby.profile_object_before_image_review(bucket,path,mode) then return false; end if;
 return mode<>'read' or split_part(path,'/',1)=staygrubby.media_owner()::text or staygrubby.image_approved(bucket,path);
end $$;
revoke all on function staygrubby.profile_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.profile_object_allowed(text,text,text) to authenticated;
alter policy profile_photo_read on storage.objects using(staygrubby.profile_object_allowed(bucket_id,name,'read'));
alter policy profile_photo_create on storage.objects with check(staygrubby.profile_object_allowed(bucket_id,name,'write'));
alter policy profile_photo_replace on storage.objects using(staygrubby.profile_object_allowed(bucket_id,name,'write')) with check(staygrubby.profile_object_allowed(bucket_id,name,'write'));
alter policy profile_photo_remove on storage.objects using(staygrubby.profile_object_allowed(bucket_id,name,'delete'));

alter function staygrubby.recipe_object_allowed(text,text,text) rename to recipe_object_before_image_review;
revoke all on function staygrubby.recipe_object_before_image_review(text,text,text) from public,anon,authenticated,service_role;
do $rebind$
begin
 execute replace(pg_get_functiondef('staygrubby.recipe_object_before_image_review(text,text,text)'::regprocedure),
  'recipe_object_allowed.path','recipe_object_before_image_review.path');
end $rebind$;
create function staygrubby.recipe_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if not staygrubby.recipe_object_before_image_review(bucket,path,mode) then return false; end if;
 return mode<>'read' or split_part(path,'/',1)=staygrubby.media_owner()::text or staygrubby.image_approved(bucket,path);
end $$;
revoke all on function staygrubby.recipe_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.recipe_object_allowed(text,text,text) to authenticated;
alter policy recipe_photo_read on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'read'));
alter policy recipe_photo_insert on storage.objects with check(staygrubby.recipe_object_allowed(bucket_id,name,'write'));
alter policy recipe_photo_delete on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'delete'));

-- Staff can inspect only a queued, uncertain/flagged original using an
-- authenticated GET. This grants no listing, signed-URL or private-library access.
create function staygrubby.review_image_allowed(bucket text,path text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare reviewer uuid;
begin
 if current_setting('storage.operation',true) is distinct from 'object.get_authenticated' then return false; end if;
 begin reviewer:=staygrubby.require_moderation_reviewer();
 exception when insufficient_privilege then return false; end;
 return exists(select 1 from storage.objects o join staygrubby.image_reviews r on r.object_id=o.id
  where o.bucket_id=bucket and o.name=path and r.state in ('review','rejected') and r.account_id<>reviewer);
end $$;
revoke all on function staygrubby.review_image_allowed(text,text) from public,anon,service_role;
grant execute on function staygrubby.review_image_allowed(text,text) to authenticated;
create policy moderation_image_inspect on storage.objects for select to authenticated
 using(staygrubby.review_image_allowed(bucket_id,name));

-- Service-only worker contract. No caller-supplied paths or account IDs.
create function api.claim_image_reviews() returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 update staygrubby.image_reviews set state='review',lease_id=null,lease_until=null
  where object_id in (select object_id from staygrubby.image_reviews
   where state='pending' and attempts=3 and (lease_until is null or lease_until<=now()) order by object_id limit 25);
 with selected as (
  select r.object_id from staygrubby.image_reviews r join staygrubby.accounts a on a.id=r.account_id and a.status='active'
  where r.state='pending' and r.attempts<3 and r.next_attempt_at<=now()
   and (r.lease_until is null or r.lease_until<=now())
  order by r.next_attempt_at,r.object_id limit 5 for update of r skip locked
 ), claimed as (
  update staygrubby.image_reviews r set attempts=attempts+1,lease_id=gen_random_uuid(),lease_until=now()+interval '5 minutes'
   from selected s where r.object_id=s.object_id returning r.*
 )
 select coalesce(jsonb_agg(jsonb_build_object('objectID',r.object_id,'generation',r.generation,'leaseID',r.lease_id,
  'bucket',o.bucket_id,'path',o.name,'bytes',o.metadata->'size')),'[]'::jsonb) into result
 from claimed r join storage.objects o on o.id=r.object_id;
 return result;
end $$;
revoke all on function api.claim_image_reviews() from public,anon,authenticated;
grant execute on function api.claim_image_reviews() to service_role;

create function api.finish_image_review(object_id uuid,generation uuid,lease_id uuid,outcome text,sha256 text default null) returns boolean
language plpgsql security definer set search_path='' as $$
begin
 if outcome is null or outcome not in ('approved','review','rejected','unavailable')
  or (outcome<>'unavailable' and (sha256 is null or sha256 !~ '^[0-9a-f]{64}$'))
 then raise exception 'Invalid image verdict' using errcode='22023'; end if;
 update staygrubby.image_reviews r set
  state=case when outcome='unavailable' then case when attempts>=3 then 'review' else 'pending' end else outcome end,
  sha256=finish_image_review.sha256,provider=case when outcome='unavailable' then null else 'vision-v1' end,
  next_attempt_at=now()+interval '10 minutes',lease_id=null,lease_until=null,
  decided_at=case when outcome='unavailable' then null else now() end
 where r.object_id=finish_image_review.object_id and r.generation=finish_image_review.generation
  and r.lease_id=finish_image_review.lease_id and r.lease_until>now() and r.state='pending'
  and exists(select 1 from staygrubby.accounts a where a.id=r.account_id and a.status='active');
 return found;
end $$;
revoke all on function api.finish_image_review(uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function api.finish_image_review(uuid,uuid,uuid,text,text) to service_role;

create function api.image_moderation(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare reviewer uuid:=staygrubby.require_moderation_reviewer(); item staygrubby.image_reviews%rowtype; result jsonb;
begin
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024 then
  raise exception 'Invalid image review request' using errcode='22023'; end if;
 if action='queue' then
  select coalesce(jsonb_agg(card),'[]'::jsonb) into result from (
   select jsonb_build_object('objectID',r.object_id,'generation',r.generation,'state',r.state,'createdAt',r.created_at) card
   from staygrubby.image_reviews r where r.state in('review','rejected') and r.account_id<>reviewer
    and (payload->>'afterID' is null or r.object_id>(payload->>'afterID')::uuid)
   order by r.object_id limit 25
  ) page;
  return jsonb_build_object('images',result);
 end if;
 select * into item from staygrubby.image_reviews r
  where r.object_id=(payload->>'objectID')::uuid and r.account_id<>reviewer for update;
 if not found then raise exception 'Image unavailable' using errcode='42501'; end if;
 if action='inspect' then
  return (select jsonb_build_object('objectID',item.object_id,'generation',item.generation,'state',item.state,
   'accountID',item.account_id,'bucket',o.bucket_id,'path',o.name,'sha256',item.sha256)
   from storage.objects o where o.id=item.object_id);
 elsif action='resolve' then
  if item.generation is distinct from (payload->>'generation')::uuid
   then raise exception 'Image changed; reload' using errcode='PT409'; end if;
  if payload->>'decision' is null or payload->>'decision' not in ('approved','rejected')
   then raise exception 'Invalid image decision' using errcode='22023'; end if;
  if item.provider='manual' then
   if item.state=payload->>'decision' then return jsonb_build_object('state',item.state); end if;
   raise exception 'Image already resolved' using errcode='PT409';
  end if;
  if item.state not in ('review','rejected') or item.sha256 is null
   then raise exception 'Image needs a completed inspection' using errcode='PT409'; end if;
  update staygrubby.image_reviews set state=payload->>'decision',provider='manual',reviewed_by=reviewer,decided_at=now()
   where object_id=item.object_id;
  return jsonb_build_object('state',payload->>'decision');
 end if;
 raise exception 'Unknown image review action' using errcode='22023';
end $$;
revoke all on function api.image_moderation(text,jsonb) from public,anon,service_role;
grant execute on function api.image_moderation(text,jsonb) to authenticated;

notify pgrst,'reload schema';
commit;
-- Exact per-creator Dish identity for authorized shared cook cards.
-- Derived opaque key from random existing account/Dish UUIDs; no private UUID projection,
-- no table, content backfill, inference across creators, or routine write.
begin;
create function staygrubby.social_dish_key(post uuid) returns text
language sql stable security definer set search_path='' as $$
 select md5('staygrubby-social-dish-v1:'||p.author_id::text||':'||a.dish_id::text)
 from staygrubby.social_posts p join staygrubby.cooking_attempts a
 on a.account_id=p.author_id and a.id=p.source_attempt_id and a.deleted_at is null
 join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
 where p.id=post and p.deleted_at is null
$$;
revoke all on function staygrubby.social_dish_key(uuid) from public,anon,authenticated,service_role;
alter function staygrubby.social_post_card(uuid,uuid) rename to social_post_card_before_dish_key;
revoke all on function staygrubby.social_post_card_before_dish_key(uuid,uuid) from public,anon,authenticated,service_role;
create function staygrubby.social_post_card(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_dish_key(viewer,post);
begin
 if card is null then return null; end if;
 return card||jsonb_build_object('dishKey',staygrubby.social_dish_key(post));
end $$;
revoke all on function staygrubby.social_post_card(uuid,uuid) from public,anon,authenticated,service_role;

alter function staygrubby.social_feed(text,jsonb) rename to social_feed_before_dish_cooks;
revoke all on function staygrubby.social_feed_before_dish_cooks(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); source staygrubby.social_posts%rowtype;
 dish uuid; rows jsonb; ranked boolean:=payload->>'order'='highestRated';
begin
 if action is distinct from 'dish' then return staygrubby.social_feed_before_dish_cooks(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>2048
  or coalesce(payload->>'order','recent') not in ('recent','highestRated')
  or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null))
  or (ranked and payload->>'beforeID' is not null and payload->>'beforeScore' is null)
 then raise exception 'Invalid Dish page' using errcode='22023'; end if;
 select * into source from staygrubby.social_posts p
  where p.id=(payload->>'postID')::uuid and staygrubby.social_can_view(viewer,p.id);
 if source.id is null then raise exception 'Dish unavailable' using errcode='42501'; end if;
 select a.dish_id into dish from staygrubby.cooking_attempts a join staygrubby.dishes d
  on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
  where a.account_id=source.author_id and a.id=source.source_attempt_id and a.deleted_at is null;
 select coalesce(jsonb_agg(page.card order by page.score desc,page.created_at desc,page.id desc),'[]'::jsonb) into rows from (
  select p.id,p.created_at,case when ranked then coalesce(p.score_text::numeric,-1) else 0 end score,
   staygrubby.social_post_card(viewer,p.id) card
  from staygrubby.cooking_attempts a join staygrubby.social_posts p
   on p.author_id=a.account_id and p.source_attempt_id=a.id
  where a.account_id=source.author_id and a.dish_id=dish and a.deleted_at is null
   and p.id<>source.id and p.deleted_at is null and p.published and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeID' is null or
    (case when ranked then coalesce(p.score_text::numeric,-1) else 0 end,p.created_at,p.id) <
    (case when ranked then (payload->>'beforeScore')::numeric else 0 end,
     to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by score desc,p.created_at desc,p.id desc limit 25
 ) page;
 return jsonb_build_object('posts',rows);
end $$;
revoke all on function staygrubby.social_feed(text,jsonb) from public,anon;
grant execute on function staygrubby.social_feed(text,jsonb) to authenticated;
create or replace function api.social_feed(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_feed(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Zero-billing MVP: shared images require a named reviewer's explicit decision.
-- image_review_actions is canonical moderation evidence, normally 1-3 transitions
-- per shared original. Append only on an actual decision change, never on reads or
-- retries. Retain with the original; object/account erasure cascades the audit and
-- reviewer erasure detaches identity. No image bytes, private notes or event feed.
begin;
create table staygrubby.image_review_actions (
 id uuid primary key default gen_random_uuid(),
 object_id uuid not null references storage.objects(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 reviewer_id uuid references staygrubby.accounts(id) on delete set null,
 generation uuid not null,
 previous_state text not null,
 decision text not null check(decision in ('approved','rejected')),
 sha256 text check(sha256 ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default now()
);
create index image_review_actions_object on staygrubby.image_review_actions(object_id,created_at);
create index image_review_actions_owner on staygrubby.image_review_actions(account_id);
create index image_review_actions_reviewer on staygrubby.image_review_actions(reviewer_id) where reviewer_id is not null;
alter table staygrubby.image_review_actions enable row level security;
revoke all on staygrubby.image_review_actions from public,anon,authenticated,service_role;
alter table staygrubby.image_reviews drop constraint image_reviews_provider_check;
alter table staygrubby.image_reviews add constraint image_reviews_provider_check check(provider in ('vision-v1','validation-v1','manual'));

-- Withdrawn Recipe photos and retired post/profile originals never enter the
-- staff browser merely because an old technical review row remains.
create function staygrubby.image_review_eligible(object uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from storage.objects o join staygrubby.accounts a on split_part(o.name,'/',1)=a.id::text and a.status='active'
 where o.id=object and (
  (o.bucket_id='social-photos' and exists(select 1 from staygrubby.social_posts p where p.author_id=a.id and p.photo_path=o.name and p.deleted_at is null))
  or (o.bucket_id='profile-photos' and exists(select 1 from staygrubby.profiles p where p.account_id=a.id and p.deleted_at is null and o.name in(p.avatar_path,p.avatar_draft_path)))
  or (o.bucket_id='recipe-photos' and exists(select 1 from staygrubby.recipe_photos f where f.owner_id=a.id and f.path=o.name and (
   exists(select 1 from staygrubby.recipes r where r.owner_id=a.id and r.visibility='friends' and r.content->>'photoID'=f.id::text)
   or exists(select 1 from staygrubby.recipe_revisions v join staygrubby.post_recipes pr on pr.recipe_id=v.recipe_id and pr.recipe_revision=v.revision
    join staygrubby.social_posts p on p.id=pr.post_id and p.deleted_at is null where v.content->>'photoID'=f.id::text)
  )))
 ))
$$;
revoke all on function staygrubby.image_review_eligible(uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.review_image_allowed(bucket text,path text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if current_setting('storage.operation',true) is distinct from 'object.get_authenticated' then return false; end if;
 begin perform staygrubby.require_moderation_reviewer();
 exception when insufficient_privilege then return false; end;
 return exists(select 1 from storage.objects o join staygrubby.image_reviews r on r.object_id=o.id
  where o.bucket_id=bucket and o.name=path and staygrubby.image_review_eligible(o.id));
end $$;

-- Optional validation workers skip originals whose sharing intent was withdrawn.
do $eligibility$
declare body text:=pg_get_functiondef('api.claim_image_reviews()'::regprocedure);
 marker text:=$needle$where r.state='pending' and r.attempts<3$needle$;
begin
 if strpos(body,marker)=0 then raise exception 'Unexpected image worker predecessor'; end if;
 execute replace(body,marker,marker||' and staygrubby.image_review_eligible(r.object_id)');
end $eligibility$;

-- Recipe's historical owner-read helper allowed signing/listing. Require an
-- authenticated object operation even for owners; upload/delete SELECT remains.
alter function staygrubby.recipe_object_allowed(text,text,text) rename to recipe_object_before_manual_review;
revoke all on function staygrubby.recipe_object_before_manual_review(text,text,text) from public,anon,authenticated,service_role;
create function staygrubby.recipe_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if mode='read' and nullif(current_setting('storage.operation',true),'') is not null and not storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.upload','object.upload_update','object.delete','object.delete_many']) then return false; end if;
 return staygrubby.recipe_object_before_manual_review(bucket,path,mode);
end $$;
revoke all on function staygrubby.recipe_object_allowed(text,text,text) from public,anon;
grant execute on function staygrubby.recipe_object_allowed(text,text,text) to authenticated;
alter policy recipe_photo_read on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'read'));
alter policy recipe_photo_insert on storage.objects with check(staygrubby.recipe_object_allowed(bucket_id,name,'write'));
alter policy recipe_photo_delete on storage.objects using(staygrubby.recipe_object_allowed(bucket_id,name,'delete'));

-- The optional validator may only hold or reject bytes. A classifier result
-- cannot become approval under the manual MVP policy, including old workers.
alter function api.finish_image_review(uuid,uuid,uuid,text,text) rename to finish_image_review_before_manual;
revoke all on function api.finish_image_review_before_manual(uuid,uuid,uuid,text,text) from public,anon,authenticated,service_role;
alter function api.finish_image_review_before_manual(uuid,uuid,uuid,text,text) set schema staygrubby;
do $rebind$
begin
 execute replace(pg_get_functiondef('staygrubby.finish_image_review_before_manual(uuid,uuid,uuid,text,text)'::regprocedure),'finish_image_review.','finish_image_review_before_manual.');
end $rebind$;
create function api.finish_image_review(object_id uuid,generation uuid,lease_id uuid,outcome text,sha256 text default null) returns boolean
language plpgsql security definer set search_path='' as $$
declare changed boolean;
begin
 if not staygrubby.image_review_eligible(object_id) then return false; end if;
 changed:=staygrubby.finish_image_review_before_manual(object_id,generation,lease_id,case when outcome='approved' then 'review' else outcome end,sha256);
 if changed and outcome<>'unavailable' then
  update staygrubby.image_reviews r set provider='validation-v1' where r.object_id=finish_image_review.object_id;
 end if;
 return changed;
end $$;
revoke all on function api.finish_image_review(uuid,uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function api.finish_image_review(uuid,uuid,uuid,text,text) to service_role;

create or replace function api.image_moderation(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare reviewer uuid:=staygrubby.require_moderation_reviewer(); item staygrubby.image_reviews%rowtype;
 object storage.objects%rowtype; result jsonb; wanted text:=coalesce(payload->>'reviewState','pending'); decision text:=payload->>'decision'; digest text:=payload->>'photoHash';
begin
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024 then raise exception 'Invalid image review request' using errcode='22023'; end if;
 if action='capabilities' then return jsonb_build_object('reviewer',true); end if;
 if action='queue' then
  if wanted not in ('pending','approved','rejected') then raise exception 'Invalid review filter' using errcode='22023'; end if;
  select coalesce(jsonb_agg(card),'[]'::jsonb) into result from (
   select jsonb_build_object('objectID',r.object_id,'generation',r.generation,'state',r.state,'createdAt',extract(epoch from r.created_at),'bucket',o.bucket_id) card
   from staygrubby.image_reviews r join storage.objects o on o.id=r.object_id
   where (r.state=wanted or (wanted='pending' and r.state='review')) and staygrubby.image_review_eligible(o.id)
    and (payload->>'afterID' is null or r.object_id>(payload->>'afterID')::uuid)
   order by r.object_id limit 25
  ) page;
  return jsonb_build_object('images',result);
 end if;
 if action='inspect' then
  select jsonb_build_object('objectID',r.object_id,'generation',r.generation,'state',r.state,'bucket',o.bucket_id,'path',o.name,'sha256',r.sha256)
   into result from storage.objects o join staygrubby.image_reviews r on r.object_id=o.id
   where o.id=(payload->>'objectID')::uuid and staygrubby.image_review_eligible(o.id);
  if result is null then raise exception 'Image unavailable' using errcode='42501'; end if;
  return result;
 end if;
 -- Match Storage's object -> review row lock order so replacement and a staff
 -- decision serialize. The generation is rechecked after the object lock.
 select * into object from storage.objects o where o.id=(payload->>'objectID')::uuid for share;
 if object.id is null or not staygrubby.image_review_eligible(object.id) then raise exception 'Image unavailable' using errcode='42501'; end if;
 select * into item from staygrubby.image_reviews r where r.object_id=object.id for update;
 if not found then raise exception 'Image unavailable' using errcode='42501'; end if;
 if action='resolve' then
  if item.generation is distinct from (payload->>'generation')::uuid then raise exception 'Image changed; reload' using errcode='PT409'; end if;
  if decision is null or decision not in ('approved','rejected') then raise exception 'Invalid image decision' using errcode='22023'; end if;
  if digest is not null and digest !~ '^[0-9a-f]{64}$' then raise exception 'Invalid image hash' using errcode='22023'; end if;
  if item.state=decision and item.provider='manual' and item.sha256 is not distinct from digest then return jsonb_build_object('state',decision); end if;
  if item.state is distinct from payload->>'expectedState' then raise exception 'Image decision changed; reload' using errcode='PT409'; end if;
  if decision='approved' and (digest is null or object.metadata->>'mimetype' is distinct from 'image/jpeg' or coalesce((object.metadata->>'size')::bigint,0) not between 1 and 2097152) then raise exception 'Valid inspected JPEG required' using errcode='22023'; end if;
  insert into staygrubby.image_review_actions(object_id,account_id,reviewer_id,generation,previous_state,decision,sha256)
   values(item.object_id,item.account_id,reviewer,item.generation,item.state,decision,digest);
  update staygrubby.image_reviews set state=decision,sha256=digest,provider='manual',reviewed_by=reviewer,decided_at=now(),lease_id=null,lease_until=null where object_id=item.object_id;
  return jsonb_build_object('state',decision);
 end if;
 raise exception 'Unknown image review action' using errcode='22023';
end $$;
-- A fresh authenticated POST gates cache reuse without re-downloading bytes.
-- It reveals only permission for the supplied path and makes no durable write.
create function api.image_access(bucket text,path text) returns boolean
language plpgsql security definer set search_path='' as $$
declare previous text:=current_setting('storage.operation',true); allowed boolean;
begin
 if bucket is null or bucket not in ('social-photos','profile-photos','recipe-photos') or path is null or length(path)>100 then return false; end if;
 perform set_config('storage.operation','object.get_authenticated_info',true);
 allowed:=case bucket
  when 'social-photos' then staygrubby.social_object_allowed(bucket,path,'read')
  when 'profile-photos' then staygrubby.profile_object_allowed(bucket,path,'read')
  else staygrubby.recipe_object_allowed(bucket,path,'read') end;
 perform set_config('storage.operation',coalesce(previous,''),true);
 return coalesce(allowed,false);
end $$;
revoke all on function api.image_access(text,text) from public,anon,service_role;
grant execute on function api.image_access(text,text) to authenticated;

notify pgrst,'reload schema';
commit;
-- Report-based image moderation: no publication hold, classifier or queue writes.
-- No new tables or content backfill. Remove disposable approval/lease state only;
-- preserve image_review_actions as closed historical audit (no new writes), and
-- all original Storage objects, photo manifests, content and audience permissions.
begin;

create or replace function staygrubby.social_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if mode='read' and nullif(current_setting('storage.operation',true),'') is not null and not storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.upload','object.upload_update','object.delete','object.delete_many']) then return false; end if;
 return staygrubby.social_object_before_image_review(bucket,path,mode);
end $$;
create or replace function staygrubby.profile_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 if mode='read' and nullif(current_setting('storage.operation',true),'') is not null and not storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.upload','object.upload_update','object.delete','object.delete_many']) then return false; end if;
 return staygrubby.profile_object_before_image_review(bucket,path,mode);
end $$;
create or replace function staygrubby.recipe_object_allowed(bucket text,path text,mode text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
begin
 -- Preserve authenticated-only originals and internal Recipe descriptor calls.
 if mode='read' and nullif(current_setting('storage.operation',true),'') is not null and not storage.allow_any_operation(array['object.get_authenticated','object.get_authenticated_info','object.head_authenticated_info','object.info_authenticated','object.upload','object.upload_update','object.delete','object.delete_many']) then return false; end if;
 return staygrubby.recipe_object_before_image_review(bucket,path,mode);
end $$;

-- Staff may inspect the photo of an actual report, never browse private libraries.
-- Reporting did already authorize the exact subject/revision. Existing content
-- hide/dismiss decisions and their audit remain the only active review workflow.
create or replace function staygrubby.review_image_allowed(bucket text,path text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare reviewer uuid;
begin
 if current_setting('storage.operation',true) is distinct from 'object.get_authenticated' then return false; end if;
 begin reviewer:=staygrubby.require_moderation_reviewer();
 exception when insufficient_privilege then return false; end;
 return exists(select 1 from staygrubby.social_reports r
  where r.target_account_id<>reviewer and r.status in ('pending','reviewed')
   and split_part(path,'/',1)=r.target_account_id::text
   and ((bucket='social-photos' and r.target_type='post')
    or (bucket='profile-photos' and r.target_type='profile')
    or (bucket='recipe-photos' and r.target_type='recipe'))
   and staygrubby.moderation_subject(r)->>'photoPath'=path);
end $$;

drop trigger protect_screened_image on storage.objects;
drop trigger review_uploaded_image on storage.objects;
drop trigger review_shared_recipe_image on staygrubby.recipes;
drop trigger review_pinned_recipe_image on staygrubby.post_recipes;
drop function api.image_moderation(text,jsonb);
drop function api.claim_image_reviews();
drop function api.finish_image_review(uuid,uuid,uuid,text,text);
drop function staygrubby.finish_image_review_before_manual(uuid,uuid,uuid,text,text);
drop function staygrubby.protect_screened_image();
drop function staygrubby.queue_shared_image();
drop function staygrubby.request_image_review(text,text);
drop function staygrubby.image_approved(text,text);
drop function staygrubby.image_review_eligible(uuid);
drop function staygrubby.recipe_object_before_manual_review(text,text,text);
drop table staygrubby.image_reviews;
-- image_access remains the read-only ordinary-audience cache authorization seam.
notify pgrst,'reload schema';
commit;
-- Recipe share option integrity (November 18, 2026; split from
-- 20261118160000_dish_recipe_integrity on November 20 so that file can deploy alone).
-- `share_options` consulted the legacy `dish_recipes` family link before the Dish's
-- own Recipe, so a cook could offer another Dish's Recipe. Depends on
-- 20261117063020_dish_owned_recipe_share_options. Function body only; no table,
-- row or grant changes (growth: none).
begin;

-- Share options: the cook's exact snapshot, its exact link, then the Dish's own
-- Recipe. The legacy family link no longer decides.
do $apply$
declare body text:=pg_get_functiondef('staygrubby.owned_recipe_share_option(jsonb)'::regprocedure);
 legacy constant text:=$legacy$ if not historical and rid is null then
  select r.id,r.revision into rid,version from staygrubby.dish_recipes l
  join staygrubby.recipes r on r.id=l.recipe_id and r.owner_id=actor
  where l.account_id=actor and l.dish_id=attempt_dish;
 end if;
$legacy$;
begin
 if strpos(body,legacy)=0 then raise exception 'Unexpected share option predecessor'; end if;
 execute replace(body,legacy,'');
end $apply$;

notify pgrst,'reload schema';
commit;
-- One canonical public description per Cook, separate from private notes and Dish text.
-- Bounded canonical content: one nullable <=2000-scalar field on each existing Cook;
-- retained/erased with that Cook. NULL is unresolved legacy; '' is explicit clear.
-- No content backfill, caption overwrite, new table, event stream or publication.
-- One history index entry per existing post supports exact-Cook legacy reconciliation
-- and FK cleanup; it copies no text and follows the existing post retention.
-- Prerequisites: current text moderation and the complete accepted sync/migration chain.
begin;
do $prerequisite$
begin
 if to_regprocedure('staygrubby.check_public_text(text)') is null
  or to_regprocedure('staygrubby.moderation_subject(staygrubby.social_reports)') is null then
  raise exception 'Apply the approved pending text/moderation chain before Cook descriptions';
 end if;
end $prerequisite$;
alter table staygrubby.cooking_attempts add column public_description text
 check(public_description is null or (char_length(public_description)<=2000
  and regexp_replace(public_description,E'[\n\r\t]','','g') !~ '[[:cntrl:]]'));

create index social_post_cook_history on staygrubby.social_posts(author_id,source_attempt_id,created_at desc,id desc);

-- Add to the existing atomic upsert/export; omitted/null old-client fields preserve
-- canonical text. Keep the ranking guard, graph integrity and receipt chain intact.
do $sync$
declare body text:=pg_get_functiondef('staygrubby.apply_cooking_operation_model_legacy(jsonb)'::regprocedure);
 opened text:=pg_get_functiondef('staygrubby.open_account_library()'::regprocedure);
 columns text:='created_at_ref,updated_at_ref,is_legacy_import)';
 vals text:=$v$(data->>'isLegacyImport')::boolean)$v$;
 updates text:='is_legacy_import=excluded.is_legacy_import';
 oldtuple text:='current.updated_at_ref,current.is_legacy_import) is distinct from';
 newtuple text:='excluded.updated_at_ref,excluded.is_legacy_import);';
 marker text:=$m$  when 'attempt' then
$m$;
 export text:=$e$'isLegacyImport',r.is_legacy_import,'dishID',r.dish_id$e$;
begin
 if strpos(body,columns)=0 or strpos(body,vals)=0 or strpos(body,updates)=0 or strpos(body,oldtuple)=0
  or strpos(body,newtuple)=0 or strpos(body,marker)=0 or strpos(opened,export)=0 then raise exception 'Unexpected Cook description sync predecessor'; end if;
 body:=replace(body,marker,marker||$guard$
   if data ? 'publicDescription' and jsonb_typeof(data->'publicDescription') not in ('string','null')
   then raise exception 'Invalid Cook description' using errcode='22023'; end if;$guard$);
 body:=replace(body,columns,'created_at_ref,updated_at_ref,is_legacy_import,public_description)');
 body:=replace(body,vals,$v$(data->>'isLegacyImport')::boolean,data->>'publicDescription')$v$);
 body:=replace(body,updates,updates||',public_description=coalesce(excluded.public_description,current.public_description)');
 body:=replace(body,oldtuple,'current.updated_at_ref,current.is_legacy_import,current.public_description) is distinct from');
 body:=replace(body,newtuple,'excluded.updated_at_ref,excluded.is_legacy_import,coalesce(excluded.public_description,current.public_description));');
 execute body;
 execute replace(opened,export,$e$'isLegacyImport',r.is_legacy_import,'publicDescription',r.public_description,'dishID',r.dish_id$e$);
end $sync$;

-- Read-only capability metadata piggybacks on the existing account/revision probe.
-- No authentication, identity creation or account state behavior changes.
do $capability$
declare body text:=pg_get_functiondef('staygrubby.provision_account()'::regprocedure);
 marker text:=$m$'sync_revision',revision,'library_state',$m$;
begin
 if strpos(body,marker)=0 then raise exception 'Unexpected account capability predecessor'; end if;
 execute replace(body,marker,$m$'sync_revision',revision,'cook_description_version',1,'library_state',$m$);
end $capability$;

-- Reuse the existing per-card post lookup with an indexed Cook join. No extra
-- client request per card and no post-caption update/fanout on Cook edits.
do $projection$
declare body text:=pg_get_functiondef('staygrubby.social_post_card_before_recipe_sharing(uuid,uuid)'::regprocedure);
 marker text:='select * into p from staygrubby.social_posts where id=post;';
begin
 if strpos(body,marker)=0 or strpos(body,'return card||jsonb_build_object(')=0 then raise exception 'Unexpected caption projection predecessor'; end if;
 body:=replace(body,marker,$join$
 select (jsonb_populate_record(s,jsonb_build_object('post_description',nullif(coalesce(c.public_description,s.post_description),'')))).*
 into p from staygrubby.social_posts s left join staygrubby.cooking_attempts c
  on c.account_id=s.author_id and c.id=s.source_attempt_id and c.deleted_at is null
 where s.id=post;$join$);
 execute replace(body,'return card||jsonb_build_object(',
  'return card||case when viewer=p.author_id then jsonb_build_object(''sourceAttemptID'',p.source_attempt_id) else ''{}''::jsonb end||jsonb_build_object(');
end $projection$;

-- Staff must see the same current public caption that a reporter can see.
do $staff$
declare body text:=pg_get_functiondef('staygrubby.moderation_subject(staygrubby.social_reports)'::regprocedure);
begin
 if strpos(body,'p.post_description')=0 or strpos(body,'from staygrubby.social_posts p where')=0 then raise exception 'Unexpected moderation caption predecessor'; end if;
 body:=replace(body,'p.post_description', 'nullif(coalesce(c.public_description,p.post_description),'''')');
 execute replace(body,'from staygrubby.social_posts p where',
 'from staygrubby.social_posts p left join staygrubby.cooking_attempts c on c.account_id=p.author_id and c.id=p.source_attempt_id and c.deleted_at is null where');
end $staff$;

-- Text protections apply both when a shared Cook changes and when a draft is
-- published/restored. Private notes are never consulted or projected.
create function staygrubby.screen_cook_description() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if tg_table_name='cooking_attempts' then
  if new.deleted_at is null and exists(select 1 from staygrubby.social_posts p where p.author_id=new.account_id
   and p.source_attempt_id=new.id and p.deleted_at is null and p.published and p.moderation_state='active') then
   perform staygrubby.check_public_text(new.public_description);
  end if;
 elsif new.deleted_at is null and new.moderation_state='active' then
  perform staygrubby.check_public_text(c.public_description) from staygrubby.cooking_attempts c
   where c.account_id=new.author_id and c.id=new.source_attempt_id and c.deleted_at is null;
 end if;
 return new;
end $$;
revoke all on function staygrubby.screen_cook_description() from public,anon,authenticated,service_role;
create trigger screen_shared_cook_description before insert or update of public_description on staygrubby.cooking_attempts
 for each row execute function staygrubby.screen_cook_description();
create trigger screen_post_cook_description before insert or update of published,moderation_state on staygrubby.social_posts
 for each row execute function staygrubby.screen_cook_description();

-- Existing explicit post editors remain compatible, but now change only that
-- exact Cook. Original captions remain immutable legacy evidence. The account
-- lock/revision integrates edits into cross-device restore and rejects stale sync.
alter function staygrubby.social_content(text,jsonb) rename to social_content_before_cook_description;
revoke all on function staygrubby.social_content_before_cook_description(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_content(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; cook uuid; pid uuid; description text; current_text text; legacy_text text; result jsonb; existed boolean; changed boolean:=false;
begin
 if action is null then raise exception 'Invalid social action' using errcode='22023'; end if;
 if action not in ('prepare','editDescription') then return staygrubby.social_content_before_cook_description(action,payload); end if;
 owner:=staygrubby.social_actor();
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>20480
  or (payload ? 'postDescription' and jsonb_typeof(payload->'postDescription') not in ('string','null'))
  or (payload ? 'expectedDescription' and jsonb_typeof(payload->'expectedDescription') not in ('string','null'))
 then raise exception 'Invalid Cook description request' using errcode='22023'; end if;
 if action='prepare' then
  cook:=(payload->>'attemptID')::uuid;
  perform pg_advisory_xact_lock(hashtextextended('staygrubby:post-source:'||owner::text||':'||coalesce(cook::text,''),0));
 else
  pid:=(payload->>'postID')::uuid;
  select source_attempt_id,post_description into cook,legacy_text from staygrubby.social_posts where id=pid and author_id=owner
   and deleted_at is null and published and moderation_state='active';
  if not found or cook is null or not payload ? 'postDescription' then raise exception 'Post unavailable' using errcode='42501'; end if;
 end if;
 perform 1 from staygrubby.accounts where id=owner and status='active' for update;
 perform staygrubby.social_actor();
 select public_description into current_text from staygrubby.cooking_attempts where account_id=owner and id=cook and deleted_at is null;
 if not found then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=cook and deleted_at is null) into existed;
 if payload ? 'postDescription' and (action='editDescription' or (not existed and current_text is null)) then
  description:=btrim(coalesce(payload->>'postDescription',''),E' \t\n\r');
  if char_length(description)>2000 or regexp_replace(description,E'[\n\r\t]','','g') ~ '[[:cntrl:]]' then raise exception 'Invalid Cook description' using errcode='22023'; end if;
  -- An old editor resaving an unchanged legacy caption is not an owner conflict
  -- decision. Leave it unresolved and avoid an otherwise unnecessary write.
  if action='editDescription' and current_text is null and not payload ? 'expectedDescription'
   and description=btrim(coalesce(legacy_text,''),E' \t\n\r') then
   return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid)));
  end if;
  if payload ? 'expectedDescription' and current_text is distinct from payload->>'expectedDescription' and current_text is distinct from description
   then raise exception 'Cook description changed; reload' using errcode='PT409'; end if;
  if action='prepare' then perform staygrubby.check_public_text(description); end if;
  update staygrubby.cooking_attempts set public_description=description,updated_at_ref=extract(epoch from clock_timestamp())-978307200
   where account_id=owner and id=cook and deleted_at is null and public_description is distinct from description;
  changed:=found;
 end if;
 if action='prepare' then result:=staygrubby.social_content_before_cook_description(action,payload-'postDescription');
 else result:=jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(owner,pid))); end if;
 if changed then update staygrubby.accounts set sync_revision=sync_revision+1 where id=owner; end if;
 return result;
end $$;
revoke all on function staygrubby.social_content(text,jsonb) from public,anon,service_role;
grant execute on function staygrubby.social_content(text,jsonb) to authenticated;

-- Owner-only, bounded reconciliation read. Never selects private notes or writes
-- a guessed canonical value. A legacy active caption (including blank) remains
-- the display fallback; otherwise the legacy Dish text is available to its owner.
create function api.cook_description(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare owner uuid:=staygrubby.media_owner(); cook staygrubby.cooking_attempts%rowtype; dish_text text; active_caption text; active_post uuid; legacy jsonb; more boolean; needs boolean;
begin
 if owner is null or action is distinct from 'get' or payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024
 then raise exception 'Cook description unavailable' using errcode='42501'; end if;
 select * into cook from staygrubby.cooking_attempts where account_id=owner and id=(payload->>'attemptID')::uuid and deleted_at is null;
 if not found then raise exception 'Cook unavailable' using errcode='42501'; end if;
 select public_description into dish_text from staygrubby.dishes where account_id=owner and id=cook.dish_id and deleted_at is null;
 select id,post_description into active_post,active_caption from staygrubby.social_posts
  where author_id=owner and source_attempt_id=cook.id and deleted_at is null order by created_at desc,id desc limit 1;
 select coalesce(jsonb_agg(row.card order by row.created_at desc,row.id desc),'[]'::jsonb) into legacy from
  (select p.id,p.created_at,jsonb_build_object('postID',p.id,'postDescription',p.post_description,'retired',p.deleted_at is not null) card
   from staygrubby.social_posts p where p.author_id=owner and p.source_attempt_id=cook.id order by p.created_at desc,p.id desc limit 25) row;
 select exists(select 1 from staygrubby.social_posts where author_id=owner and source_attempt_id=cook.id offset 25 limit 1) into more;
 select count(distinct value)>1 into needs from (
  select coalesce(nullif(btrim(dish_text),''),'') value
  union all select coalesce(nullif(btrim(p.post_description),''),'') from staygrubby.social_posts p where p.author_id=owner and p.source_attempt_id=cook.id
 ) variants;
 return jsonb_build_object('attemptID',cook.id,'publicDescription',cook.public_description,
  'effectiveDescription',case when cook.public_description is not null then nullif(cook.public_description,'') when active_post is not null then active_caption else dish_text end,
  'legacyDishDescription',dish_text,'legacyPosts',legacy,'hasMoreLegacyPosts',more,'needsReview',cook.public_description is null and needs);
end $$;
revoke all on function api.cook_description(text,jsonb) from public,anon,service_role;
grant execute on function api.cook_description(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Correct reported-original GET authorization for Supabase Storage operation prefixes.
-- No new records, tables, grants, roles, retention, backfill or Storage mutations.
-- Keep the existing report-only evidence scope and owner/peer privacy boundaries.
begin;
create or replace function staygrubby.review_image_allowed(bucket text,path text) returns boolean
language plpgsql volatile security definer set search_path='' as $$
declare reviewer uuid;
begin
 if not storage.allow_any_operation(array['object.get_authenticated']) then return false; end if;
 begin reviewer:=staygrubby.require_moderation_reviewer();
 exception when insufficient_privilege then return false; end;
 return exists(select 1 from staygrubby.social_reports r
  where r.target_account_id<>reviewer and r.status in ('pending','reviewed')
   and split_part(path,'/',1)=r.target_account_id::text
   and ((bucket='social-photos' and r.target_type='post')
    or (bucket='profile-photos' and r.target_type='profile')
    or (bucket='recipe-photos' and r.target_type='recipe'))
   and staygrubby.moderation_subject(r)->>'photoPath'=path);
end $$;
commit;
-- Operational staff authorization: <= one membership per staff account.
-- Audit: one row per explicit role change; no read telemetry or copied content.
-- Retain audit outcomes; account erasure nulls personal account references.
-- No enrollment, content backfill, new accounts or automatic production activation.
begin;
alter table staygrubby.moderation_reviewers add column role text not null default 'moderator'
 check(role in ('admin','moderator'));
create table staygrubby.staff_role_audit (
 id bigint generated always as identity primary key,
 operation_id uuid unique,
 actor_id uuid references staygrubby.accounts(id) on delete set null,
 subject_id uuid references staygrubby.accounts(id) on delete set null,
 previous_role text, new_role text,
 reason text not null check(length(reason) between 1 and 300),
 operator_session text not null,
 created_at timestamptz not null default now()
);
alter table staygrubby.staff_role_audit enable row level security;
revoke all on staygrubby.staff_role_audit from public,anon,authenticated,service_role;

create function staygrubby.staff_role_guard() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 perform pg_advisory_xact_lock(hashtextextended('staygrubby:staff-roles',0));
 if TG_OP in ('UPDATE','DELETE') and OLD.role='admin'
   and (TG_OP='DELETE' or NEW.role<>'admin')
   and not exists(select 1 from staygrubby.moderation_reviewers r join staygrubby.accounts a on a.id=r.account_id
     where r.role='admin' and r.account_id<>OLD.account_id and a.status='active') then
  -- Only the established deliberate erasure flow may remove a last admin.
  if TG_OP<>'DELETE' or exists(select 1 from staygrubby.accounts where id=OLD.account_id)
   or not exists(select 1 from staygrubby.account_deletion_jobs where account_id=OLD.account_id and state='storage_cleared')
  then raise exception 'Last admin must be retained' using errcode='PT409'; end if;
 end if;
 if TG_OP='DELETE' then return OLD; end if;
 if TG_OP='UPDATE' and NEW.account_id<>OLD.account_id then
  raise exception 'Staff identity is immutable' using errcode='22023'; end if;
 return NEW;
end $$;
create trigger staff_role_guard before insert or update or delete on staygrubby.moderation_reviewers
 for each row execute function staygrubby.staff_role_guard();

create function staygrubby.record_staff_role_change() returns trigger
language plpgsql security definer set search_path='' as $$
declare subject uuid; actor uuid; old_role text; next_role text;
begin
 if TG_OP<>'INSERT' then subject:=OLD.account_id; old_role:=OLD.role; end if;
 if TG_OP<>'DELETE' then subject:=NEW.account_id; next_role:=NEW.role; end if;
 if old_role is not distinct from next_role then return null; end if;
 select l.account_id into actor from staygrubby.auth_account_links l where l.auth_user_id=auth.uid();
 if not exists(select 1 from staygrubby.accounts where id=subject) then subject:=null; end if;
 insert into staygrubby.staff_role_audit(operation_id,actor_id,subject_id,previous_role,new_role,reason,operator_session)
 values(nullif(current_setting('staygrubby.staff_operation',true),'')::uuid,actor,subject,old_role,next_role,
  coalesce(nullif(current_setting('staygrubby.staff_reason',true),''),'Account erasure or authenticated operator change'),session_user);
 return null;
end $$;
create trigger record_staff_role_change after insert or update or delete on staygrubby.moderation_reviewers
 for each row execute function staygrubby.record_staff_role_change();
revoke all on function staygrubby.staff_role_guard(),staygrubby.record_staff_role_change() from public,anon,authenticated,service_role;

create function staygrubby.staff_roles(action text,payload jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); target uuid; wanted text; previous text;
 op uuid; why text; receipt staygrubby.staff_role_audit%rowtype; result jsonb;
begin
 -- Match account-erasure lock order: target account before staff authorization.
 if action in ('assign','remove') then
  if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024 then
   raise exception 'Invalid role request' using errcode='22023'; end if;
  target:=(payload->>'accountID')::uuid;
 end if;
 -- Lock both audit-FK parents before the global guard, in deterministic order.
 perform 1 from staygrubby.accounts where id in(actor,target) order by id for share;
 perform pg_advisory_xact_lock(hashtextextended('staygrubby:staff-roles',0));
 if not exists(select 1 from staygrubby.moderation_reviewers r join staygrubby.accounts a on a.id=r.account_id where r.account_id=actor and r.role='admin' and a.status='active')
 then raise exception 'Admin required' using errcode='42501'; end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>1024
 then raise exception 'Invalid role request' using errcode='22023'; end if;
 if action='list' then
  select coalesce(jsonb_agg(jsonb_build_object('accountID',r.account_id,'role',r.role) order by r.account_id),'[]') into result
   from (select account_id,role from staygrubby.moderation_reviewers order by account_id limit 100) r;
  return jsonb_build_object('staff',result);
 end if;
 if action is null or action not in ('assign','remove') or not(payload ? 'expectedRole')
 then raise exception 'Invalid role action' using errcode='22023'; end if;
 target:=(payload->>'accountID')::uuid; op:=(payload->>'operationID')::uuid;
 why:=btrim(payload->>'reason'); wanted:=case when action='remove' then null else payload->>'role' end;
 if target is null or op is null or why is null or length(why) not between 1 and 300
  or (action='assign' and (wanted is null or wanted not in ('admin','moderator')))
 then raise exception 'Invalid role change' using errcode='22023'; end if;
 select * into receipt from staygrubby.staff_role_audit where operation_id=op;
 if found then
  if receipt.actor_id is distinct from actor or receipt.subject_id is distinct from target
    or receipt.new_role is distinct from wanted or receipt.previous_role is distinct from payload->>'expectedRole' or receipt.reason<>why
  then raise exception 'Operation conflicts' using errcode='PT409'; end if;
  return jsonb_build_object('operationID',op,'role',wanted);
 end if;
 perform 1 from staygrubby.accounts where id=target and status='active' for share;
 if not found then raise exception 'Account unavailable' using errcode='42501'; end if;
 select role into previous from staygrubby.moderation_reviewers where account_id=target;
 if previous is distinct from payload->>'expectedRole' then raise exception 'Reload staff role' using errcode='PT409'; end if;
 perform set_config('staygrubby.staff_reason',why,true); perform set_config('staygrubby.staff_operation',op::text,true);
 if wanted is null then delete from staygrubby.moderation_reviewers where account_id=target;
 else insert into staygrubby.moderation_reviewers(account_id,role) values(target,wanted)
  on conflict(account_id) do update set role=excluded.role where moderation_reviewers.role<>excluded.role; end if;
 perform set_config('staygrubby.staff_reason','',true); perform set_config('staygrubby.staff_operation','',true);
 return jsonb_build_object('operationID',op,'role',wanted);
end $$;
revoke all on function staygrubby.staff_roles(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.staff_roles(text,jsonb) to authenticated;
create function api.staff_roles(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql security invoker set search_path='' as $$select staygrubby.staff_roles(action,payload)$$;
revoke all on function api.staff_roles(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.staff_roles(text,jsonb) to authenticated;
-- Existing moderation_review and reported-image access retain self-case exclusion.
-- First/recovery admin enrollment is an approved database-operator transaction,
-- never a public bootstrap endpoint. The same guard and audit triggers apply.
notify pgrst,'reload schema';
commit;
-- Read-only own-role projection for the gated native moderation interface.
-- No tables, enrollment, audit writes, content mutation or additional visibility.
begin;
create function staygrubby.staff_status(action text,payload jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid := staygrubby.social_actor(); staff_role text;
begin
 if action is distinct from 'me' or payload is distinct from '{}'::jsonb then
  raise exception 'Invalid staff status request' using errcode='22023'; end if;
 select role into staff_role from staygrubby.moderation_reviewers where account_id=actor;
 return jsonb_build_object('role',staff_role);
end $$;
revoke all on function staygrubby.staff_status(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.staff_status(text,jsonb) to authenticated;
create function api.staff_status(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$select staygrubby.staff_status(action,payload)$$;
revoke all on function api.staff_status(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.staff_status(text,jsonb) to authenticated;
-- Deliver only this existing gate to current staff; other flags are unchanged.
-- This migration does not insert/enable flags or enroll anyone.
create or replace function staygrubby.feature_flag_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor();
begin
 if action is distinct from 'get' or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024 then
  raise exception 'Invalid request' using errcode='22023';
 end if;
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501';
 end if;
 return jsonb_build_object('enabled',coalesce((select jsonb_agg(f.key order by f.key) from staygrubby.feature_flags f
  where f.enabled and f.audience='everyone'
   and (f.key<>'staff_moderation' or exists(select 1 from staygrubby.moderation_reviewers r where r.account_id=actor))),'[]'::jsonb));
end $$;
notify pgrst,'reload schema';
commit;
-- Love It: fourth first-impression reaction (owner, November 24, 2026). Same presentation transform as
-- ScoreCalibration.swift version 2. No table, column, grant, ranking, evidence or snapshot change;
-- growth: none. Replaces only the pure helper used for genuinely new social snapshots; existing
-- social snapshots keep their stored score text.
-- Reaction precedence (mirrors the client): `semanticReaction` while scoreCalibrationVersion >= 2,
-- else `latestSemanticReaction`, else `initialSemanticReaction`, else `initialReaction`, else the
-- legacy 1-10 mapping. Builds up to 1.0 (9) write Love It nowhere; new builds also write Liked it
-- into the original fields, so before this migration a Love It cook already scores in the Liked band.
begin;
create or replace function staygrubby.calibrated_cooking_score(strength double precision,diagnostics bytea) returns double precision
language plpgsql immutable security invoker set search_path='' as $$
declare record jsonb; reaction text; x double precision; lo double precision:=1; span double precision:=9; e double precision;
 known constant text[]:=array['Loved it','Liked it','It was fine','Didn''t like it'];
begin
 begin record:=convert_from(diagnostics,'UTF8')::jsonb;
 exception when others then record:=null; end;
 if jsonb_typeof(record)='object' then
  if jsonb_typeof(record->'scoreCalibrationVersion')='number' and (record->>'scoreCalibrationVersion') ~ '^[0-9]+$'
     and (record->>'scoreCalibrationVersion')::numeric>=2 and jsonb_typeof(record->'semanticReaction')='string'
     and record->>'semanticReaction'=any(known) then reaction:=record->>'semanticReaction';
  elsif jsonb_typeof(record->'latestSemanticReaction')='string' and record->>'latestSemanticReaction'=any(known) then reaction:=record->>'latestSemanticReaction';
  elsif jsonb_typeof(record->'initialSemanticReaction')='string' and record->>'initialSemanticReaction'=any(known) then reaction:=record->>'initialSemanticReaction';
  elsif jsonb_typeof(record->'initialReaction')='string' and record->>'initialReaction'=any(known) then reaction:=record->>'initialReaction';
  end if;
 end if;
 if strength is null or strength in ('Infinity'::float8,'-Infinity'::float8,'NaN'::float8) then strength:=0; end if;
 x:=strength/2;
 if reaction='Loved it' then lo:=7; span:=3; x:=strength/1.6+0.4;
 elsif reaction='Liked it' then lo:=7; span:=3; x:=strength/1.6-0.4;
 elsif reaction='It was fine' then lo:=4.8; span:=3; x:=strength/1.6;
 elsif reaction='Didn''t like it' then lo:=1; span:=4.8; x:=strength/1.6;
 end if;
 -- Stable sigmoid, matching the client without exponential overflow.
 e:=exp(-least(abs(x),700));
 return lo+span*(case when x>=0 then 1/(1+e) else e/(1+e) end);
end $$;
revoke all on function staygrubby.calibrated_cooking_score(double precision,bytea) from public,anon,authenticated;
commit;
-- Sous Remakes (owner, November 28, 2026): how often other people cooked and saved their own version of
-- the caller's creations. Read-only and computed on demand from existing provenance; no table, column
-- or write is added (growth: one index on an existing table). Counts only the caller's own creations.
-- A remake is a completed, non-deleted cook by another active account, linked to the caller through:
--   * cooking_origins kind 'recreated' with creator_id = caller (Make My Version from a post), or
--   * recipe_cooks on a Recipe the caller owns, or on a private copy of it (recipe_forks.source_owner_id).
-- Every saved cook in the remaker's Dish that came from the caller's creation counts, so Cook Again on a
-- remake counts individually (cooking_origins allows one origin per person per post). One cook linked
-- several ways counts once (distinct account + attempt). `cooks` is the distinct-people figure kept for
-- future analytics (not shown in V1).
-- Blocks in either direction exclude a cook. Never raises 40001/40P01.
begin;
create index if not exists recipe_forks_source_owner on staygrubby.recipe_forks(source_owner_id);

create function staygrubby.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); target uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action not in ('mine','dish','recipe') or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 if action='dish' then
  begin target:=(payload->>'dishID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=target) then
   raise exception 'Dish unavailable' using errcode='42501'; end if;
 elsif action='recipe' then
  begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.id=target) then
   raise exception 'Recipe unavailable' using errcode='42501'; end if;
 elsif payload is distinct from '{}'::jsonb then
  raise exception 'Invalid request' using errcode='22023';
 end if;

 with links as (
  -- Make My Version from one of the caller's posts.
  select o.account_id cook, o.attempt_id, src.dish_id source_dish, pr.recipe_id source_recipe
  from staygrubby.cooking_origins o
  left join staygrubby.social_posts p on p.id=o.post_id
  left join staygrubby.cooking_attempts src on src.account_id=actor and src.id=p.source_attempt_id
  left join staygrubby.post_recipes pr on pr.post_id=o.post_id
  where o.creator_id=actor and o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null
  union all
  -- Cooked from the caller's Recipe.
  select rc.account_id, rc.attempt_id, r.dish_id, r.id
  from staygrubby.recipes r join staygrubby.recipe_cooks rc on rc.recipe_id=r.id
  where r.owner_id=actor and rc.completed_at is not null and rc.attempt_id is not null
  union all
  -- Cooked from a private copy of the caller's Recipe.
  select rc.account_id, rc.attempt_id, src.dish_id, f.source_recipe_id
  from staygrubby.recipe_forks f join staygrubby.recipe_cooks rc on rc.recipe_id=f.recipe_id
  left join staygrubby.recipes src on src.id=f.source_recipe_id
  where f.source_owner_id=actor and rc.completed_at is not null and rc.attempt_id is not null
 ), eligible as (
  select distinct l.cook, c.id attempt_id from links l
  join staygrubby.accounts a on a.id=l.cook and a.status='active'
  join staygrubby.cooking_attempts linked on linked.account_id=l.cook and linked.id=l.attempt_id
  join staygrubby.cooking_attempts c on c.account_id=l.cook and c.dish_id=linked.dish_id and c.deleted_at is null
  where l.cook<>actor
   and (action='mine' or (action='dish' and l.source_dish=target) or (action='recipe' and l.source_recipe=target))
   and not exists(select 1 from staygrubby.social_blocks b
     where (b.blocker_id=actor and b.blocked_id=l.cook) or (b.blocker_id=l.cook and b.blocked_id=actor))
 )
 select jsonb_build_object('remakes',count(*),'cooks',count(distinct cook)) into result from eligible;
 return result;
end $$;
revoke all on function staygrubby.sous_remakes(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.sous_remakes(text,jsonb) to authenticated;
create function api.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$select staygrubby.sous_remakes(action,payload)$$;
revoke all on function api.sous_remakes(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.sous_remakes(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Sous Remakes Recipe attribution (owner verification, November 29, 2026). A Make My Version remake is
-- credited to a Recipe only through the Recipe cook it actually reserved (`recipe_cooks`, created by
-- `social_cooking recreate` when the post carried a shared Recipe). Previously the post's *current*
-- Recipe link (`post_recipes`) was also read, so a Recipe attached to a post after someone remade it —
-- by ⋯ › Recipe Sharing or automatic post Recipes — was wrongly credited with that earlier remake.
-- Creator and Dish counts are unchanged. Read-only function replacement: no table, column, index or
-- write (growth: none). Grants, owner, SECURITY DEFINER and search_path are unchanged. Never raises 40001/40P01.
begin;
create or replace function staygrubby.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); target uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action not in ('mine','dish','recipe') or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 if action='dish' then
  begin target:=(payload->>'dishID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=target) then
   raise exception 'Dish unavailable' using errcode='42501'; end if;
 elsif action='recipe' then
  begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.id=target) then
   raise exception 'Recipe unavailable' using errcode='42501'; end if;
 elsif payload is distinct from '{}'::jsonb then
  raise exception 'Invalid request' using errcode='22023';
 end if;

 with links as (
  -- Make My Version from one of the caller's posts.
  select o.account_id cook, o.attempt_id, src.dish_id source_dish, null::uuid source_recipe
  from staygrubby.cooking_origins o
  left join staygrubby.social_posts p on p.id=o.post_id
  left join staygrubby.cooking_attempts src on src.account_id=actor and src.id=p.source_attempt_id
  where o.creator_id=actor and o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null
  union all
  -- Cooked from the caller's Recipe.
  select rc.account_id, rc.attempt_id, r.dish_id, r.id
  from staygrubby.recipes r join staygrubby.recipe_cooks rc on rc.recipe_id=r.id
  where r.owner_id=actor and rc.completed_at is not null and rc.attempt_id is not null
  union all
  -- Cooked from a private copy of the caller's Recipe.
  select rc.account_id, rc.attempt_id, src.dish_id, f.source_recipe_id
  from staygrubby.recipe_forks f join staygrubby.recipe_cooks rc on rc.recipe_id=f.recipe_id
  left join staygrubby.recipes src on src.id=f.source_recipe_id
  where f.source_owner_id=actor and rc.completed_at is not null and rc.attempt_id is not null
 ), eligible as (
  select distinct l.cook, c.id attempt_id from links l
  join staygrubby.accounts a on a.id=l.cook and a.status='active'
  join staygrubby.cooking_attempts linked on linked.account_id=l.cook and linked.id=l.attempt_id
  join staygrubby.cooking_attempts c on c.account_id=l.cook and c.dish_id=linked.dish_id and c.deleted_at is null
  where l.cook<>actor
   and (action='mine' or (action='dish' and l.source_dish=target) or (action='recipe' and l.source_recipe=target))
   and not exists(select 1 from staygrubby.social_blocks b
     where (b.blocker_id=actor and b.blocked_id=l.cook) or (b.blocker_id=l.cook and b.blocked_id=actor))
 )
 select jsonb_build_object('remakes',count(*),'cooks',count(distinct cook)) into result from eligible;
 return result;
end $$;
revoke all on function staygrubby.sous_remakes(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.sous_remakes(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Sous Remakes on The Pass (Unified Recipe, Dish, Cook & The Pass design, December 9, 2026). Adds a read-only
-- `post` action: anyone who can view a post (`social_can_view`: its author, or an active Sous Chef who is not
-- blocked) reads how many Sous Remakes that post's Dish has, counted exactly as the creator's own `dish` count
-- (same links, completion, deletion, active-account and block rules, one cook counted once). Only the
-- aggregate count is returned: no remaker identities, scores or cooking history. The existing `mine`, `dish`
-- and `recipe` actions are unchanged except that the creator is now a variable (the caller for those actions).
-- Read-only function replacement: no table, column, index or write (growth: none). Grants, owner,
-- SECURITY DEFINER and search_path are unchanged. Never raises 40001/40P01.
begin;
create or replace function staygrubby.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); creator uuid; target uuid; post uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action not in ('mine','dish','recipe','post') or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 creator:=actor;
 if action='dish' then
  begin target:=(payload->>'dishID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=target) then
   raise exception 'Dish unavailable' using errcode='42501'; end if;
 elsif action='recipe' then
  begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.id=target) then
   raise exception 'Recipe unavailable' using errcode='42501'; end if;
 elsif action='post' then
  begin post:=(payload->>'postID')::uuid; exception when others then post:=null; end;
  if post is null or not staygrubby.social_can_view(actor,post) then
   raise exception 'Post unavailable' using errcode='42501'; end if;
  -- The post's own Dish, through its source cook; a post without a source cook has no Dish to count.
  select p.author_id,src.dish_id into creator,target from staygrubby.social_posts p
  left join staygrubby.cooking_attempts src on src.account_id=p.author_id and src.id=p.source_attempt_id
  where p.id=post;
  if target is null then return jsonb_build_object('remakes',0,'cooks',0); end if;
  action:='dish';
 elsif payload is distinct from '{}'::jsonb then
  raise exception 'Invalid request' using errcode='22023';
 end if;

 with links as (
  -- Make My Version from one of the creator's posts.
  select o.account_id cook, o.attempt_id, src.dish_id source_dish, null::uuid source_recipe
  from staygrubby.cooking_origins o
  left join staygrubby.social_posts p on p.id=o.post_id
  left join staygrubby.cooking_attempts src on src.account_id=creator and src.id=p.source_attempt_id
  where o.creator_id=creator and o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null
  union all
  -- Cooked from the creator's Recipe.
  select rc.account_id, rc.attempt_id, r.dish_id, r.id
  from staygrubby.recipes r join staygrubby.recipe_cooks rc on rc.recipe_id=r.id
  where r.owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
  union all
  -- Cooked from a private copy of the creator's Recipe.
  select rc.account_id, rc.attempt_id, src.dish_id, f.source_recipe_id
  from staygrubby.recipe_forks f join staygrubby.recipe_cooks rc on rc.recipe_id=f.recipe_id
  left join staygrubby.recipes src on src.id=f.source_recipe_id
  where f.source_owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
 ), eligible as (
  select distinct l.cook, c.id attempt_id from links l
  join staygrubby.accounts a on a.id=l.cook and a.status='active'
  join staygrubby.cooking_attempts linked on linked.account_id=l.cook and linked.id=l.attempt_id
  join staygrubby.cooking_attempts c on c.account_id=l.cook and c.dish_id=linked.dish_id and c.deleted_at is null
  where l.cook<>creator
   and (action='mine' or (action='dish' and l.source_dish=target) or (action='recipe' and l.source_recipe=target))
   and not exists(select 1 from staygrubby.social_blocks b
     where (b.blocker_id=creator and b.blocked_id=l.cook) or (b.blocker_id=l.cook and b.blocked_id=creator))
 )
 select jsonb_build_object('remakes',count(*),'cooks',count(distinct cook)) into result from eligible;
 return result;
end $$;
revoke all on function staygrubby.sous_remakes(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.sous_remakes(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Your cooks of a Recipe (Final pre-release UI consolidation, December 10, 2026). New read-only endpoint
-- `api.recipe_cooks('mine', {recipeID})`: the caller's OWN completed cooks made from one Recipe, each with the
-- ranked item it belongs to and the Recipe revision it was made from (existing `recipe_cooks` evidence).
-- It lets a Recipe page show Recipe-scoped statistics (Your Cooks, Avg. Score from the device's own scores)
-- and lets Recipe History and the Dish page say which revision a cook used, without guessing from the Dish.
-- Only the caller's own rows are ever read (account_id = actor); another person's cooks, scores or history
-- are never returned, and a Recipe the caller cannot see yields only their own earlier cooks of it.
-- Deleted cooks are excluded. Bounded to 500 rows. No table, column, index or write (growth: none).
-- Additive: new SECURITY DEFINER function plus an `authenticated` execute grant; existing grants unchanged.
-- Never raises 40001/40P01.
begin;
create function staygrubby.recipe_cooks(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); target uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action<>'mine' or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
 if target is null then raise exception 'Invalid request' using errcode='22023'; end if;
 select coalesce(jsonb_agg(jsonb_build_object('itemID',x.item_id,'attemptID',x.attempt_id,'revision',x.recipe_revision) order by x.completed_at),'[]'::jsonb)
 into result from (
  select rc.item_id,rc.attempt_id,rc.recipe_revision,rc.completed_at from staygrubby.recipe_cooks rc
  join staygrubby.cooking_attempts c on c.account_id=rc.account_id and c.id=rc.attempt_id and c.deleted_at is null
  where rc.account_id=actor and rc.recipe_id=target and rc.completed_at is not null
  order by rc.completed_at limit 500) x;
 return jsonb_build_object('cooks',result);
end $$;
revoke all on function staygrubby.recipe_cooks(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function staygrubby.recipe_cooks(text,jsonb) to authenticated;
create function api.recipe_cooks(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$select staygrubby.recipe_cooks(action,payload)$$;
revoke all on function api.recipe_cooks(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.recipe_cooks(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Recipes tied to cooks (owner decision D6, December 10, 2026; DISH_ORGANIZATION_PLAN.md §4a).
-- Owner-approved (Guy, December 10, 2026) because it removes a uniqueness rule: one Dish can now
-- hold several Recipes (Mushroom and Butternut Squash risotto cooks under one "Risotto" Dish,
-- each made from its own Recipe). Nothing is backfilled, rewritten or deleted.
--  1. cooking_attempts.recipe_id: the owner's Recipe this cook belongs to, for cooks without an
--     exact `recipe_cooks` record (logged before the Recipe existed, moved by Combine Dishes, or
--     set in Edit Cook). Owner-private, synced with the cook. No foreign key: a Recipe in Recently
--     Deleted is restored with the same ID, and a stale pointer must never block sync; every read
--     rechecks Recipe access. Growth: one nullable uuid per cook; canonical cook data, retained
--     and erased with the cook. Older clients omit the key, which keeps the stored value.
--  2. recipes_owner_dish becomes a non-unique index; recipe_dish_available stops refusing a Dish
--     that already has a Recipe (it still refuses a removed Dish).
--  3. `recipes dish` returns every Recipe of the Dish as `recipes` (most recently updated first)
--     and keeps the first in `recipe`, so shipped builds still show one Recipe as before.
--  4. Share options: exact snapshot, exact link, then the cook's own Recipe, then the Dish's
--     Recipe only when the Dish has exactly one.
--  5. Recently Deleted Restore reattaches the Dish whenever that Dish still exists.
-- No RLS, grant or table-access change. Errors never use 40001/40P01.
begin;

alter table staygrubby.cooking_attempts add column recipe_id uuid;
create index cooking_attempts_recipe on staygrubby.cooking_attempts(account_id,recipe_id) where recipe_id is not null;

drop index staygrubby.recipes_owner_dish;
create index recipes_owner_dish on staygrubby.recipes(owner_id,dish_id) where dish_id is not null;

create or replace function staygrubby.recipe_dish_available(owner uuid,dish uuid,recipe uuid) returns boolean
language sql stable set search_path='' as $$
 select dish is not null
  and not exists(select 1 from staygrubby.dishes d where d.account_id=owner and d.id=dish and d.deleted_at is not null)
$$;
revoke all on function staygrubby.recipe_dish_available(uuid,uuid,uuid) from public,anon,authenticated;

do $apply$
declare
 apply_body text:=pg_get_functiondef('staygrubby.apply_cooking_operation_model_legacy(jsonb)'::regprocedure);
 open_body text:=pg_get_functiondef('staygrubby.open_account_library()'::regprocedure);
 dish_body text:=pg_get_functiondef('staygrubby.recipe_api_before_diet_index(text,jsonb)'::regprocedure);
 library_body text:=pg_get_functiondef('staygrubby.recipe_library_api(text,jsonb)'::regprocedure);
 share_body text:=pg_get_functiondef('staygrubby.owned_recipe_share_option(jsonb)'::regprocedure);
 guard constant text:=$g$   then raise exception 'Invalid Cook description' using errcode='22023'; end if;$g$;
 columns constant text:='is_legacy_import,public_description)
    values(';
 vals constant text:=$v$(data->>'isLegacyImport')::boolean,data->>'publicDescription')$v$;
 updates constant text:='public_description=coalesce(excluded.public_description,current.public_description)
    where';
 current_tuple constant text:='current.is_legacy_import,current.public_description) is distinct from';
 excluded_tuple constant text:='excluded.is_legacy_import,coalesce(excluded.public_description,current.public_description));';
 export constant text:=$e$'publicDescription',r.public_description,'dishID',r.dish_id,$e$;
 dish_one constant text:=$d$  select r.id into rid from staygrubby.recipes r where r.owner_id=actor and r.dish_id=did and did is not null;
  if found then return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)); end if;
  return jsonb_build_object('recipe',null);$d$;
 restore_claim constant text:=$r$
   and not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.dish_id=dish) then reattached:=true;$r$;
 share_dish constant text:=$s$ if rid is null then
  select r.id,r.revision into rid,version from staygrubby.recipes r
  where r.owner_id=actor and r.dish_id=attempt_dish;
 end if;$s$;
 parts text[];
 part text;
begin
 parts:=array[guard,columns,vals,updates,current_tuple,excluded_tuple];
 foreach part in array parts loop
  if (length(apply_body)-length(replace(apply_body,part,'')))/length(part)<>1 then raise exception 'Unexpected cooking sync predecessor'; end if;
 end loop;
 if (length(open_body)-length(replace(open_body,export,'')))/length(export)<>1
  or (length(dish_body)-length(replace(dish_body,dish_one,'')))/length(dish_one)<>1
  or (length(library_body)-length(replace(library_body,restore_claim,'')))/length(restore_claim)<>1
  or (length(share_body)-length(replace(share_body,share_dish,'')))/length(share_dish)<>1 then
  raise exception 'Unexpected Recipe predecessor';
 end if;

 -- Sync: the cook's Recipe pointer (absent key = keep the stored value).
 apply_body:=replace(apply_body,guard,guard||$c$
   if data ? 'recipeID' and (jsonb_typeof(data->'recipeID') not in ('string','null')
     or (jsonb_typeof(data->'recipeID')='string' and data->>'recipeID' !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'))
   then raise exception 'Invalid Cook Recipe' using errcode='22023'; end if;$c$);
 apply_body:=replace(apply_body,columns,'is_legacy_import,public_description,recipe_id)
    values(');
 apply_body:=replace(apply_body,vals,$v$(data->>'isLegacyImport')::boolean,data->>'publicDescription',case when data ? 'recipeID' then (data->>'recipeID')::uuid end)$v$);
 apply_body:=replace(apply_body,updates,$u$public_description=coalesce(excluded.public_description,current.public_description),
    recipe_id=case when data ? 'recipeID' then excluded.recipe_id else current.recipe_id end
    where$u$);
 apply_body:=replace(apply_body,current_tuple,'current.is_legacy_import,current.public_description,current.recipe_id) is distinct from');
 apply_body:=replace(apply_body,excluded_tuple,$t$excluded.is_legacy_import,coalesce(excluded.public_description,current.public_description),case when data ? 'recipeID' then excluded.recipe_id else current.recipe_id end);$t$);
 execute apply_body;
 execute replace(open_body,export,$e$'publicDescription',r.public_description,'dishID',r.dish_id,'recipeID',r.recipe_id,$e$);

 -- `recipes dish`: every Recipe of the Dish; the first stays in `recipe` for shipped builds.
 execute replace(dish_body,dish_one,$d$  select r.id into rid from staygrubby.recipes r where r.owner_id=actor and r.dish_id=did and did is not null
   order by r.updated_at desc,r.id limit 1;
  if found then return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid),
   'recipes',(select jsonb_agg(staygrubby.recipe_card(actor,r.id) order by r.updated_at desc,r.id)
     from staygrubby.recipes r where r.owner_id=actor and r.dish_id=did)); end if;
  return jsonb_build_object('recipe',null,'recipes','[]'::jsonb);$d$);

 -- Restore: reattach whenever the Dish still exists.
 execute replace(library_body,restore_claim,' then reattached:=true;');

 -- Share options: the cook's own Recipe, then the Dish's Recipe only when it is the only one.
 execute replace(share_body,share_dish,$s$ if rid is null then
  select r.id,r.revision into rid,version from staygrubby.cooking_attempts a
  join staygrubby.recipes r on r.id=a.recipe_id and r.owner_id=actor
  where a.account_id=actor and a.id=attempt and a.deleted_at is null;
 end if;
 if rid is null and (select count(*) from staygrubby.recipes r where r.owner_id=actor and r.dish_id=attempt_dish)=1 then
  select r.id,r.revision into rid,version from staygrubby.recipes r
  where r.owner_id=actor and r.dish_id=attempt_dish;
 end if;$s$);
end $apply$;

notify pgrst,'reload schema';
commit;
-- Public sharing by default, with Sous Chefs only as the private option (owner decision, Guy,
-- December 13, 2026: "Flip all existing posts public"; explicit approval for this access change).
--
-- 1. profiles.share_audience ('public' | 'sous_chefs'), default 'public'. Every existing account gets
--    'public' from the column default: that is the owner-approved flip of existing shared posts and
--    Sous-Chef-shared Recipes. Nothing private changes: unpublished/deleted/hidden posts, private
--    Recipes (visibility='private'), cooks, rankings and Personal Notes stay owner-only.
--    Growth: one short text per profile; canonical account setting, erased with the profile.
-- 2. social_can_view: a published, active post is viewable by any active signed-in account when its
--    author is public, unless either side blocked the other. Sous Chefs keep access as before.
-- 3. recipe_visible: a Sous-Chef-shared Recipe (visibility='friends') of a public owner is viewable by
--    any active signed-in account, with the same block rule. Private Recipes are unchanged.
-- 4. The Pass stays Sous Chefs only: the cross-author listings (`social_feed page` and `activity_page`)
--    now also require the viewer to be the author or the author's Sous Chef. Kitchen and single-post,
--    Dish, Recipe, comment and photo reads follow the predicates above.
-- 5. social_identity: `get` returns shareAudience; new `audience` action sets it (Public also sets
--    discoverable, so one Public choice makes the Kitchen findable; Sous Chefs only leaves it).
-- 6. profile_link('author'): the person card of a shared post's or Recipe's author, for Request as
--    Sous Chef from a link you can't open; only for discoverable, unblocked authors, never content.
-- Nothing is deleted or rewritten; no grant is removed; anon gains nothing (every API stays
-- authenticated-only, and the website still fetches no data). Reverting = set share_audience to
-- 'sous_chefs' for an account (or all).

alter table staygrubby.profiles add column share_audience text not null default 'public'
 check (share_audience in ('public','sous_chefs'));

create or replace function staygrubby.social_public_reader(viewer uuid,author uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer<>author and not staygrubby.social_blocked(viewer,author)
 and exists(select 1 from staygrubby.profiles ap join staygrubby.accounts aa on aa.id=ap.account_id
  where ap.account_id=author and ap.share_audience='public' and ap.social_state='active' and ap.deleted_at is null and aa.status='active')
 and exists(select 1 from staygrubby.profiles vp join staygrubby.accounts va on va.id=vp.account_id
  where vp.account_id=viewer and vp.social_state='active' and vp.deleted_at is null and va.status='active')
$$;
revoke all on function staygrubby.social_public_reader(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_pass_member(viewer uuid,author uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer=author or exists(select 1 from staygrubby.friendships f
  where f.low_id=least(viewer,author) and f.high_id=greatest(viewer,author) and f.state='friends')
$$;
revoke all on function staygrubby.social_pass_member(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_can_view(viewer uuid,post uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_posts p
 join staygrubby.accounts a on a.id=p.author_id and a.status='active'
 join staygrubby.profiles profile on profile.account_id=a.id and profile.social_state='active' and profile.deleted_at is null
 where exists(select 1 from staygrubby.accounts va join staygrubby.profiles vp on vp.account_id=va.id
  where va.id=viewer and va.status='active' and vp.social_state='active' and vp.deleted_at is null)
 and p.id=post and p.deleted_at is null and p.published and p.moderation_state='active'
 and (viewer=p.author_id or (not staygrubby.social_blocked(viewer,p.author_id) and (profile.share_audience='public' or exists(
  select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends')))))
$$;

create or replace function staygrubby.recipe_visible(viewer uuid,recipe uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes r join staygrubby.accounts a on a.id=r.owner_id and a.status='active'
 where r.id=recipe and (r.owner_id=viewer or (r.moderation_state='active' and r.visibility='friends'
  and (staygrubby.shared_friends(viewer,r.owner_id) or staygrubby.social_public_reader(viewer,r.owner_id)))))
$$;

create or replace function staygrubby.social_feed_before_profile(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 if action='post' then
  if not staygrubby.social_can_view(viewer,(payload->>'postID')::uuid) then raise exception 'Post unavailable' using errcode='42501'; end if;
  return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(viewer,(payload->>'postID')::uuid)));
 end if;
 if action<>'page' then raise exception 'Unknown feed action' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select staygrubby.social_post_card(viewer,p.id) card,p.created_at,p.id from staygrubby.social_posts p
  where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_pass_member(viewer,p.author_id) and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeTime' is null or(p.created_at,p.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by p.created_at desc,p.id desc limit 25) rows;
 return jsonb_build_object('posts',result);
end $$;

create or replace function staygrubby.social_feed_before_dish_cooks(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if action<>'activity_page' then return staygrubby.social_feed_before_recipe_activity(action,payload); end if;
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=viewer and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from viewer then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select * from (
   select p.id,p.created_at,jsonb_build_object('kind','cook','post',staygrubby.social_post_card(viewer,p.id)) card
   from staygrubby.social_posts p where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_pass_member(viewer,p.author_id) and staygrubby.social_can_view(viewer,p.id)
   union all
   select a.id,a.created_at,jsonb_build_object('kind','recipe_created','recipe',jsonb_build_object(
    'id',a.id,'isAuthor',r.owner_id=viewer,'createdAt',extract(epoch from a.created_at),'author',staygrubby.social_person(viewer,r.owner_id),
    'entry',jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title','revision',r.revision,
      'updatedAt',extract(epoch from r.updated_at),'createdAt',extract(epoch from r.created_at),
      'course',r.content->>'course','cuisine',r.content->>'cuisine','yield',r.content->>'yield',
      'prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes','elapsedMinutes',r.content->'elapsedMinutes',
      'photoID',r.content->>'photoID'))) card
   from staygrubby.recipe_activity a join staygrubby.recipes r on r.id=a.recipe_id
   where r.visibility='friends' and staygrubby.social_pass_member(viewer,r.owner_id) and staygrubby.recipe_visible(viewer,r.id) and staygrubby.social_person(viewer,r.owner_id) is not null
    and exists(select 1 from staygrubby.profiles p where p.account_id=r.owner_id and p.social_state='active' and p.deleted_at is null)
  ) visible where payload->>'beforeTime' is null or (created_at,id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid)
  order by created_at desc,id desc limit 25
 ) page;
 return jsonb_build_object('activities',result);
end $$;

alter function staygrubby.social_identity(text,jsonb) rename to social_identity_before_audience;
revoke all on function staygrubby.social_identity_before_audience(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb;
begin
 if octet_length(coalesce(payload,'{}'::jsonb)::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='audience' then
  if payload->>'shareAudience' is null or payload->>'shareAudience' not in ('public','sous_chefs') then raise exception 'Choose who can see what you share' using errcode='22023'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
  -- One Public concept: going public also makes the Kitchen findable by username (discoverable).
  update staygrubby.profiles set share_audience=payload->>'shareAudience',
   discoverable=case when payload->>'shareAudience'='public' then true else discoverable end
  where account_id=owner and deleted_at is null
   and (share_audience<>payload->>'shareAudience' or (payload->>'shareAudience'='public' and not discoverable));
  result:=staygrubby.social_identity_before_audience('get','{}'::jsonb);
 else
  result:=staygrubby.social_identity_before_audience(action,payload);
 end if;
 return result||jsonb_build_object('shareAudience',(select share_audience from staygrubby.profiles where account_id=owner and deleted_at is null));
end $$;
revoke all on function staygrubby.social_identity(text,jsonb) from public,anon;
grant execute on function staygrubby.social_identity(text,jsonb) to authenticated;

create or replace function staygrubby.profile_link(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); person jsonb; peer uuid; handle text:=payload->>'username'; kind text:=payload->>'targetType'; target uuid;
begin
 if octet_length(payload::text)>4096 then raise exception 'Link unavailable' using errcode='22023'; end if;
 if action='author' then
  if kind is null or kind not in ('post','recipe') or coalesce(payload->>'targetID','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Link unavailable' using errcode='22023'; end if;
  target:=(payload->>'targetID')::uuid;
  if kind='post' then
   select p.author_id into peer from staygrubby.social_posts p
   where p.id=target and p.deleted_at is null and p.published and p.moderation_state='active';
  else
   select r.owner_id into peer from staygrubby.recipes r where r.id=target and r.moderation_state='active';
  end if;
  select pr.account_id into peer from staygrubby.profiles pr
  where pr.account_id=peer and pr.discoverable and pr.deleted_at is null and pr.social_state='active';
  person:=staygrubby.social_person(owner,peer);
  if person is null then raise exception 'Link unavailable' using errcode='42501'; end if;
  return jsonb_build_object('people',jsonb_build_array(person),'isOwn',peer=owner);
 end if;
 if action<>'resolve' or handle !~ '^[a-z0-9]+(_[a-z0-9]+)*$' or length(handle) not between 3 and 24 then raise exception 'Link unavailable' using errcode='22023'; end if;
 select r.account_id into peer from staygrubby.profile_routes r join staygrubby.profiles p on p.account_id=r.account_id where r.username=handle and p.discoverable and p.deleted_at is null;
 person:=staygrubby.social_person(owner,peer);
 if person is null then raise exception 'Link unavailable' using errcode='42501'; end if;
 return jsonb_build_object('people',jsonb_build_array(person),'isOwn',peer=owner);
end $$;
revoke all on function staygrubby.profile_link(text,jsonb) from public,anon;
grant execute on function staygrubby.profile_link(text,jsonb) to authenticated;

notify pgrst,'reload schema';
-- Every Kitchen is always findable by username (owner decision, December 13, 2026).
-- Guy couldn't find @jack in Find Sous Chefs because onboarding had saved every profile as
-- private (discoverable=false). Search now has no opt-out: the only thing that hides a person
-- from someone's search is a block in either direction (already enforced by social_person).
--
-- 1. discoverable defaults to true for new profiles.
-- 2. A BEFORE trigger pins discoverable=true on every insert/update, so an older app build that
--    still sends discoverable=false through social_identity can't hide anyone. The column stays
--    (no drop/rename) so existing RPC payloads and responses keep their shape.
-- 3. One-time backfill: existing profiles with discoverable=false become findable.
--    Share audience (Public / Sous Chefs only), friendships, blocks and content visibility are
--    unchanged. Names were pre-checked against check_public_text, which the existing
--    screen_social_profile_text trigger re-runs when discoverable changes.
-- No new table; growth, retention and capacity are unchanged.
begin;
alter table staygrubby.profiles alter column discoverable set default true;

create function staygrubby.profile_always_findable() returns trigger
language plpgsql set search_path='' as $$
begin
 new.discoverable := true;
 return new;
end $$;
revoke all on function staygrubby.profile_always_findable() from public,anon,authenticated;

-- Named to sort before screen_social_profile_text, so screening sees the pinned value.
create trigger force_profile_findable before insert or update of discoverable on staygrubby.profiles
for each row execute function staygrubby.profile_always_findable();

update staygrubby.profiles set discoverable=true where not discoverable;
commit;
-- Tag a Sous Chef lists the people you cook with most first (owner request, December 19, 2026:
-- "orders them in when you last tagged them or ... how often you tag someone ... not alphabetical").
--
-- New read-only RPC api.sous_chef_tags('frequent'): the caller's current, taggable Sous Chefs that
-- they have tagged before, best first, as the same person cards social_people returns. Each past tag
-- (a shared_participants row on one of the caller's own shared_cooks, any state but 'removed') is
-- worth 1 point that halves every 90 days, so someone tagged often or recently ranks high and an old
-- habit fades. Ties go to the most recent tag, then username. Capped at 20 people.
--
-- Additive and read-only: no table, column, index, grant removal or data change. It reads only the
-- caller's own tagging history and applies the same eligibility as social_cooking eligible_selection
-- (friends, shared_friends, social_person visible), so it exposes nothing the caller can't already
-- see. Older app builds never call it; the client falls back to alphabetical order when it fails.
-- No new table; growth, retention and capacity are unchanged (uses shared_cooks unique(owner_id,…)
-- and the shared_participants primary key).
begin;
create function staygrubby.sous_chef_tags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); people jsonb;
begin
 if action is distinct from 'frequent' or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024
 then raise exception 'Invalid social request' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by score desc,last_tagged desc,username),'[]'::jsonb) into people from (
  select p.username,t.score,t.last_tagged,staygrubby.social_person(owner,t.account_id) card
  from (
   select s.account_id,
    sum(power(0.5::float8,greatest(extract(epoch from (now()-e.created_at)),0)/(90*86400.0))) score,
    max(e.created_at) last_tagged
   from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
   where e.owner_id=owner and s.account_id<>owner and s.state<>'removed'
   group by s.account_id
  ) t join staygrubby.profiles p on p.account_id=t.account_id
  where p.username is not null and p.deleted_at is null and staygrubby.shared_friends(owner,t.account_id)
  order by t.score desc,t.last_tagged desc,p.username limit 20
 ) ranked where card is not null;
 return jsonb_build_object('people',people);
end $$;
revoke all on function staygrubby.sous_chef_tags(text,jsonb) from public,anon;
grant execute on function staygrubby.sous_chef_tags(text,jsonb) to authenticated;
create function api.sous_chef_tags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$ select staygrubby.sous_chef_tags(action,payload) $$;
revoke all on function api.sous_chef_tags(text,jsonb) from public,anon;
grant execute on function api.sous_chef_tags(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Remakes credit the original creator too (owner decision, Guy, December 23, 2026: "I like the last
-- person and the creator so 2"). A post made with Make My Version keeps `provenance.creator` (the person
-- it was made from) and gains `provenance.original`, the first creator of the chain, so the app reads
-- "Inspired by @sam · Original by @guy". `original` is left out when it is the same person as `creator`
-- or the post's own author. `social_cooking own` (the Cook page) returns the same extra field.
--
-- * cook_original follows the existing links (cooking_origins -> the post it came from -> that cook's own
--   origin ...) at read time, at most 16 steps. A cook without its own link (Cook Again of a remake) uses
--   the link of its Dish's first cook, because a remake always starts its own Dish.
-- * cook_credit_person holds the existing visibility rule for a credited person in one place, unchanged:
--   the person themselves or their Sous Chefs, while the credited post is viewable and nobody is blocked.
--   Each credited person is checked on their own, so one can show without the other.
--
-- * A copied Recipe (recipe_forks) keeps the original creator's name when its owner edits it ("the recipe
--   should be kept at the creator and creator only"). fork/fork_post already set originalCreator once and
--   carry it through every later copy; the trigger only stops an edit from replacing it.
--
-- Additive: no table, column, index, grant or change to existing rows (growth: none), and Sous Remakes
-- counting is unchanged. Older app builds ignore the new field. Never raises 40001/40P01.
begin;
create function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person)
 where (viewer=person or staygrubby.shared_friends(viewer,person)) and staygrubby.social_can_view(viewer,post)
$$;
revoke all on function staygrubby.cook_credit_person(uuid,uuid,uuid) from public,anon,authenticated,service_role;

-- The first link of the chain that `origin` belongs to: who created it, and from which post it spread.
create function staygrubby.cook_original(origin uuid) returns table(creator_id uuid,post_id uuid)
language sql stable security definer set search_path='' as $$
 with recursive chain as (
  select o.creator_id,o.post_id,1 depth from staygrubby.cooking_origins o
  where o.id=origin and o.kind='recreated' and o.creator_id is not null and o.post_id is not null
  union all
  select up.creator_id,up.post_id,chain.depth+1 from chain
  join staygrubby.social_posts p on p.id=chain.post_id
  join staygrubby.cooking_attempts made on made.account_id=p.author_id and made.id=p.source_attempt_id
  cross join lateral (
   select o.creator_id,o.post_id from staygrubby.cooking_origins o
   join staygrubby.cooking_attempts a on a.account_id=o.account_id and a.id=o.attempt_id
   where o.account_id=p.author_id and o.kind='recreated' and o.completed_at is not null
    and o.creator_id is not null and o.post_id is not null and a.dish_id=made.dish_id
    and (a.id=made.id or not exists(select 1 from staygrubby.cooking_attempts earlier
     where earlier.account_id=a.account_id and earlier.dish_id=a.dish_id and earlier.sequence_number<a.sequence_number))
   order by (a.id=made.id) desc,o.completed_at limit 1
  ) up
  where chain.depth<16
 )
 select chain.creator_id,chain.post_id from chain order by depth desc limit 1
$$;
revoke all on function staygrubby.cook_original(uuid) from public,anon,authenticated,service_role;

-- Same function as before (November's Shared Cooking layer of the post card) plus `original`.
create or replace function staygrubby.social_post_card_before_recipes(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb; original jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' then
  creator:=staygrubby.cook_credit_person(viewer,origin.creator_id,origin.post_id);
  select staygrubby.cook_credit_person(viewer,o.creator_id,o.post_id) into original from staygrubby.cook_original(origin.id) o
  where o.creator_id not in (origin.creator_id,p.author_id);
  if creator is not null or original is not null then
   card:=card||jsonb_build_object('provenance',jsonb_strip_nulls(jsonb_build_object('kind','recreated','creator',creator,'original',original)));
  end if;
 end if;
 select coalesce(jsonb_agg(staygrubby.social_person(viewer,s.account_id) order by s.account_id),'[]'::jsonb) into people
 from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
 where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state='joined'
 and staygrubby.shared_friends(p.author_id,s.account_id) and (s.account_id=viewer or staygrubby.shared_friends(viewer,s.account_id));
 if origin.kind='together' and staygrubby.shared_friends(p.author_id,origin.creator_id) and (viewer=origin.creator_id or staygrubby.shared_friends(viewer,origin.creator_id)) then
  people:=people||jsonb_build_array(staygrubby.social_person(viewer,origin.creator_id));
 end if;
 if jsonb_array_length(people)>0 then card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people)); end if;
 return card;
end $$;

alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_original;
revoke all on function staygrubby.social_cooking_before_original(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; result jsonb:=staygrubby.social_cooking_before_original(action,payload); origins jsonb;
begin
 if action is distinct from 'own' then return result; end if;
 owner:=staygrubby.social_actor();
 select coalesce(jsonb_agg(e.value||coalesce((
   select jsonb_build_object('original',staygrubby.cook_credit_person(owner,o.creator_id,o.post_id))
   from staygrubby.cooking_origins mine cross join lateral staygrubby.cook_original(mine.id) o
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and o.creator_id not in (mine.creator_id,owner)),'{}'::jsonb) order by e.ordinality),'[]'::jsonb)
 into origins from jsonb_array_elements(result->'origins') with ordinality e(value,ordinality);
 return result||jsonb_build_object('origins',origins);
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create function staygrubby.keep_recipe_original_creator() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.content->>'originalCreator' is not null and new.content->>'originalCreator' is distinct from old.content->>'originalCreator'
  and exists(select 1 from staygrubby.recipe_forks f where f.recipe_id=new.id) then
  new.content:=jsonb_set(new.content,'{originalCreator}',old.content->'originalCreator');
 end if;
 return new;
end $$;
revoke all on function staygrubby.keep_recipe_original_creator() from public,anon,authenticated,service_role;
create trigger keep_recipe_original_creator before update of content on staygrubby.recipes
 for each row execute function staygrubby.keep_recipe_original_creator();
notify pgrst,'reload schema';
commit;
-- Tag Tickets open the post and rank from it (owner request, December 23, 2026: "it should bring them to
-- the post ... a button for them to just immediately rank ... populate everything except for the private
-- notes ... picture, title, recipe, source").
--
-- 1. social_notifications: an `invited`/`joined` Ticket also returns `postID` (the tagger's post of that exact
--    cook, only when this viewer can already open it), `title`, and for `invited` `canRank` (not ranked yet).
-- 2. social_cooking `event` and `claim` return the same `postID`; `event` also returns `canRank` to the person tagged.
-- 3. social_cooking `create`/`update_selection` accept `shareDetails: true`, sent only by app builds whose Tag a
--    Sous Chef screen says what a tag shares. It is recorded as `sharesDetails` in shared_cooks.metadata. Tags
--    made by older builds promised that allergens stay private, so they never gain the new fields.
-- 4. For those tags only, `claim` adds `details` (the cook as made: names, course, cuisine, cook name,
--    description, date, diet, contains, custom tags, source) and, when the post carries no Recipe, the cook's own
--    Recipe if the tagged person can already see it. Any claim with a visible Recipe also names it (`recipeID`),
--    so the app copies it with the existing credited `fork`. Private Notes, Personal Notes, a Friend/Family source note,
--    scores, ranking evidence and private photos are never returned.
--
-- 5. Tag a Sous Chef on a Recipe (owner request, December 23, 2026: "someone should be able to be tagged in a
--    recipe as well ... it's the same as a rank"). A cook tag needs a cook, so a Recipe gets its own tags:
--    new table recipe_tags and RPC api.recipe_tags('get'|'set'). Owner only, up to eight current Sous Chefs, only
--    while the Recipe is shared. The Ticket reuses the existing `recipe_shared` kind, so older builds open the
--    Recipe too; the page adds `tagged`, `title` and `canRank`.
--
-- Additive: one new table (RLS on, no client grants), new functions and behavior-preserving replacements. No column,
-- policy or grant removal and no row rewrite. Older builds ignore the new keys and work unchanged.
-- Growth: one small JSON flag per tagged cook; at most eight ~50-byte recipe_tags rows per Recipe. Canonical
-- owner choice, retained until the owner untags or the Recipe or account is deleted.
begin;

create function staygrubby.shared_event_post(viewer uuid,event uuid) returns uuid
language sql stable security definer set search_path='' as $$
 select p.id from staygrubby.shared_cooks e
 join staygrubby.social_posts p on p.author_id=e.owner_id and p.source_attempt_id=e.source_attempt_id
 where e.id=event and staygrubby.shared_access(viewer,e.id) and staygrubby.social_can_view(viewer,p.id)
 order by p.created_at desc,p.id desc limit 1
$$;
revoke all on function staygrubby.shared_event_post(uuid,uuid) from public,anon,authenticated,service_role;

create function staygrubby.shared_cook_details(owner uuid,attempt uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_strip_nulls(jsonb_build_object(
  'title',left(d.name,200),'course',a.course_code,'cuisine',d.cuisine,'cookName',a.version_title,
  'description',a.public_description,'cookedAt',a.cooked_at_ref,
  'dietary',(select jsonb_agg(t.value order by t.value) from staygrubby.attempt_tags x join staygrubby.tags t on t.account_id=x.account_id and t.tag_key=x.tag_key and t.deleted_at is null
    where x.account_id=owner and x.attempt_id=a.id and x.deleted_at is null and t.kind_code='dietary'),
  'contains',(select jsonb_agg(t.value order by t.value) from staygrubby.attempt_tags x join staygrubby.tags t on t.account_id=x.account_id and t.tag_key=x.tag_key and t.deleted_at is null
    where x.account_id=owner and x.attempt_id=a.id and x.deleted_at is null and t.kind_code='contains'),
  'tags',(select jsonb_agg(t.label order by t.label) from staygrubby.attempt_tags x join staygrubby.tags t on t.account_id=x.account_id and t.tag_key=x.tag_key and t.deleted_at is null
    where x.account_id=owner and x.attempt_id=a.id and x.deleted_at is null and t.kind_code='custom'),
  'source',case when s.id is not null then jsonb_build_object('type',s.type_code,
    'cookbookTitle',s.cookbook_title,'cookbookAuthors',s.cookbook_authors,'cookbookRecipeName',s.cookbook_recipe_name,'cookbookPage',s.cookbook_page,
    'restaurantName',s.restaurant_name,'restaurantDishName',s.restaurant_dish_name,'restaurantLocation',s.restaurant_location,
    'onlineRecipeName',s.online_recipe_name,'onlineWebsite',s.online_website,'onlineURL',s.online_url,
    'socialCreator',s.social_creator,'socialPlatform',s.social_platform,'socialURL',s.social_url,'socialDishName',s.social_dish_name,
    'friendName',s.friend_name,'otherName',s.other_name,'otherDetails',s.other_details) end))
 from staygrubby.cooking_attempts a
 join staygrubby.dishes d on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
 left join staygrubby.dish_sources s on s.account_id=d.account_id and s.id=d.source_id and s.deleted_at is null
 where a.account_id=owner and a.id=attempt and a.deleted_at is null
$$;
revoke all on function staygrubby.shared_cook_details(uuid,uuid) from public,anon,authenticated,service_role;

alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_tag_prefill;
revoke all on function staygrubby.social_cooking_before_tag_prefill(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb; e staygrubby.shared_cooks%rowtype; r staygrubby.recipes%rowtype;
 c staygrubby.recipe_cooks%rowtype; pid uuid;
begin
 -- Every action is authenticated, authorized and size-checked by the predecessor first.
 result:=staygrubby.social_cooking_before_tag_prefill(action,payload);
 if action not in('create','update_selection','event','claim') then return result; end if;
 actor:=staygrubby.social_actor();
 if action in('create','update_selection') then
  if payload->'shareDetails'='true'::jsonb then
   update staygrubby.shared_cooks set metadata=metadata||'{"sharesDetails":true}'::jsonb
   where owner_id=actor and source_attempt_id=(payload->>'attemptID')::uuid and metadata->'sharesDetails' is distinct from 'true'::jsonb;
  end if;
  return result;
 end if;
 select * into e from staygrubby.shared_cooks where id=(payload->>'eventID')::uuid;
 pid:=staygrubby.shared_event_post(actor,e.id);
 if pid is not null then result:=result||jsonb_build_object('postID',pid); end if;
 if action='event' and e.owner_id<>actor then
  result:=result||jsonb_build_object('canRank',exists(select 1 from staygrubby.shared_participants s
   where s.event_id=e.id and s.account_id=actor and s.state in('pending','joining')));
 end if;
 if action='event' then return result; end if;
 if e.metadata->'sharesDetails'='true'::jsonb then
 result:=result||jsonb_build_object('details',staygrubby.shared_cook_details(e.owner_id,e.source_attempt_id));
 if result->'recipeSnapshot' is null then
  -- The tagger's own Recipe for this cook: the cook's recorded one, else the Dish's only Recipe.
  select x.* into r from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.id=a.recipe_id
   where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and staygrubby.recipe_visible(actor,x.id);
  if r.id is null and (select count(*) from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.dish_id=a.dish_id
    where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and a.recipe_id is null)=1 then
   select x.* into r from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.dish_id=a.dish_id
    where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and staygrubby.recipe_visible(actor,x.id);
  end if;
  if r.id is not null then
   insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,snapshot,recipe_revision)
    values((result->>'id')::uuid,actor,r.id,(result->>'itemID')::uuid,r.content,r.revision) on conflict(account_id,item_id) do nothing;
   select * into c from staygrubby.recipe_cooks where account_id=actor and item_id=(result->>'itemID')::uuid;
   result:=result||jsonb_build_object('recipeOriginID',c.id,'recipeSnapshot',c.snapshot);
  end if;
 end if;
 end if;
 -- The Recipe to copy from (recipes `fork` checks access again and keeps the creator's credit).
 if result->>'recipeOriginID' is not null then
  select * into c from staygrubby.recipe_cooks where account_id=actor and id=(result->>'recipeOriginID')::uuid;
  if staygrubby.recipe_visible(actor,c.recipe_id) then result:=result||jsonb_build_object('recipeID',c.recipe_id); end if;
 end if;
 return result;
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create or replace function api.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.social_cooking(action,payload) $$;

create table staygrubby.recipe_tags (
 recipe_id uuid not null references staygrubby.recipes(id) on delete cascade,
 account_id uuid not null references staygrubby.accounts(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(recipe_id,account_id)
);
create index recipe_tags_account on staygrubby.recipe_tags(account_id);
alter table staygrubby.recipe_tags enable row level security;
revoke all on staygrubby.recipe_tags from public,anon,authenticated;

create function staygrubby.recipe_tags_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); rid uuid; r staygrubby.recipes%rowtype; desired uuid[]; current_tags uuid[]; peer uuid; people jsonb;
begin
 if action is null or action not in('get','set') or octet_length(coalesce(payload,'{}'::jsonb)::text)>4096 then raise exception 'Invalid Recipe tag request' using errcode='22023'; end if;
 rid:=(payload->>'recipeID')::uuid;
 if action='set' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||rid::text,0));
  perform 1 from staygrubby.accounts where id=actor and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 end if;
 select * into r from staygrubby.recipes where id=rid;
 if r.id is null or not staygrubby.recipe_visible(actor,rid) or (action='set' and r.owner_id<>actor) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
 if action='set' then
  if jsonb_typeof(payload->'participantIDs') is distinct from 'array' or jsonb_array_length(payload->'participantIDs')>8
   or payload->'confirmed' is distinct from 'true'::jsonb then raise exception 'Choose up to eight Sous Chefs' using errcode='22023'; end if;
  select coalesce(array_agg(distinct x::uuid order by x::uuid),array[]::uuid[]) into desired from jsonb_array_elements_text(payload->'participantIDs') x;
  if cardinality(desired)>0 and r.visibility<>'friends' then raise exception 'Share this Recipe before tagging' using errcode='22023'; end if;
  select coalesce(array_agg(t.account_id),array[]::uuid[]) into current_tags from staygrubby.recipe_tags t where t.recipe_id=rid;
  -- Untagging removes its own Ticket as well; tagging again sends a new one.
  delete from staygrubby.social_notifications n where n.actor_id=actor and n.kind='recipe_shared' and n.target_id=rid
   and n.recipient_id=any(current_tags) and not(n.recipient_id=any(desired)) and n.dedupe_key='recipe-tag:'||rid::text||':'||n.recipient_id::text;
  delete from staygrubby.recipe_tags t where t.recipe_id=rid and not(t.account_id=any(desired));
  for peer in select x from unnest(desired) x where not(x=any(current_tags)) order by x loop
   perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:pair:'||least(actor,peer)::text||':'||greatest(actor,peer)::text,0));
   if not staygrubby.shared_friends(actor,peer) then raise exception 'Choose current Sous Chefs' using errcode='42501'; end if;
   -- The same hourly burst bound as Send to Sous Chefs.
   if (select count(*) from staygrubby.social_notifications where actor_id=actor and kind in('recipe_shared','post_shared') and created_at>now()-interval '1 hour')>=100
   then raise exception 'Sharing cooldown' using errcode='54000'; end if;
   insert into staygrubby.recipe_tags(recipe_id,account_id) values(rid,peer);
   perform staygrubby.social_notice(peer,actor,'recipe_shared',rid,'recipe-tag:'||rid::text||':'||peer::text);
  end loop;
 end if;
 -- The same audience as Cooked with on a post: people the viewer may already see.
 select coalesce(jsonb_agg(card order by card->>'username'),'[]'::jsonb) into people from (
  select staygrubby.social_person(actor,t.account_id) card from staygrubby.recipe_tags t
  where t.recipe_id=rid and staygrubby.shared_friends(r.owner_id,t.account_id)
   and (t.account_id=actor or staygrubby.shared_friends(actor,t.account_id))) x where card is not null;
 return jsonb_build_object('people',people);
end $$;
revoke all on function staygrubby.recipe_tags_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_tags_api(text,jsonb) to authenticated;
create function api.recipe_tags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_tags_api(action,payload) $$;
revoke all on function api.recipe_tags(text,jsonb) from public,anon;
grant execute on function api.recipe_tags(text,jsonb) to authenticated;

create or replace function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id)
    when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null)
   ||case when n.kind in('invited','joined') then jsonb_build_object('title',(select e.metadata->>'title' from staygrubby.shared_cooks e where e.id=n.target_id)) else '{}'::jsonb end
   ||case when n.kind='recipe_shared' and exists(select 1 from staygrubby.recipe_tags t join staygrubby.recipes r on r.id=t.recipe_id
     where t.recipe_id=n.target_id and t.account_id=owner and r.owner_id=n.actor_id and n.dedupe_key='recipe-tag:'||t.recipe_id::text||':'||owner::text)
    then jsonb_build_object('tagged',true,'title',(select r.content->>'title' from staygrubby.recipes r where r.id=n.target_id),
     'canRank',not exists(select 1 from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
      where c.account_id=owner and c.recipe_id=n.target_id and c.completed_at is not null)) else '{}'::jsonb end
   ||case when n.kind='invited' then jsonb_build_object('canRank',exists(select 1 from staygrubby.shared_participants s
     where s.event_id=n.target_id and s.account_id=owner and s.state in('pending','joining'))) else '{}'::jsonb end card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;

notify pgrst,'reload schema';
commit;
-- Credit is visible to everyone who can open the posts (owner decision, Guy, December 24, 2026: "Show credit
-- to everyone" - anyone who can open both posts sees who inspired it; blocked people and private posts stay
-- hidden). Until now only the credited person and their Sous Chefs saw it, the rule from before sharing
-- became public by default (December 13, 2026).
--
-- * cook_credit_person drops only the Sous Chef condition. The credited post must still be viewable by this
--   viewer (social_can_view: published, not removed or hidden, its author Public or a Sous Chef, no block)
--   and social_person still hides blocked, deleted and inactive people. "Cooked with" is unchanged.
-- * The Cook page (`social_cooking own`) follows the same rule for the person a remake was made from.
--
-- Two read-only function bodies: no table, column, index, grant or data change (growth: none). The response
-- shape is unchanged, so shipped app builds keep working. Never raises 40001/40P01.
begin;
create or replace function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person) where staygrubby.social_can_view(viewer,post)
$$;

create or replace function staygrubby.social_cooking_before_tag_prefill(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; result jsonb:=staygrubby.social_cooking_before_original(action,payload); origins jsonb;
begin
 if action is distinct from 'own' then return result; end if;
 owner:=staygrubby.social_actor();
 select coalesce(jsonb_agg(e.value
  ||coalesce((select jsonb_build_object('creator',credit.person) from staygrubby.cooking_origins mine
   cross join lateral (select staygrubby.cook_credit_person(owner,mine.creator_id,mine.post_id) person) credit
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and mine.kind='recreated' and credit.person is not null),'{}'::jsonb)
  ||coalesce((select jsonb_build_object('original',staygrubby.cook_credit_person(owner,o.creator_id,o.post_id))
   from staygrubby.cooking_origins mine cross join lateral staygrubby.cook_original(mine.id) o
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and o.creator_id not in (mine.creator_id,owner)),'{}'::jsonb) order by e.ordinality),'[]'::jsonb)
 into origins from jsonb_array_elements(result->'origins') with ordinality e(value,ordinality);
 return result||jsonb_build_object('origins',origins);
end $$;
notify pgrst,'reload schema';
commit;
-- One Kitchen page for everyone (owner request, Guy, December 25, 2026: "I want a sous profile page to
-- look like the one we build ... I can also see who their sous r ... a list of sous and a button to
-- follow/request ... We have one profile page only").
--
-- New read-only RPC api.kitchen for another person's Kitchen:
--  * 'summary' {peerID}: Signature Dishes (best shared score per Dish, top 3), Dish and cook counts, the
--    three newest cooks and the Sous Chef count.
--  * 'sous_chefs' {peerID, afterUsername?}: that person's Sous Chefs as the same person cards
--    social_people returns, each with the caller's own relationship, 50 per page; the caller is `selfID`.
--
-- Who can read it is the existing sharing rule and nothing wider: the person, their Sous Chefs, and any
-- active signed-in account when their Kitchen is Public (shared_friends / social_public_reader, both of
-- which refuse a block in either direction). "Sous Chefs only" Kitchens stay closed to everyone else.
-- Everything cooking-related comes only from posts this viewer can already open (social_can_view), through
-- the same post card: unshared cooks, the private Grub Rank, its totals, locked scores and notes are never
-- read. People the caller has blocked, or who blocked them, are left out of the list and the count.
--
-- Additive and read-only: no table, column, index, policy, grant removal or data change. Growth: none
-- (uses social_post_author and the friendships key/index). Older app builds never call it. Never raises
-- 40001/40P01.
begin;
create function staygrubby.kitchen_readable(viewer uuid,target uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer=target or staygrubby.shared_friends(viewer,target) or staygrubby.social_public_reader(viewer,target)
$$;
revoke all on function staygrubby.kitchen_readable(uuid,uuid) from public,anon,authenticated,service_role;

create function staygrubby.kitchen_sous_chefs(target uuid) returns table(account_id uuid)
language sql stable security definer set search_path='' as $$
 select f.high_id from staygrubby.friendships f where f.low_id=target and f.state='friends'
 union all
 select f.low_id from staygrubby.friendships f where f.high_id=target and f.state='friends'
$$;
revoke all on function staygrubby.kitchen_sous_chefs(uuid) from public,anon,authenticated,service_role;

create function staygrubby.kitchen(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); target uuid; people jsonb; result jsonb;
begin
 if action is null or action not in ('summary','sous_chefs') or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024
  or coalesce(payload->>'peerID','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 then raise exception 'Invalid Kitchen request' using errcode='22023'; end if;
 target:=(payload->>'peerID')::uuid;
 if not staygrubby.kitchen_readable(viewer,target) or staygrubby.social_person(viewer,target) is null
 then raise exception 'Kitchen unavailable' using errcode='42501'; end if;

 if action='sous_chefs' then
  select coalesce(jsonb_agg(r.card order by r.username),'[]'::jsonb) into people from (
   select p.username,c.card from staygrubby.kitchen_sous_chefs(target) s
   join staygrubby.profiles p on p.account_id=s.account_id
   cross join lateral (select staygrubby.social_person(viewer,s.account_id) card) c
   where c.card is not null and p.username>coalesce(payload->>'afterUsername','')
   order by p.username limit 50) r;
  return jsonb_build_object('people',people,'selfID',viewer,
   'nextCursor',case when jsonb_array_length(people)=50 then people->49->>'username' end);
 end if;

 with visible as materialized (
  select p.id,p.created_at,p.score_text::numeric score,a.dish_id from staygrubby.social_posts p
  join staygrubby.cooking_attempts a on a.account_id=p.author_id and a.id=p.source_attempt_id and a.deleted_at is null
  where p.author_id=target and p.published and p.deleted_at is null and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
 ), best as (
  select distinct on (dish_id) id,score,created_at from visible where score is not null
  order by dish_id,score desc,created_at desc,id desc
 ), signature as (select id,score,created_at from best order by score desc,created_at desc,id desc limit 3),
 recent as (select id,created_at from visible order by created_at desc,id desc limit 3)
 select jsonb_build_object(
  'sousChefCount',(select count(*) from staygrubby.kitchen_sous_chefs(target) s where staygrubby.social_person(viewer,s.account_id) is not null),
  'dishCount',(select count(distinct dish_id) from visible),
  'cookCount',(select count(*) from visible),
  'signature',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by score desc,created_at desc,id desc),'[]'::jsonb) from signature),
  'recent',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by created_at desc,id desc),'[]'::jsonb) from recent))
 into result;
 return result;
end $$;
revoke all on function staygrubby.kitchen(text,jsonb) from public,anon,service_role;
grant execute on function staygrubby.kitchen(text,jsonb) to authenticated;
create function api.kitchen(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$ select staygrubby.kitchen(action,payload) $$;
revoke all on function api.kitchen(text,jsonb) from public,anon,service_role;
grant execute on function api.kitchen(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
-- Tickets show the food they are about (owner request, Guy, December 28, 2026: "the notification page still
-- looks old, lets update that to match more of the UI/UX of the pass").
--
-- social_notifications: every Ticket about a post also returns the post's `title` and `photoPath`, and a Recipe
-- Ticket returns the Recipe's `title` and `photoID`. Both are read live, only while the recipient can already
-- open that post or Recipe (social_can_view / recipe_visible); photo bytes stay behind the same Storage checks.
-- No comment text, score or note is added.
--
-- Additive: one behavior-preserving function replacement. No table, column, index, policy, grant or data change.
-- Older builds ignore the new keys and work unchanged.
begin;

create or replace function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id)
    when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null)
   ||case when n.kind in('invited','joined') then jsonb_build_object('title',(select e.metadata->>'title' from staygrubby.shared_cooks e where e.id=n.target_id)) else '{}'::jsonb end
   ||case when n.kind='recipe_shared' and exists(select 1 from staygrubby.recipe_tags t join staygrubby.recipes r on r.id=t.recipe_id
     where t.recipe_id=n.target_id and t.account_id=owner and r.owner_id=n.actor_id and n.dedupe_key='recipe-tag:'||t.recipe_id::text||':'||owner::text)
    then jsonb_build_object('tagged',true,'title',(select r.content->>'title' from staygrubby.recipes r where r.id=n.target_id),
     'canRank',not exists(select 1 from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
      where c.account_id=owner and c.recipe_id=n.target_id and c.completed_at is not null)) else '{}'::jsonb end
   -- The post or Recipe a Ticket is about: its name and photo, only while this viewer can open it.
   ||coalesce((select jsonb_strip_nulls(jsonb_build_object('title',p.title,
      'photoPath',case when p.photo_ready then p.photo_path end)) from staygrubby.social_posts p
     where p.id=case when n.kind in('like','recreated','post_shared') then n.target_id
       when n.kind='comment' then (select c.post_id from staygrubby.social_comments c where c.id=n.target_id)
       when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end
      and staygrubby.social_can_view(owner,p.id)),'{}'::jsonb)
   ||case when n.kind='recipe_shared' then coalesce((select jsonb_strip_nulls(jsonb_build_object('title',r.content->>'title','photoID',r.content->>'photoID'))
     from staygrubby.recipes r where r.id=n.target_id and staygrubby.recipe_visible(owner,r.id)),'{}'::jsonb) else '{}'::jsonb end
   ||case when n.kind='invited' then jsonb_build_object('canRank',exists(select 1 from staygrubby.shared_participants s
     where s.event_id=n.target_id and s.account_id=owner and s.state in('pending','joining'))) else '{}'::jsonb end card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;

notify pgrst,'reload schema';
commit;
-- Tagged Sous Chefs show on the post right away (owner request, Guy, December 28, 2026: "I don't see the
-- tagged people on the pass. Shouldn't it show?"). Until now "Cooked with" waited until the tagged person had
-- ranked their own cook (`joined`), so a tag that was sent but not ranked yet showed to nobody, not even
-- its author. Recipe tags already show at once (recipe_tags_api); cook tags now follow the same rule.
--
-- * Shown: pending, joining and joined tags. Declining or removing a tag still takes the name off.
-- * Audience unchanged: the tagged person must still be the author's Sous Chef, and the viewer sees only
--   themselves or their own Sous Chefs in the line. Blocked, deleted and inactive people stay hidden.
-- * A remake keeps "Inspired by / Original by" when it also has tags: `provenance` stays `recreated` and
--   carries `people` beside the credit. Before, the tags replaced the credit. Older app builds ignore the
--   extra field there and keep showing the credit.
-- * Each person is named once, also when two people tagged each other for the same cook.
--
-- One read-only function body: no table, column, index, grant or data change (growth: none). Never raises
-- 40001/40P01.
begin;
create or replace function staygrubby.social_post_card_before_recipes(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb; original jsonb; credit jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' then
  creator:=staygrubby.cook_credit_person(viewer,origin.creator_id,origin.post_id);
  select staygrubby.cook_credit_person(viewer,o.creator_id,o.post_id) into original from staygrubby.cook_original(origin.id) o
  where o.creator_id not in (origin.creator_id,p.author_id);
  if creator is not null or original is not null then
   credit:=jsonb_strip_nulls(jsonb_build_object('kind','recreated','creator',creator,'original',original));
  end if;
 end if;
 select coalesce(jsonb_agg(x.person order by x.person->>'username'),'[]'::jsonb) into people from (
  select staygrubby.social_person(viewer,t.account_id) person from (
   select s.account_id from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
   where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state in('pending','joining','joined')
   union
   select origin.creator_id where origin.kind='together'
  ) t
  where staygrubby.shared_friends(p.author_id,t.account_id) and (t.account_id=viewer or staygrubby.shared_friends(viewer,t.account_id))
 ) x where x.person is not null;
 if credit is not null then
  card:=card||jsonb_build_object('provenance',credit||case when jsonb_array_length(people)>0 then jsonb_build_object('people',people) else '{}'::jsonb end);
 elsif jsonb_array_length(people)>0 then
  card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people));
 end if;
 return card;
end $$;
notify pgrst,'reload schema';
commit;
-- "Inspired by" and "Original by" open that post (owner request, Guy, December 29, 2026: what should tapping
-- them open; recommended option under his standing rule). Until now the app only received the person.
--
-- * cook_credit_person adds `postID`, the credited post, to the person it returns. Both readers of the credit
--   gain it: post cards and the Cook page (`social_cooking own`).
-- * Nothing new is revealed: the person is still returned only while this viewer may open that exact post
--   (social_can_view) and social_person allows the person, so a null result stays null.
--
-- One read-only function body: no table, column, index, grant, access rule or data change (growth: none).
-- Shipped builds ignore the extra key. Never raises 40001/40P01.
-- Rollback: run the previous body from 20261224001625_credit_visible_to_everyone (the same line without the
-- `||jsonb_build_object(...)`); the app then opens the person's Kitchen as before.
begin;
create or replace function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person)||jsonb_build_object('postID',post) where staygrubby.social_can_view(viewer,post)
$$;
notify pgrst,'reload schema';
commit;
-- A deleted cook can be made and ranked again (owner request, Guy, December 29, 2026: "if something is not in a
-- rank then it can be added again even if it was made then deleted").
--
-- One reservation is kept per person and post (Make My Version), tag (Rank It) or Recipe Ticket, so tapping
-- twice never starts two cooks. It stayed completed after its cook was deleted, so the app answered "You
-- already ranked this" forever. Now, when that person taps again and the cook is gone:
--
-- * The reservation gets a fresh, empty item. It keeps its id, so the creator isn't sent a second Ticket.
-- * What the deleted cook recorded moves to its own row (`made_post_id` instead of `post_id`), so people who
--   made their version of that cook keep their "Original by" credit and Sous Remakes stay the same.
-- * `canRank` is true again for a tag whose cook was deleted, and that tag can be declined.
-- * A cook that still exists is never released: the same completed reservation comes back as before.
--
-- Only the caller's own rows change, one reservation at a time, inside their own tap. No backfill.
-- Additive: one nullable column with its index, four helpers no client can execute, five function bodies
-- with the same signatures, grants and access rules. Shipped builds need no change.
-- Growth: at most one small canonical row per deleted cook that is made again; kept as credit history and
-- removed with the account. Never raises 40001/40P01.
-- Rollback: run the previous five bodies; the column may stay.
begin;
alter table staygrubby.cooking_origins add column made_post_id uuid references staygrubby.social_posts(id) on delete set null;
create index cooking_origins_made_post on staygrubby.cooking_origins(made_post_id) where made_post_id is not null;

-- Completed, or once saved, with no cook left. Unfinished reservations and living cooks are not "deleted".
create function staygrubby.cook_deleted(owner uuid,item uuid,completed timestamptz) returns boolean
language sql stable security definer set search_path='' as $$
 select not exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.ranked_item_id=item and a.deleted_at is null)
  and (completed is not null or exists(select 1 from staygrubby.cooking_attempts a where a.account_id=owner and a.ranked_item_id=item))
$$;

create function staygrubby.tag_rankable(viewer uuid,event uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.shared_participants s where s.event_id=event and s.account_id=viewer
  and (s.state in('pending','joining') or (s.state='joined' and exists(select 1 from staygrubby.cooking_origins o
   where o.account_id=viewer and o.event_id=event and staygrubby.cook_deleted(viewer,o.item_id,o.completed_at)))))
$$;

create function staygrubby.release_deleted_cook(owner uuid,post uuid,event uuid) returns void
language plpgsql security definer set search_path='' as $$
declare o staygrubby.cooking_origins%rowtype; retired uuid:=gen_random_uuid();
begin
 if owner is null or (post is null)=(event is null) then return; end if;
 -- Same lock order as the actions themselves: person, tag, reservation, participant.
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:shared:'||owner::text,0));
 if event is not null then perform 1 from staygrubby.shared_cooks where id=event for update; end if;
 select * into o from staygrubby.cooking_origins c where c.account_id=owner and (c.post_id=post or c.event_id=event) for update;
 if o.id is null or not staygrubby.cook_deleted(owner,o.item_id,o.completed_at) then return; end if;
 update staygrubby.cooking_origins set item_id=gen_random_uuid(),attempt_id=null,completed_at=null where id=o.id;
 insert into staygrubby.cooking_origins(id,account_id,kind,creator_id,item_id,attempt_id,created_at,completed_at,made_post_id)
  values(retired,owner,o.kind,o.creator_id,o.item_id,o.attempt_id,o.created_at,o.completed_at,o.post_id);
 update staygrubby.recipe_cooks set id=retired where id=o.id and account_id=owner;
 if event is not null then
  update staygrubby.shared_participants set state='joining',updated_at=now() where event_id=event and account_id=owner and state='joined';
 end if;
end $$;

create function staygrubby.release_deleted_recipe_cook(owner uuid,reservation uuid) returns void
language sql security definer set search_path='' as $$
 update staygrubby.recipe_cooks c set id=gen_random_uuid()
 where c.id=reservation and c.account_id=owner and staygrubby.cook_deleted(owner,c.item_id,c.completed_at)
  and not exists(select 1 from staygrubby.cooking_origins o where o.id=c.id)
$$;
revoke all on function staygrubby.cook_deleted(uuid,uuid,timestamptz),staygrubby.tag_rankable(uuid,uuid),
 staygrubby.release_deleted_cook(uuid,uuid,uuid),staygrubby.release_deleted_recipe_cook(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb; e staygrubby.shared_cooks%rowtype; r staygrubby.recipes%rowtype;
 c staygrubby.recipe_cooks%rowtype; pid uuid;
begin
 -- A deleted cook no longer holds its place: the same post or tag can be made again.
 if action in('recreate','claim','decline') then
  perform staygrubby.release_deleted_cook(staygrubby.social_actor(),
   case when action='recreate' then (payload->>'postID')::uuid end,case when action<>'recreate' then (payload->>'eventID')::uuid end);
 end if;
 -- Every action is authenticated, authorized and size-checked by the predecessor first.
 result:=staygrubby.social_cooking_before_tag_prefill(action,payload);
 if action not in('create','update_selection','event','claim') then return result; end if;
 actor:=staygrubby.social_actor();
 if action in('create','update_selection') then
  if payload->'shareDetails'='true'::jsonb then
   update staygrubby.shared_cooks set metadata=metadata||'{"sharesDetails":true}'::jsonb
   where owner_id=actor and source_attempt_id=(payload->>'attemptID')::uuid and metadata->'sharesDetails' is distinct from 'true'::jsonb;
  end if;
  return result;
 end if;
 select * into e from staygrubby.shared_cooks where id=(payload->>'eventID')::uuid;
 pid:=staygrubby.shared_event_post(actor,e.id);
 if pid is not null then result:=result||jsonb_build_object('postID',pid); end if;
 if action='event' and e.owner_id<>actor then
  result:=result||jsonb_build_object('canRank',staygrubby.tag_rankable(actor,e.id));
 end if;
 if action='event' then return result; end if;
 if e.metadata->'sharesDetails'='true'::jsonb then
 result:=result||jsonb_build_object('details',staygrubby.shared_cook_details(e.owner_id,e.source_attempt_id));
 if result->'recipeSnapshot' is null then
  -- The tagger's own Recipe for this cook: the cook's recorded one, else the Dish's only Recipe.
  select x.* into r from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.id=a.recipe_id
   where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and staygrubby.recipe_visible(actor,x.id);
  if r.id is null and (select count(*) from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.dish_id=a.dish_id
    where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and a.recipe_id is null)=1 then
   select x.* into r from staygrubby.cooking_attempts a join staygrubby.recipes x on x.owner_id=a.account_id and x.dish_id=a.dish_id
    where a.account_id=e.owner_id and a.id=e.source_attempt_id and a.deleted_at is null and staygrubby.recipe_visible(actor,x.id);
  end if;
  if r.id is not null then
   insert into staygrubby.recipe_cooks(id,account_id,recipe_id,item_id,snapshot,recipe_revision)
    values((result->>'id')::uuid,actor,r.id,(result->>'itemID')::uuid,r.content,r.revision) on conflict(account_id,item_id) do nothing;
   select * into c from staygrubby.recipe_cooks where account_id=actor and item_id=(result->>'itemID')::uuid;
   result:=result||jsonb_build_object('recipeOriginID',c.id,'recipeSnapshot',c.snapshot);
  end if;
 end if;
 end if;
 -- The Recipe to copy from (recipes `fork` checks access again and keeps the creator's credit).
 if result->>'recipeOriginID' is not null then
  select * into c from staygrubby.recipe_cooks where account_id=actor and id=(result->>'recipeOriginID')::uuid;
  if staygrubby.recipe_visible(actor,c.recipe_id) then result:=result||jsonb_build_object('recipeID',c.recipe_id); end if;
 end if;
 return result;
end $$;

create or replace function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id)
    when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null)
   ||case when n.kind in('invited','joined') then jsonb_build_object('title',(select e.metadata->>'title' from staygrubby.shared_cooks e where e.id=n.target_id)) else '{}'::jsonb end
   ||case when n.kind='recipe_shared' and exists(select 1 from staygrubby.recipe_tags t join staygrubby.recipes r on r.id=t.recipe_id
     where t.recipe_id=n.target_id and t.account_id=owner and r.owner_id=n.actor_id and n.dedupe_key='recipe-tag:'||t.recipe_id::text||':'||owner::text)
    then jsonb_build_object('tagged',true,'title',(select r.content->>'title' from staygrubby.recipes r where r.id=n.target_id),
     'canRank',not exists(select 1 from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
      where c.account_id=owner and c.recipe_id=n.target_id and c.completed_at is not null)) else '{}'::jsonb end
   -- The post or Recipe a Ticket is about: its name and photo, only while this viewer can open it.
   ||coalesce((select jsonb_strip_nulls(jsonb_build_object('title',p.title,
      'photoPath',case when p.photo_ready then p.photo_path end)) from staygrubby.social_posts p
     where p.id=case when n.kind in('like','recreated','post_shared') then n.target_id
       when n.kind='comment' then (select c.post_id from staygrubby.social_comments c where c.id=n.target_id)
       when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end
      and staygrubby.social_can_view(owner,p.id)),'{}'::jsonb)
   ||case when n.kind='recipe_shared' then coalesce((select jsonb_strip_nulls(jsonb_build_object('title',r.content->>'title','photoID',r.content->>'photoID'))
     from staygrubby.recipes r where r.id=n.target_id and staygrubby.recipe_visible(owner,r.id)),'{}'::jsonb) else '{}'::jsonb end
   ||case when n.kind='invited' then jsonb_build_object('canRank',staygrubby.tag_rankable(owner,n.target_id)) else '{}'::jsonb end card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;

create or replace function staygrubby.cook_original(origin uuid) returns table(creator_id uuid,post_id uuid)
language sql stable security definer set search_path='' as $$
 with recursive chain as (
  select o.creator_id,o.post_id,1 depth from staygrubby.cooking_origins o
  where o.id=origin and o.kind='recreated' and o.creator_id is not null and o.post_id is not null
  union all
  select up.creator_id,up.post_id,chain.depth+1 from chain
  join staygrubby.social_posts p on p.id=chain.post_id
  join staygrubby.cooking_attempts made on made.account_id=p.author_id and made.id=p.source_attempt_id
  cross join lateral (
   select o.creator_id,coalesce(o.post_id,o.made_post_id) post_id from staygrubby.cooking_origins o
   join staygrubby.cooking_attempts a on a.account_id=o.account_id and a.id=o.attempt_id
   where o.account_id=p.author_id and o.kind='recreated' and o.completed_at is not null
    and o.creator_id is not null and coalesce(o.post_id,o.made_post_id) is not null and a.dish_id=made.dish_id
    and (a.id=made.id or not exists(select 1 from staygrubby.cooking_attempts earlier
     where earlier.account_id=a.account_id and earlier.dish_id=a.dish_id and earlier.sequence_number<a.sequence_number))
   order by (a.id=made.id) desc,o.completed_at limit 1
  ) up
  where chain.depth<16
 )
 select chain.creator_id,chain.post_id from chain order by depth desc limit 1
$$;

create or replace function staygrubby.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); creator uuid; target uuid; post uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action not in ('mine','dish','recipe','post') or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 creator:=actor;
 if action='dish' then
  begin target:=(payload->>'dishID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=target) then
   raise exception 'Dish unavailable' using errcode='42501'; end if;
 elsif action='recipe' then
  begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.id=target) then
   raise exception 'Recipe unavailable' using errcode='42501'; end if;
 elsif action='post' then
  begin post:=(payload->>'postID')::uuid; exception when others then post:=null; end;
  if post is null or not staygrubby.social_can_view(actor,post) then
   raise exception 'Post unavailable' using errcode='42501'; end if;
  -- The post's own Dish, through its source cook; a post without a source cook has no Dish to count.
  select p.author_id,src.dish_id into creator,target from staygrubby.social_posts p
  left join staygrubby.cooking_attempts src on src.account_id=p.author_id and src.id=p.source_attempt_id
  where p.id=post;
  if target is null then return jsonb_build_object('remakes',0,'cooks',0); end if;
  action:='dish';
 elsif payload is distinct from '{}'::jsonb then
  raise exception 'Invalid request' using errcode='22023';
 end if;

 with links as (
  -- Make My Version from one of the creator's posts.
  select o.account_id cook, o.attempt_id, src.dish_id source_dish, null::uuid source_recipe
  from staygrubby.cooking_origins o
  left join staygrubby.social_posts p on p.id=coalesce(o.post_id,o.made_post_id)
  left join staygrubby.cooking_attempts src on src.account_id=creator and src.id=p.source_attempt_id
  where o.creator_id=creator and o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null
  union all
  -- Cooked from the creator's Recipe.
  select rc.account_id, rc.attempt_id, r.dish_id, r.id
  from staygrubby.recipes r join staygrubby.recipe_cooks rc on rc.recipe_id=r.id
  where r.owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
  union all
  -- Cooked from a private copy of the creator's Recipe.
  select rc.account_id, rc.attempt_id, src.dish_id, f.source_recipe_id
  from staygrubby.recipe_forks f join staygrubby.recipe_cooks rc on rc.recipe_id=f.recipe_id
  left join staygrubby.recipes src on src.id=f.source_recipe_id
  where f.source_owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
 ), eligible as (
  select distinct l.cook, c.id attempt_id from links l
  join staygrubby.accounts a on a.id=l.cook and a.status='active'
  join staygrubby.cooking_attempts linked on linked.account_id=l.cook and linked.id=l.attempt_id
  join staygrubby.cooking_attempts c on c.account_id=l.cook and c.dish_id=linked.dish_id and c.deleted_at is null
  where l.cook<>creator
   and (action='mine' or (action='dish' and l.source_dish=target) or (action='recipe' and l.source_recipe=target))
   and not exists(select 1 from staygrubby.social_blocks b
     where (b.blocker_id=creator and b.blocked_id=l.cook) or (b.blocker_id=l.cook and b.blocked_id=creator))
 )
 select jsonb_build_object('remakes',count(*),'cooks',count(distinct cook)) into result from eligible;
 return result;
end $$;

create or replace function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb;
begin
 -- A Recipe tag's Ticket reuses its own reservation: a deleted cook gives it back.
 if action='begin' then perform staygrubby.release_deleted_recipe_cook(staygrubby.recipe_operation_actor(action),(payload->>'originID')::uuid); end if;
 result:=staygrubby.recipe_api_before_diet_index(action,payload);
 if action is distinct from 'library_index' or jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 actor:=staygrubby.recipe_operation_actor(action);
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(
   case when r.id is not null and jsonb_typeof(r.content->'dietary')='array'
    then t.e||jsonb_build_object('dietary',r.content->'dietary') else t.e end order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join staygrubby.recipes r on r.id=(t.e->>'recipeID')::uuid and staygrubby.recipe_visible(actor,r.id);
 return result;
end $$;
notify pgrst,'reload schema';
commit;
-- Shared link previews show the food (owner request, Guy, December 30, 2026): when a StayGrubby link is shared
-- in Messages, Instagram and similar apps, the preview shows the Dish or Recipe name and its photo.
--
-- Those apps read a link without signing in, so this is the one signed-out read in the product. It is kept
-- narrow:
-- 1. staygrubby.link_preview returns only a title and one already-shared photo's Storage location, for one exact
--    post or Recipe ID. It never returns a person, score, description, note, ingredient or list.
-- 2. It answers only when any signed-in account could open the item: published/shared, active, not deleted or
--    hidden, and the owner's share_audience is 'public'. Sous Chefs only, private, hidden, deleted and unknown
--    items all return null, so a preview cannot tell them apart. There is no viewer, so blocks cannot apply.
-- 3. Only service_role may call it (the link-preview Edge Function). anon and authenticated gain nothing, and no
--    policy, bucket, table or existing function changes.
-- A Recipe without its own photo uses the photo of the owner's newest public post that shares that Recipe; a
-- private cooking photo is never used.
-- Additive: two new functions. No table, column, index or data change, no growth. Reverting = drop both.
begin;

create function staygrubby.link_preview(kind text,target uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare owner uuid; result jsonb; photo text; recipe uuid; food jsonb;
begin
 if kind is null or kind not in ('post','recipe','post_recipe') or target is null then return null; end if;
 if kind='recipe' then
  select r.owner_id,r.id,r.content into owner,recipe,food from staygrubby.recipes r
  where r.id=target and r.moderation_state='active' and r.visibility='friends';
 else
  select p.author_id,case when p.photo_ready then p.photo_path end,jsonb_build_object('title',p.title) into owner,photo,food
  from staygrubby.social_posts p where p.id=target and p.published and p.deleted_at is null and p.moderation_state='active';
  if kind='post_recipe' and owner is not null then
   select r.id,v.content into recipe,food from staygrubby.post_recipes s
   join staygrubby.recipes r on r.id=s.recipe_id and r.owner_id=owner and r.moderation_state='active' and r.visibility='friends'
   join staygrubby.recipe_revisions v on v.recipe_id=s.recipe_id and v.revision=s.recipe_revision
   where s.post_id=target;
   if recipe is null then return null; end if;
  end if;
 end if;
 if owner is null or not exists(select 1 from staygrubby.accounts a join staygrubby.profiles p on p.account_id=a.id
  where a.id=owner and a.status='active' and p.social_state='active' and p.deleted_at is null and p.share_audience='public') then return null; end if;
 if nullif(btrim(food->>'title'),'') is null then return null; end if;
 result:=jsonb_build_object('title',left(btrim(food->>'title'),200));
 if photo is not null then return result||jsonb_build_object('bucket','social-photos','path',photo); end if;
 if recipe is null then return result; end if;
 select f.path into photo from staygrubby.recipe_photos f where f.id::text=food->>'photoID' and f.owner_id=owner and f.ready;
 if photo is not null then return result||jsonb_build_object('bucket','recipe-photos','path',photo); end if;
 select p.photo_path into photo from staygrubby.post_recipes s join staygrubby.social_posts p on p.id=s.post_id
 where s.recipe_id=recipe and p.author_id=owner and p.published and p.deleted_at is null and p.moderation_state='active' and p.photo_ready
 order by p.created_at desc,p.id desc limit 1;
 if photo is not null then return result||jsonb_build_object('bucket','social-photos','path',photo); end if;
 return result;
end $$;
revoke all on function staygrubby.link_preview(text,uuid) from public,anon,authenticated,service_role;

create function api.link_preview(kind text,target uuid) returns jsonb
language sql stable security definer set search_path='' as $$ select staygrubby.link_preview(kind,target) $$;
revoke all on function api.link_preview(text,uuid) from public,anon,authenticated;
grant execute on function api.link_preview(text,uuid) to service_role;

notify pgrst,'reload schema';
commit;
-- Total Sous Remakes at the top of every Kitchen (owner request, Guy, January 1, 2027: "add a total remakes
-- to the my kitchen view somewhere towards the top ... counts all sous remakes from recipes to dishes but not
-- if that person makes it, only other people on the app; if it's public it can be people they're not even
-- sous with").
--
-- * staygrubby.sous_remake_cooks(creator): the existing counting rule moved, unchanged, out of sous_remakes
--   into one helper no client can execute, so every count uses the same rule: saved, non-deleted cooks by
--   other active accounts made from the creator's posts, Recipes or copies of them; never the creator's own
--   cooks, and never a blocked person's. Being Sous Chefs is not required: whoever could open the Dish or
--   Recipe could make it, and that stays decided by social_can_view / recipe_visible when they make it.
-- * sous_remakes reads the helper; actions, permissions and results are unchanged.
-- * kitchen 'summary' adds `sousRemakeCount` for someone else's Kitchen. Only the total is sent, to people who
--   can already open that Kitchen: never who remade something or which Dish or Recipe it was.
--
-- Additive and read-only: no table, column, index, policy, grant or row change. Growth: none (computed on
-- demand). Older app builds ignore the new key. Never raises 40001/40P01.
-- Rollback: restore sous_remakes from 20261229133323 and kitchen from 20261225205027, then drop the helper.
begin;
create function staygrubby.sous_remake_cooks(creator uuid)
returns table(cook uuid,attempt_id uuid,source_dish uuid,source_recipe uuid)
language sql stable security definer set search_path='' as $$
 with links as (
  -- Make My Version from one of the creator's posts.
  select o.account_id cook, o.attempt_id, src.dish_id source_dish, null::uuid source_recipe
  from staygrubby.cooking_origins o
  left join staygrubby.social_posts p on p.id=coalesce(o.post_id,o.made_post_id)
  left join staygrubby.cooking_attempts src on src.account_id=creator and src.id=p.source_attempt_id
  where o.creator_id=creator and o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null
  union all
  -- Cooked from the creator's Recipe.
  select rc.account_id, rc.attempt_id, r.dish_id, r.id
  from staygrubby.recipes r join staygrubby.recipe_cooks rc on rc.recipe_id=r.id
  where r.owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
  union all
  -- Cooked from a private copy of the creator's Recipe.
  select rc.account_id, rc.attempt_id, src.dish_id, f.source_recipe_id
  from staygrubby.recipe_forks f join staygrubby.recipe_cooks rc on rc.recipe_id=f.recipe_id
  left join staygrubby.recipes src on src.id=f.source_recipe_id
  where f.source_owner_id=creator and rc.completed_at is not null and rc.attempt_id is not null
 )
 select distinct l.cook, c.id attempt_id, l.source_dish, l.source_recipe from links l
  join staygrubby.accounts a on a.id=l.cook and a.status='active'
  join staygrubby.cooking_attempts linked on linked.account_id=l.cook and linked.id=l.attempt_id
  join staygrubby.cooking_attempts c on c.account_id=l.cook and c.dish_id=linked.dish_id and c.deleted_at is null
  where l.cook<>creator
   and not exists(select 1 from staygrubby.social_blocks b
     where (b.blocker_id=creator and b.blocked_id=l.cook) or (b.blocker_id=l.cook and b.blocked_id=creator))
$$;
revoke all on function staygrubby.sous_remake_cooks(uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.sous_remakes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=staygrubby.social_actor(); creator uuid; target uuid; post uuid; result jsonb;
begin
 if actor is null or not exists(select 1 from staygrubby.accounts where id=actor and status='active') then
  raise exception 'Account unavailable' using errcode='42501'; end if;
 if action not in ('mine','dish','recipe','post') or octet_length(coalesce(payload,'{}'::jsonb)::text)>512 then
  raise exception 'Invalid request' using errcode='22023'; end if;
 creator:=actor;
 if action='dish' then
  begin target:=(payload->>'dishID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.dishes d where d.account_id=actor and d.id=target) then
   raise exception 'Dish unavailable' using errcode='42501'; end if;
 elsif action='recipe' then
  begin target:=(payload->>'recipeID')::uuid; exception when others then target:=null; end;
  if target is null or not exists(select 1 from staygrubby.recipes r where r.owner_id=actor and r.id=target) then
   raise exception 'Recipe unavailable' using errcode='42501'; end if;
 elsif action='post' then
  begin post:=(payload->>'postID')::uuid; exception when others then post:=null; end;
  if post is null or not staygrubby.social_can_view(actor,post) then
   raise exception 'Post unavailable' using errcode='42501'; end if;
  -- The post's own Dish, through its source cook; a post without a source cook has no Dish to count.
  select p.author_id,src.dish_id into creator,target from staygrubby.social_posts p
  left join staygrubby.cooking_attempts src on src.account_id=p.author_id and src.id=p.source_attempt_id
  where p.id=post;
  if target is null then return jsonb_build_object('remakes',0,'cooks',0); end if;
  action:='dish';
 elsif payload is distinct from '{}'::jsonb then
  raise exception 'Invalid request' using errcode='22023';
 end if;

 select jsonb_build_object('remakes',count(*),'cooks',count(distinct cook)) into result from (
  select distinct e.cook,e.attempt_id from staygrubby.sous_remake_cooks(creator) e
  where action='mine' or (action='dish' and e.source_dish=target) or (action='recipe' and e.source_recipe=target)) counted;
 return result;
end $$;

create or replace function staygrubby.kitchen(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); target uuid; people jsonb; result jsonb;
begin
 if action is null or action not in ('summary','sous_chefs') or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024
  or coalesce(payload->>'peerID','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
 then raise exception 'Invalid Kitchen request' using errcode='22023'; end if;
 target:=(payload->>'peerID')::uuid;
 if not staygrubby.kitchen_readable(viewer,target) or staygrubby.social_person(viewer,target) is null
 then raise exception 'Kitchen unavailable' using errcode='42501'; end if;

 if action='sous_chefs' then
  select coalesce(jsonb_agg(r.card order by r.username),'[]'::jsonb) into people from (
   select p.username,c.card from staygrubby.kitchen_sous_chefs(target) s
   join staygrubby.profiles p on p.account_id=s.account_id
   cross join lateral (select staygrubby.social_person(viewer,s.account_id) card) c
   where c.card is not null and p.username>coalesce(payload->>'afterUsername','')
   order by p.username limit 50) r;
  return jsonb_build_object('people',people,'selfID',viewer,
   'nextCursor',case when jsonb_array_length(people)=50 then people->49->>'username' end);
 end if;

 with visible as materialized (
  select p.id,p.created_at,p.score_text::numeric score,a.dish_id from staygrubby.social_posts p
  join staygrubby.cooking_attempts a on a.account_id=p.author_id and a.id=p.source_attempt_id and a.deleted_at is null
  where p.author_id=target and p.published and p.deleted_at is null and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
 ), best as (
  select distinct on (dish_id) id,score,created_at from visible where score is not null
  order by dish_id,score desc,created_at desc,id desc
 ), signature as (select id,score,created_at from best order by score desc,created_at desc,id desc limit 3),
 recent as (select id,created_at from visible order by created_at desc,id desc limit 3)
 select jsonb_build_object(
  'sousChefCount',(select count(*) from staygrubby.kitchen_sous_chefs(target) s where staygrubby.social_person(viewer,s.account_id) is not null),
  'dishCount',(select count(distinct dish_id) from visible),
  'cookCount',(select count(*) from visible),
  'sousRemakeCount',(select count(distinct (r.cook,r.attempt_id)) from staygrubby.sous_remake_cooks(target) r),
  'signature',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by score desc,created_at desc,id desc),'[]'::jsonb) from signature),
  'recent',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by created_at desc,id desc),'[]'::jsonb) from recent))
 into result;
 return result;
end $$;
notify pgrst,'reload schema';
commit;
-- Discover (post-launch update; owner decisions December 16, 2026 and January 1, 2027: "the discover page
-- [is] the one with all options in the search line ... built for discovery"; POST_LAUNCH_MAJOR_UPDATE_PLAN.md
-- §3.1-3.3). Four new read-only `social_feed` actions for the Discover side of The Pass:
--   discover          {asOf, offset, cuisine?, course?} -> {posts:[social_post_card], hasMore}
--   discover_home     {}                                -> {facets:[{kind,value,count}], recipes:[entry], people:[person]}
--   discover_recipes  {cuisine?, course?, kind?}        -> {entries:[entry]}   (up to 25)
--   discover_search   {query, kind?}                           -> {posts, entries, people, cuisines:[{value,count}]}
--
-- Safe migration (AGENTS.md workflow): read-only and additive. `social_feed_before_discover` keeps the
-- current `social_feed` body byte-for-byte (internal, no grants) and `social_feed` gains one branch in
-- front of it, so every existing action behaves exactly as before and shipped builds are unaffected.
-- Two internal helper functions (no grants). No table, column, index, extension, grant change or write
-- (growth: none). Existing indexes cover the reads at today's size (43 posts, 22 shared Recipes); search
-- uses bounded substring matching over the capped candidate sets. pg_trgm indexes wait until search cost
-- shows up (plan §2), each as its own safe migration.
--
-- Audience: only what the viewer may already open. Posts: `social_can_view` (active accounts and
-- profiles, no block either way), creator shares publicly (profiles.share_audience='public'), published,
-- active, not deleted, not the viewer's own, and with a photo or a Recipe. Recipes: `recipe_visible`
-- (visibility='friends', moderation active), owner shares publicly, owner is not the viewer and
-- `social_person` is visible (blocks). People: `social_person` (discoverable, active, unblocked), public,
-- not the viewer, not already a Sous Chef, with at least one eligible post. Sous Chefs only posts and
-- private Recipes never appear. Private Grub Rank data is never read here (taste fit happens on device).
--
-- Post score = (1 + Hands + 2*comments + 4*Sous Remakes + 3*Recipe saves) / (age in hours + 2)^1.4,
-- x1.5 when the creator has 3 or fewer published posts; a creator's third and later candidates are halved
-- at each step so one person can't fill a page. Candidates: the 500 newest eligible posts at `asOf`
-- (epoch seconds of the client's first page); `offset` 0..475 in steps the client chooses. Pages are
-- stable because age is measured from asOf. Recipe order: cooks by other people and saves first, then
-- newest; a Recipe nobody has cooked yet still shows, below cooked ones.
-- `kind` ('recipe' | 'component', from Recipe content, default 'recipe') lets Build a Dish ask for public
-- components only; each entry carries it. Cuisine values: posts store {"id","label"} (or a plain string on older rows), Recipes a plain label;
-- both are compared case-insensitively by label. Never raises 40001/40P01.
begin;

create function staygrubby.social_feed_before_discover(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $function$
declare viewer uuid:=staygrubby.social_actor(); source staygrubby.social_posts%rowtype;
 dish uuid; rows jsonb; ranked boolean:=payload->>'order'='highestRated';
begin
 if action is distinct from 'dish' then return staygrubby.social_feed_before_dish_cooks(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>2048
  or coalesce(payload->>'order','recent') not in ('recent','highestRated')
  or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null))
  or (ranked and payload->>'beforeID' is not null and payload->>'beforeScore' is null)
 then raise exception 'Invalid Dish page' using errcode='22023'; end if;
 select * into source from staygrubby.social_posts p
  where p.id=(payload->>'postID')::uuid and staygrubby.social_can_view(viewer,p.id);
 if source.id is null then raise exception 'Dish unavailable' using errcode='42501'; end if;
 select a.dish_id into dish from staygrubby.cooking_attempts a join staygrubby.dishes d
  on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
  where a.account_id=source.author_id and a.id=source.source_attempt_id and a.deleted_at is null;
 select coalesce(jsonb_agg(page.card order by page.score desc,page.created_at desc,page.id desc),'[]'::jsonb) into rows from (
  select p.id,p.created_at,case when ranked then coalesce(p.score_text::numeric,-1) else 0 end score,
   staygrubby.social_post_card(viewer,p.id) card
  from staygrubby.cooking_attempts a join staygrubby.social_posts p
   on p.author_id=a.account_id and p.source_attempt_id=a.id
  where a.account_id=source.author_id and a.dish_id=dish and a.deleted_at is null
   and p.id<>source.id and p.deleted_at is null and p.published and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeID' is null or
    (case when ranked then coalesce(p.score_text::numeric,-1) else 0 end,p.created_at,p.id) <
    (case when ranked then (payload->>'beforeScore')::numeric else 0 end,
     to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by score desc,p.created_at desc,p.id desc limit 25
 ) page;
 return jsonb_build_object('posts',rows);
end $function$;
revoke all on function staygrubby.social_feed_before_discover(text,jsonb) from public,anon,authenticated,service_role;

-- Eligible Discover posts for a viewer at a moment (newest first, at most 500). Internal.
create function staygrubby.discover_posts(viewer uuid, as_of timestamptz)
returns table(id uuid, author_id uuid, created_at timestamptz, title text, cuisine text, course text)
language sql stable security definer set search_path='' as $function$
 select p.id,p.author_id,p.created_at,p.title,
  case jsonb_typeof(p.safe_metadata->'cuisine') when 'object' then p.safe_metadata->'cuisine'->>'label'
   when 'string' then p.safe_metadata->>'cuisine' end,
  case jsonb_typeof(p.safe_metadata->'course') when 'string' then p.safe_metadata->>'course' end
 from staygrubby.social_posts p
 join staygrubby.profiles pr on pr.account_id=p.author_id and pr.share_audience='public'
 where viewer is not null and p.published and p.deleted_at is null and p.moderation_state='active' and p.created_at<=as_of
  and p.author_id<>viewer
  and (p.photo_path is not null or exists(select 1 from staygrubby.post_recipes r where r.post_id=p.id))
  and staygrubby.social_can_view(viewer,p.id)
 order by p.created_at desc,p.id desc limit 500
$function$;
revoke all on function staygrubby.discover_posts(uuid,timestamptz) from public,anon,authenticated,service_role;

-- Public Recipes a viewer may open, as Recipe-row entries with their cook count (at most 500 newest). Internal.
create function staygrubby.discover_recipes(viewer uuid)
returns table(id uuid, title text, cuisine text, course text, kind text, cooks bigint, updated_at timestamptz, entry jsonb)
language sql stable security definer set search_path='' as $function$
 select r.id,r.content->>'title',r.content->>'cuisine',r.content->>'course',coalesce(r.content->>'kind','recipe'),c.n,r.updated_at,
  jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title',
   'course',r.content->>'course','cuisine',r.content->>'cuisine','revision',r.revision,
   'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
   'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
   'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins',
   'photoID',r.content->>'photoID','source',r.content->>'source','cooked',c.n>0,'cooks',c.n,
   'kind',coalesce(r.content->>'kind','recipe'),
   'author',staygrubby.social_person(viewer,r.owner_id))
 from (select * from staygrubby.recipes x where x.visibility='friends' and x.moderation_state='active'
        and x.owner_id<>viewer order by x.updated_at desc,x.id desc limit 500) r
 join staygrubby.profiles pr on pr.account_id=r.owner_id and pr.share_audience='public'
 cross join lateral (select
   (select count(*) from staygrubby.recipe_cooks k where k.recipe_id=r.id and k.account_id<>r.owner_id
     and k.completed_at is not null and k.attempt_id is not null)
  +(select count(*) from staygrubby.recipe_forks f where f.source_recipe_id=r.id) n) c
 where viewer is not null and staygrubby.recipe_visible(viewer,r.id) and staygrubby.social_person(viewer,r.owner_id) is not null
$function$;
revoke all on function staygrubby.discover_recipes(uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_feed(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $function$
declare viewer uuid:=staygrubby.social_actor(); as_of timestamptz; skip numeric; rows jsonb; more boolean;
 want_cuisine text; want_course text; want_kind text; q text; pattern text; result jsonb;
begin
 if action is null or action not in ('discover','discover_home','discover_recipes','discover_search') then
  return staygrubby.social_feed_before_discover(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>512
 then raise exception 'Invalid Discover request' using errcode='22023'; end if;
 if viewer is null or not exists(select 1 from staygrubby.accounts where id=viewer and status='active')
 then raise exception 'Account unavailable' using errcode='42501'; end if;
 want_cuisine:=nullif(btrim(payload->>'cuisine'),''); want_course:=nullif(btrim(payload->>'course'),'');
 want_kind:=nullif(btrim(payload->>'kind'),'');
 if length(want_cuisine)>60 or length(want_course)>40 or want_kind not in ('recipe','component') then raise exception 'Invalid Discover request' using errcode='22023'; end if;

 if action='discover' then
  if jsonb_typeof(payload->'asOf') is distinct from 'number'
   or (payload ? 'offset' and jsonb_typeof(payload->'offset') is distinct from 'number')
  then raise exception 'Invalid Discover page' using errcode='22023'; end if;
  skip:=coalesce((payload->>'offset')::numeric,0);
  if skip<0 or skip>475 or skip<>floor(skip) or (payload->>'asOf')::numeric not between 0 and 100000000000
  then raise exception 'Invalid Discover page' using errcode='22023'; end if;
  as_of:=least(to_timestamp((payload->>'asOf')::double precision),now());
  with candidates as (
   select c.* from staygrubby.discover_posts(viewer,as_of) c
   where (want_cuisine is null or lower(c.cuisine)=lower(want_cuisine))
    and (want_course is null or lower(c.course)=lower(want_course))
  ), hands as (
   select l.post_id,count(*) n from staygrubby.social_likes l join candidates c on c.id=l.post_id group by 1
  ), talk as (
   select m.post_id,count(*) n from staygrubby.social_comments m join candidates c on c.id=m.post_id
   where m.deleted_at is null and m.moderation_state='active' group by 1
  ), remakes as (
   select o.post_id,count(*) n from staygrubby.cooking_origins o join candidates c on c.id=o.post_id
   where o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null and o.account_id<>c.author_id group by 1
  ), saves as (
   select f.source_post_id post_id,count(*) n from staygrubby.recipe_forks f join candidates c on c.id=f.source_post_id group by 1
  ), creators as (
   select a.author_id,(select count(*) from staygrubby.social_posts p
    where p.author_id=a.author_id and p.published and p.deleted_at is null)<=3 newcomer
   from (select distinct author_id from candidates) a
  ), scored as (
   select c.id,c.author_id,c.created_at,
    (1+coalesce(h.n,0)+2*coalesce(t.n,0)+4*coalesce(r.n,0)+3*coalesce(s.n,0))::double precision
     / power(greatest(extract(epoch from (as_of-c.created_at)),0)/3600.0+2,1.4)
     * case when w.newcomer then 1.5 else 1 end base
   from candidates c join creators w on w.author_id=c.author_id
   left join hands h on h.post_id=c.id left join talk t on t.post_id=c.id
   left join remakes r on r.post_id=c.id left join saves s on s.post_id=c.id
  ), ranked as (
   select s.id,s.created_at,s.base*power(0.5,greatest(row_number() over (partition by s.author_id order by s.base desc,s.id)-2,0)) score
   from scored s
  ), page as (
   select x.id,row_number() over (order by x.score desc,x.created_at desc,x.id desc) n
   from (select * from ranked order by score desc,created_at desc,id desc offset skip limit 26) x
  )
  select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,page.id) order by page.n) filter (where page.n<=25),'[]'::jsonb),
   coalesce(bool_or(page.n>25),false)
  into rows,more from page;
  return jsonb_build_object('posts',rows,'hasMore',more);
 end if;

 if action='discover_recipes' then
  select coalesce(jsonb_agg(x.entry order by x.cooks desc,x.updated_at desc,x.id),'[]'::jsonb) into rows from (
   select r.* from staygrubby.discover_recipes(viewer) r
   where (want_kind is null or r.kind=want_kind) and (want_cuisine is null or lower(r.cuisine)=lower(want_cuisine))
    and (want_course is null or lower(r.course)=lower(want_course))
   order by r.cooks desc,r.updated_at desc,r.id limit 25) x;
  return jsonb_build_object('entries',rows);
 end if;

 if action='discover_home' then
  with posts as (select * from staygrubby.discover_posts(viewer,now())),
  recipes as (select * from staygrubby.discover_recipes(viewer)),
  facets as (
   select 'cuisine' kind,initcap(lower(v)) value,count(*) n from (
    select cuisine v from posts where cuisine is not null union all select cuisine from recipes where cuisine is not null) a
   group by 2
   union all
   select 'course',lower(v),count(*) from (
    select course v from posts where course is not null union all select course from recipes where course is not null) b
   group by 2
  )
  select jsonb_build_object(
   'facets',(select coalesce(jsonb_agg(jsonb_build_object('kind',f.kind,'value',f.value,'count',f.n) order by f.n desc,f.kind,f.value),'[]'::jsonb)
    from (select * from facets order by n desc,kind,value limit 16) f),
   'recipes',(select coalesce(jsonb_agg(r.entry order by r.cooks desc,r.updated_at desc,r.id),'[]'::jsonb)
    from (select * from recipes order by cooks desc,updated_at desc,id limit 3) r),
   'people',(select coalesce(jsonb_agg(p.person order by p.n desc,p.latest desc,p.author_id),'[]'::jsonb) from (
     select * from (
      select a.author_id,count(*) n,max(a.created_at) latest,staygrubby.social_person(viewer,a.author_id) person
      from posts a group by a.author_id) g
     where g.person is not null and g.person->>'relationship' in ('none','incoming')
     order by g.n desc,g.latest desc,g.author_id limit 10) p))
  into result;
  return result;
 end if;

 -- discover_search
 q:=lower(btrim(coalesce(payload->>'query','')));
 if left(q,1) in ('@','#') then q:=btrim(substr(q,2)); end if;
 if length(q)<2 or length(q)>60 then raise exception 'Invalid search' using errcode='22023'; end if;
 pattern:='%'||replace(replace(replace(q,'\','\\'),'%','\%'),'_','\_')||'%';
 with posts as (select * from staygrubby.discover_posts(viewer,now())),
 recipes as (select * from staygrubby.discover_recipes(viewer) r where want_kind is null or r.kind=want_kind)
 select jsonb_build_object(
  'posts',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,x.id) order by x.created_at desc,x.id),'[]'::jsonb) from (
    select id,created_at from posts where lower(title) like pattern or lower(coalesce(cuisine,'')) like pattern
    order by created_at desc,id limit 10) x),
  'entries',(select coalesce(jsonb_agg(x.entry order by x.cooks desc,x.updated_at desc,x.id),'[]'::jsonb) from (
    select * from recipes where lower(coalesce(title,'')) like pattern or lower(coalesce(cuisine,'')) like pattern
    order by cooks desc,updated_at desc,id limit 10) x),
  'people',(select coalesce(jsonb_agg(x.person order by x.username),'[]'::jsonb) from (
    select staygrubby.social_person(viewer,p.account_id) person,p.username from staygrubby.profiles p
    where p.account_id<>viewer and p.deleted_at is null and p.social_state='active' and p.username is not null
     and (lower(p.username) like pattern or lower(coalesce(p.display_name,'')) like pattern)
     and staygrubby.social_person(viewer,p.account_id) is not null
    order by p.username limit 10) x),
  'cuisines',(select coalesce(jsonb_agg(jsonb_build_object('value',x.value,'count',x.n) order by x.n desc,x.value),'[]'::jsonb) from (
    select initcap(lower(v)) value,count(*) n from (
     select cuisine v from posts where cuisine is not null union all select cuisine from recipes where cuisine is not null) a
    where lower(v) like pattern group by 1 order by 2 desc,1 limit 5) x))
 into result;
 return result;
end $function$;

commit;
-- Recipe Components and Made with (owner-approved January 1, 2027; RECIPE_COMPONENTS_PLAN.md).
-- A Component is an ordinary Recipe marked `content.kind = 'component'`. It never belongs to a Dish
-- and is never ranked. A Recipe built from Components keeps its own full copy plus `content.madeWith`,
-- up to 20 entries of {title, recipeID?, revision?, batch?, creatorName?}.
-- Additive: no table, column, row, RLS policy or ranking change, and no backfill. Growth: at most a
-- few KB inside existing canonical Recipe rows. Errors never use 40001/40P01.
--  1. recipe_content validates the two keys (it drops unknown keys).
--  2. Shipped builds rewrite a Recipe without them, so Save keeps the stored values when a key is
--     absent. `kind: "recipe"` and an empty `madeWith` clear them.
--  3. A trigger keeps a Component without a Dish on every path. A shipped build can still cook one:
--     that cook keeps its own new Dish and its exact Recipe snapshot.
--  4. `components` ranks the actor's own and visible Components for a search or a described Dish.
--     Visibility is the existing recipe_visible rule (owner, Sous Chefs, public; never blocked pairs).
--  5. `component_version` reads the revision a Dish was made with: the owner's own, or one the
--     actor's own Recipe cites while the Component is still visible to them.
begin;

alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_kind;
revoke all on function staygrubby.recipe_content_before_kind(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_kind(value); x jsonb; made jsonb:='[]'; ids text[]:='{}'; rid text;
begin
 if value ? 'kind' and value->'kind'<>'null'::jsonb then
  if value->'kind' not in('"recipe"'::jsonb,'"component"'::jsonb) then raise exception 'Invalid recipe kind' using errcode='22023'; end if;
  if value->>'kind'='component' then clean:=clean||'{"kind":"component"}'::jsonb; end if;
 end if;
 if value ? 'madeWith' and value->'madeWith'<>'null'::jsonb then
  if jsonb_typeof(value->'madeWith')<>'array' or jsonb_array_length(value->'madeWith')>20 then raise exception 'Invalid components' using errcode='22023'; end if;
  for x in select item from jsonb_array_elements(value->'madeWith') item loop
   rid:=lower(x->>'recipeID');
   if jsonb_typeof(x)<>'object' or jsonb_typeof(x->'title') is distinct from 'string' or length(btrim(x->>'title')) not between 1 and 200
    or (x ? 'creatorName' and (jsonb_typeof(x->'creatorName') not in('string','null') or length(coalesce(x->>'creatorName',''))>100))
    or (x ? 'batch' and x->'batch'<>'null'::jsonb and (jsonb_typeof(x->'batch')<>'string' or x->>'batch' !~ '^[1-9][0-9]{0,3}(/[1-9][0-9]{0,2})?$'))
    or (rid is not null and (rid !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' or rid=any(ids)
      or jsonb_typeof(x->'revision') is distinct from 'number' or x->>'revision' !~ '^[1-9][0-9]{0,8}$'))
   then raise exception 'Invalid component' using errcode='22023'; end if;
   if rid is not null then ids:=array_append(ids,rid); end if;
   made:=made||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('title',btrim(x->>'title'),'recipeID',rid,
    'revision',case when rid is not null then (x->>'revision')::integer end,'batch',x->>'batch','creatorName',nullif(btrim(x->>'creatorName'),''))));
  end loop;
  if jsonb_array_length(made)>0 then clean:=clean||jsonb_build_object('madeWith',made); end if;
 end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

-- IDs are not prose: screen the Made with names, not their UUIDs.
create or replace function staygrubby.check_shared_recipe_text(content jsonb) returns void
language sql immutable set search_path='' as $$
 select staygrubby.check_public_text(t.value #>> '{}')
 from (select jsonb_path_query(content - array['photoID','externalURL','allergens','metadataOrigins','metadataEvidence','madeWith','kind'],
   'strict $.** ? (@.type() == "string")') value
  union all select jsonb_path_query(content,'lax $.madeWith[*].title')) t
$$;

create function staygrubby.component_has_no_dish() returns trigger
language plpgsql set search_path='' as $$
begin
 if new.content->>'kind'='component' then new.dish_id:=null; end if;
 return new;
end $$;
revoke all on function staygrubby.component_has_no_dish() from public,anon,authenticated;
create trigger component_has_no_dish before insert or update of dish_id,content on staygrubby.recipes
 for each row execute function staygrubby.component_has_no_dish();

create index recipes_components on staygrubby.recipes(owner_id,id) where content->>'kind'='component';
create index recipes_made_with on staygrubby.recipes using gin((content->'madeWith') jsonb_path_ops) where content ? 'madeWith';

-- Dishes' Recipes that use a Component: a count only, never whose.
create function staygrubby.component_uses(component uuid) returns integer
language sql stable security definer set search_path='' as $$
 select count(*)::integer from staygrubby.recipes r
 where r.content ? 'madeWith' and r.content->'madeWith' @> jsonb_build_array(jsonb_build_object('recipeID',component::text))
$$;
revoke all on function staygrubby.component_uses(uuid) from public,anon,authenticated;

-- The actor's own Components and the best visible ones, up to 30 of each, best first.
-- `match` returns only Components with a word in common (typed search).
create function staygrubby.component_candidates(actor uuid,asked text,match boolean) returns jsonb
language sql stable security definer set search_path='' as $$
 with words as (
  select distinct case when length(w)>3 then regexp_replace(w,'e?s$','') else w end w
  from regexp_split_to_table(lower(left(coalesce(asked,''),500)),'[^[:alnum:]]+') w
  where length(w)>2 and w not in('the','and','for','with','some','something','that','this','dish','recipe','make','want','like','side','top','from','into','over','use','using')
  limit 24),
 pool as (
  select r.id,r.owner_id,r.owner_id=actor mine,r.content,r.revision,r.created_at,r.updated_at,
   exists(select 1 from staygrubby.recipe_tickets t where t.account_id=actor and t.recipe_id=r.id) saved,
   (select count(*) from words where position(words.w in lower(r.content->>'title'))>0) title_hits,
   (select count(*) from words where position(words.w in lower(concat_ws(' ',r.content->>'description',r.content->>'cuisine',r.content->>'ingredients')))>0) body_hits
  from staygrubby.recipes r where r.content->>'kind'='component' and r.moderation_state='active'),
 visible as (
  select * from pool where (not match or title_hits+body_hits>0 or not exists(select 1 from words))
   and staygrubby.recipe_visible(actor,id)),
 scored as (
  select v.*,u.uses,v.title_hits*3+v.body_hits+case when v.mine then 2 when v.saved then 1.5 else 0 end+ln(1+u.uses) score
  from visible v cross join lateral (select staygrubby.component_uses(v.id) uses) u),
 placed as (select s.*,row_number() over(partition by mine order by score desc,updated_at desc,id) place from scored s)
 select jsonb_build_object('entries',coalesce(jsonb_agg(jsonb_build_object(
   'recipeID',id,'recipeTitle',content->>'title','dishTitle',content->>'title','kind','component','dishID',null,
   'course',content->>'course','cuisine',content->>'cuisine','revision',revision,
   'createdAt',extract(epoch from created_at),'updatedAt',extract(epoch from updated_at),
   'yield',content->>'yield','prepMinutes',content->'prepMinutes','cookMinutes',content->'cookMinutes',
   'photoID',content->>'photoID','mine',mine,'saved',saved,'uses',uses,
   'creator',case when not mine then staygrubby.social_person(actor,owner_id) end,
   'keyIngredients',(select coalesce(jsonb_agg(left(i.x,80) order by i.n),'[]'::jsonb)
     from jsonb_array_elements_text(coalesce(content->'ingredients','[]'::jsonb)) with ordinality i(x,n) where i.n<=8))
   order by score desc,mine desc,updated_at desc,id),'[]'::jsonb))
 from placed where place<=30
$$;
revoke all on function staygrubby.component_candidates(uuid,text,boolean) from public,anon,authenticated;

-- What Save stores: absent keys keep the stored value; a newly cited Component is pinned to what the
-- actor can open now; credit names come from the server, never from the client.
create function staygrubby.recipe_kind_payload(actor uuid,payload jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare draft jsonb:=payload->'recipe'; rid uuid:=(payload->>'recipeID')::uuid; stored jsonb; x jsonb; old jsonb; made jsonb:='[]'; source staygrubby.recipes%rowtype;
begin
 if jsonb_typeof(draft) is distinct from 'object' then return payload; end if;
 select r.content into stored from staygrubby.recipes r where r.id=rid and r.owner_id=actor;
 if not draft ? 'kind' and stored ? 'kind' then draft:=draft||jsonb_build_object('kind',stored->'kind'); end if;
 if draft->>'kind'='component' and staygrubby.recipe_live_dish(actor,rid) is not null then
  raise exception 'Unlink this Recipe from its Dish first' using errcode='PT409';
 end if;
 if not draft ? 'madeWith' then
  if stored ? 'madeWith' then draft:=draft||jsonb_build_object('madeWith',stored->'madeWith'); end if;
 elsif jsonb_typeof(draft->'madeWith')='array' and jsonb_array_length(draft->'madeWith')<=20 then
  -- Shape first, so the identifiers below are safe to cast.
  for x in select item from jsonb_array_elements(staygrubby.recipe_content(jsonb_build_object('title','Recipe','ingredients','[]'::jsonb,'steps','[]'::jsonb,'madeWith',draft->'madeWith'))->'madeWith') item loop
   x:=x-'creatorName';
   if x ? 'recipeID' then
    select e into old from jsonb_array_elements(coalesce(stored->'madeWith','[]'::jsonb)) e
     where e->>'recipeID'=x->>'recipeID' and e->'revision'=x->'revision' limit 1;
    if found then x:=x||jsonb_strip_nulls(jsonb_build_object('creatorName',old->'creatorName'));
    else
     select * into source from staygrubby.recipes r where r.id=(x->>'recipeID')::uuid and staygrubby.recipe_visible(actor,r.id);
     if source.id is null or source.content->>'kind' is distinct from 'component' then x:=x-'recipeID'-'revision';
     elsif source.owner_id<>actor then
      if source.revision<>(x->>'revision')::integer then raise exception 'This Component changed. Reload and try again' using errcode='PT409'; end if;
      x:=x||jsonb_strip_nulls(jsonb_build_object('creatorName',staygrubby.social_person(actor,source.owner_id)->>'displayName'));
     elsif not exists(select 1 from staygrubby.recipe_revisions v where v.recipe_id=source.id and v.revision=(x->>'revision')::integer) then
      raise exception 'Component version unavailable' using errcode='22023';
     end if;
    end if;
   else
    -- A plain line keeps the credit it already had.
    select e into old from jsonb_array_elements(coalesce(stored->'madeWith','[]'::jsonb)) e where e->>'title'=x->>'title' and e ? 'creatorName' limit 1;
    if found then x:=x||jsonb_build_object('creatorName',old->'creatorName'); end if;
   end if;
   made:=made||jsonb_build_array(x);
  end loop;
  draft:=draft||jsonb_build_object('madeWith',made);
 end if;
 return payload||jsonb_build_object('recipe',draft);
end $$;
revoke all on function staygrubby.recipe_kind_payload(uuid,jsonb) from public,anon,authenticated;

alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_components;
revoke all on function staygrubby.recipe_api_before_components(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; rid uuid; version integer; result jsonb;
begin
 if action in('components','component_version') then
  actor:=staygrubby.media_owner();
  if actor is null then raise exception 'Account unavailable' using errcode='42501'; end if;
  if octet_length(payload::text)>4096 then raise exception 'Invalid request' using errcode='22023'; end if;
  if action='components' then
   return staygrubby.component_candidates(actor,payload->>'query',coalesce((payload->>'match')::boolean,false));
  end if;
  rid:=(payload->>'recipeID')::uuid; version:=(payload->>'expectedRevision')::integer;
  select jsonb_build_object('content',v.content,'revision',v.revision) into result
  from staygrubby.recipe_revisions v join staygrubby.recipes r on r.id=v.recipe_id
  where v.recipe_id=rid and v.revision=version and r.content->>'kind'='component' and staygrubby.recipe_visible(actor,rid)
   and (r.owner_id=actor or r.revision=version or exists(select 1 from staygrubby.recipes m where m.owner_id=actor and m.content ? 'madeWith'
    and m.content->'madeWith' @> jsonb_build_array(jsonb_build_object('recipeID',rid::text,'revision',version))));
  if result is null then raise exception 'Component version unavailable' using errcode='42501'; end if;
  return result;
 end if;
 if action='save' then
  if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
  return staygrubby.recipe_api_before_components(action,staygrubby.recipe_kind_payload(staygrubby.recipe_operation_actor(action),payload));
 end if;
 result:=staygrubby.recipe_api_before_components(action,payload);
 if action not in('library_index','profile_index') or jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 -- The predecessor already authorized every listed Recipe for this actor.
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(t.e||coalesce(jsonb_strip_nulls(jsonb_build_object(
   'kind',r.content->'kind','madeWith',r.content->'madeWith')),'{}'::jsonb) order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join staygrubby.recipes r on r.id=(t.e->>'recipeID')::uuid;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;
create or replace function api.recipes(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql volatile security invoker set search_path='' as $$ select staygrubby.recipe_api(action,payload) $$;
notify pgrst,'reload schema';
commit;
-- Cooking videos on Recipes (owner decision, Guy, January 1, 2027): a Recipe can carry up to three videos from
-- YouTube, TikTok or Instagram.
--
-- Storage: only the service's name, its video ID and a short name/creator, inside the existing Recipe content
-- (about 150 bytes a video). No video, picture or link is stored, so a stored value can never point anywhere
-- but one video on one of the three services. No backfill; every existing Recipe can have videos added.
-- Canonical class: Recipe content, kept with its revisions.
--
-- `video_searches` is operational: YouTube allows 100 searches a day for the whole app, so an identical search
-- within a day reuses the first answer, and one account can start at most 15 new ones a day. Expected growth:
-- at most 100 rows a day; rows older than a day are removed by the next search. Erased with the account.
begin;

alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_videos;
revoke all on function staygrubby.recipe_content_before_videos(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_videos(value); v jsonb:=value->'videos'; x jsonb; field text;
 seen text[]:='{}'; identity text; videos jsonb:='[]';
begin
 if value ? 'videos' and v<>'null'::jsonb then
  if jsonb_typeof(v)<>'array' or jsonb_array_length(v)>3 then raise exception 'Invalid videos' using errcode='22023'; end if;
  for x in select item from jsonb_array_elements(v) item loop
   if jsonb_typeof(x)<>'object' or jsonb_typeof(x->'service') is distinct from 'string' or jsonb_typeof(x->'id') is distinct from 'string'
    or not (case x->>'service' when 'youtube' then x->>'id' ~ '^[A-Za-z0-9_-]{11}$'
     when 'tiktok' then x->>'id' ~ '^[0-9]{5,25}$'
     when 'instagram' then x->>'id' ~ '^[A-Za-z0-9_-]{5,40}$' else false end)
   then raise exception 'Invalid video' using errcode='22023'; end if;
   foreach field in array array['title','creator'] loop
    if x ? field and (jsonb_typeof(x->field) not in('string','null') or length(x->>field)>120) then raise exception 'Invalid video name' using errcode='22023'; end if;
   end loop;
   if x ? 'tall' and jsonb_typeof(x->'tall') not in('boolean','null') then raise exception 'Invalid video' using errcode='22023'; end if;
   identity:=(x->>'service')||':'||(x->>'id');
   if identity=any(seen) then raise exception 'Video already added' using errcode='22023'; end if;
   seen:=array_append(seen,identity);
   videos:=videos||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('service',x->>'service','id',x->>'id',
    'title',nullif(btrim(x->>'title'),''),'creator',nullif(btrim(x->>'creator'),''),'tall',x->'tall')));
  end loop;
  -- An explicit empty list means "remove them"; `keep_recipe_fields` turns it into no list.
  clean:=clean||jsonb_build_object('videos',videos);
  if octet_length(clean::text)>40000 then raise exception 'Recipe too large' using errcode='22023'; end if;
 end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

-- Optional Recipe fields that older app versions don't know. They save a Recipe without the field, and that
-- must not erase it; an explicitly empty value ([] or {}) removes it. A later optional field joins the list
-- by replacing `kept_recipe_fields`, and its `recipe_content` step keeps the explicit empty value. Updates only:
-- a Recipe save is an upsert, whose insert step must leave the empty value for the update step to see.
create function staygrubby.kept_recipe_fields() returns text[] language sql immutable set search_path='' as $$ select array['videos'] $$;
revoke all on function staygrubby.kept_recipe_fields() from public,anon,authenticated,service_role;
create function staygrubby.keep_recipe_fields() returns trigger language plpgsql security definer set search_path='' as $$
declare field text;
begin
 foreach field in array staygrubby.kept_recipe_fields() loop
  if new.content->field in('[]'::jsonb,'{}'::jsonb) then new.content:=new.content-field;
  elsif not new.content ? field and old.content ? field then
   new.content:=new.content||jsonb_build_object(field,old.content->field);
  end if;
 end loop;
 return new;
end $$;
revoke all on function staygrubby.keep_recipe_fields() from public,anon,authenticated,service_role;
create trigger keep_recipe_fields before update of content on staygrubby.recipes
 for each row execute function staygrubby.keep_recipe_fields();

create table staygrubby.video_searches (
 query text primary key check (length(query) between 1 and 100),
 account_id uuid references staygrubby.accounts(id) on delete cascade,
 results jsonb check (octet_length(results::text)<=20000),
 created_at timestamptz not null default now()
);
create index video_searches_account on staygrubby.video_searches(account_id,created_at);
alter table staygrubby.video_searches enable row level security;
revoke all on staygrubby.video_searches from public,anon,authenticated,service_role;

-- Called only by the `recipe-videos` Edge Function after it has verified the user.
-- begin → {state: cached|search|limit, results}; finish stores a successful answer.
create function api.video_search(p_user uuid,p_action text,p_query text,p_results jsonb default null) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; wanted text:=lower(btrim(regexp_replace(coalesce(p_query,''),'\s+',' ','g'))); found jsonb;
begin
 select l.account_id into actor from staygrubby.auth_account_links l join staygrubby.accounts a on a.id=l.account_id and a.status='active'
  where l.auth_user_id=p_user;
 if actor is null then raise exception 'Account unavailable' using errcode='42501'; end if;
 if length(wanted) not between 1 and 100 then raise exception 'Invalid search' using errcode='22023'; end if;
 if p_action='begin' then
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:video-search:'||actor::text,0));
  delete from staygrubby.video_searches where created_at<now()-interval '1 day';
  select results into found from staygrubby.video_searches where query=wanted;
  if found is not null then return jsonb_build_object('state','cached','results',found); end if;
  if (select count(*) from staygrubby.video_searches where account_id=actor)>=15 then return jsonb_build_object('state','limit'); end if;
  insert into staygrubby.video_searches(query,account_id) values(wanted,actor) on conflict(query) do nothing;
  return jsonb_build_object('state','search');
 elsif p_action='finish' then
  if jsonb_typeof(p_results) is distinct from 'array' then raise exception 'Invalid results' using errcode='22023'; end if;
  update staygrubby.video_searches set results=p_results where query=wanted;
  return jsonb_build_object('state','saved');
 end if;
 raise exception 'Invalid request' using errcode='22023';
end $$;
revoke all on function api.video_search(uuid,text,text,jsonb) from public,anon,authenticated;
grant execute on function api.video_search(uuid,text,text,jsonb) to service_role;

notify pgrst,'reload schema';
commit;
-- Where a Recipe came from (owner-approved design, Guy, January 1, 2027: "Build it as drawn").
--
-- * A Recipe's content gains one optional object, `sourceDetails`: the kind, the book/site/restaurant/person name,
--   author, page, place, a Sous Chef's account and whether the Recipe was changed ("Adapted from"). The one-line
--   `source` and `externalURL` are still written, so shipped apps read every Recipe as before.
-- * An older app saves without `sourceDetails`; `keep_recipe_fields` keeps it, unless that app changed the
--   source itself, in which case the old details no longer describe it and go.
-- * Privacy, stricter than before: a Friend / Family name is shown only to the Recipe's owner. Every read by
--   someone else (Recipe, shared post, copy, cook snapshot, library and Discover rows, search text) says only
--   "Friend / Family". A Sous Chef named as a source follows `social_person`, the same rule as everywhere else:
--   no name for a blocked, deleted or hidden account.
-- * No access is widened: no policy, grant, table, column or row change, no backfill. About 150 bytes per Recipe
--   that uses it; canonical class, kept with the Recipe's revisions. Never raises 40001/40P01.
-- Rollback: run the previous bodies of the replaced functions; stored `sourceDetails` can stay.
begin;

alter function staygrubby.recipe_content(jsonb) rename to recipe_content_before_sources;
revoke all on function staygrubby.recipe_content_before_sources(jsonb) from public,anon,authenticated;
create function staygrubby.recipe_content(value jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare clean jsonb:=staygrubby.recipe_content_before_sources(value); v jsonb:=value->'sourceDetails'; field text; kind text; details jsonb;
begin
 if v is null or v='null'::jsonb then return clean; end if;
 if jsonb_typeof(v)<>'object' then raise exception 'Invalid source' using errcode='22023'; end if;
 -- An explicit empty object means "no source"; `keep_recipe_fields` turns it into no field.
 if v='{}'::jsonb then return clean||jsonb_build_object('sourceDetails',v); end if;
 kind:=v->>'kind';
 if jsonb_typeof(v->'kind') is distinct from 'string' or kind not in('own','cookbook','online','restaurant','family','sousChef','other')
 then raise exception 'Invalid source' using errcode='22023'; end if;
 foreach field in array array['name','author','page','place'] loop
  if v ? field and (jsonb_typeof(v->field) not in('string','null') or length(v->>field)>case field when 'page' then 20 when 'place' then 120 else 200 end)
  then raise exception 'Invalid source' using errcode='22023'; end if;
 end loop;
 if v ? 'changed' and jsonb_typeof(v->'changed') not in('boolean','null') then raise exception 'Invalid source' using errcode='22023'; end if;
 if v ? 'personID' and v->'personID'<>'null'::jsonb and (jsonb_typeof(v->'personID')<>'string' or lower(v->>'personID') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')
 then raise exception 'Invalid source' using errcode='22023'; end if;
 -- Only what this kind uses. The live person is added when it is read, never stored.
 details:=jsonb_strip_nulls(jsonb_build_object('kind',kind,
  'name',case when kind not in('own','sousChef') then nullif(btrim(v->>'name'),'') end,
  'author',case when kind='cookbook' then nullif(btrim(v->>'author'),'') end,
  'page',case when kind='cookbook' then nullif(btrim(v->>'page'),'') end,
  'place',case when kind='restaurant' then nullif(btrim(v->>'place'),'') end,
  'personID',case when kind='sousChef' then lower(v->>'personID') end,
  'changed',case when kind<>'own' and v->'changed'='true'::jsonb then true end));
 clean:=clean||jsonb_build_object('sourceDetails',details);
 if octet_length(clean::text)>40000 then raise exception 'Recipe too large' using errcode='22023'; end if;
 return clean;
end $$;
revoke all on function staygrubby.recipe_content(jsonb) from public,anon,authenticated;

create or replace function staygrubby.kept_recipe_fields() returns text[] language sql immutable set search_path='' as $$ select array['videos','sourceDetails'] $$;

-- Runs before `keep_recipe_fields` (triggers fire in name order).
create function staygrubby.drop_stale_source_details() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if not new.content ? 'sourceDetails' and old.content ? 'sourceDetails'
  and (new.content->>'source',new.content->>'externalURL') is distinct from (old.content->>'source',old.content->>'externalURL') then
  new.content:=new.content||'{"sourceDetails":{}}'::jsonb;
 end if;
 return new;
end $$;
revoke all on function staygrubby.drop_stale_source_details() from public,anon,authenticated,service_role;
create trigger drop_stale_source_details before update of content on staygrubby.recipes
 for each row execute function staygrubby.drop_stale_source_details();

-- A first save with an empty object, or a copy of someone's card: store only what `recipe_content` would.
create function staygrubby.clean_new_source_details() returns trigger language plpgsql security definer set search_path='' as $$
begin
 new.content:=case when new.content->'sourceDetails'='{}'::jsonb then new.content
  else jsonb_set(new.content,'{sourceDetails}',(new.content->'sourceDetails')-'person') end;
 return new;
end $$;
revoke all on function staygrubby.clean_new_source_details() from public,anon,authenticated,service_role;
create trigger clean_new_source_details before insert on staygrubby.recipes
 for each row when (jsonb_typeof(new.content->'sourceDetails')='object') execute function staygrubby.clean_new_source_details();

-- A Recipe's content as `viewer` may read it. The one place that decides what a source says to someone else.
create function staygrubby.recipe_content_for(viewer uuid,owner uuid,content jsonb,live boolean default true) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare result jsonb:=content; details jsonb:=content->'sourceDetails'; person jsonb; named boolean;
begin
 if jsonb_typeof(details) is distinct from 'object' then details:=null; end if;
 if viewer is distinct from owner and (details->>'kind'='family' or content->>'source' like 'Friend / Family%') then
  result:=result||jsonb_build_object('source','Friend / Family');
  if details is not null then result:=result||jsonb_build_object('sourceDetails',details-'name'); end if;
 elsif details->>'kind'='sousChef' and details ? 'personID' then
  person:=staygrubby.social_person(viewer,(details->>'personID')::uuid);
  if person is null then
   if viewer is distinct from owner then result:=result||jsonb_build_object('sourceDetails',details-'personID'); end if;
  elsif live then result:=result||jsonb_build_object('sourceDetails',details||jsonb_build_object('person',person)); end if;
 end if;
 return result;
end $$;
revoke all on function staygrubby.recipe_content_for(uuid,uuid,jsonb,boolean) from public,anon,authenticated,service_role;

-- Someone else's Recipe is copied into your cook's history: the copy holds only what you could read.
create function staygrubby.snapshot_source_for_cook() returns trigger language plpgsql security definer set search_path='' as $$
declare owner uuid;
begin
 select r.owner_id into owner from staygrubby.recipes r where r.id=new.recipe_id;
 if owner is not null then new.snapshot:=staygrubby.recipe_content_for(new.account_id,owner,new.snapshot,false);
  if new.snapshot->'sourceDetails' ? 'person' then new.snapshot:=new.snapshot #- '{sourceDetails,person}'; end if;
 end if;
 return new;
end $$;
revoke all on function staygrubby.snapshot_source_for_cook() from public,anon,authenticated,service_role;
create trigger snapshot_source_for_cook before insert on staygrubby.recipe_cooks
 for each row when (new.snapshot ? 'source' or new.snapshot ? 'sourceDetails') execute function staygrubby.snapshot_source_for_cook();

-- The same bodies as before, reading content through `recipe_content_for`.
create or replace function staygrubby.recipe_card_before_cook_links(viewer uuid, recipe uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select jsonb_build_object('id',r.id,'isOwner',r.owner_id=viewer,'creator',staygrubby.social_person(viewer,r.owner_id),'content',staygrubby.recipe_content_for(viewer,r.owner_id,r.content),
 'visibility',r.visibility,'revision',r.revision,'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
 'saved',exists(select 1 from staygrubby.recipe_tickets t where t.account_id=viewer and t.recipe_id=r.id),
 'linkedDishID',(select d.id from staygrubby.dish_recipes l join staygrubby.dishes d on d.account_id=viewer and d.id=l.dish_id and d.deleted_at is null
   where l.account_id=viewer and l.recipe_id=r.id order by l.created_at,d.id limit 1))
 from staygrubby.recipes r where r.id=recipe and staygrubby.recipe_visible(viewer,r.id)
$function$;

create or replace function staygrubby.shared_recipe_card(viewer uuid, post uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select jsonb_build_object('postID',p.id,'recipeID',r.id,'revision',s.recipe_revision,'content',staygrubby.recipe_content_for(viewer,r.owner_id,v.content),
 'creator',staygrubby.social_person(viewer,r.owner_id),'cook',staygrubby.social_person(viewer,p.author_id),
 'photoPath',case when p.photo_ready then p.photo_path end,'isAuthor',p.author_id=viewer)
 from staygrubby.post_recipes s join staygrubby.social_posts p on p.id=s.post_id
 join staygrubby.recipes r on r.id=s.recipe_id and r.owner_id=p.author_id
 join staygrubby.recipe_revisions v on v.recipe_id=s.recipe_id and v.revision=s.recipe_revision
 where s.post_id=post and r.visibility='friends' and staygrubby.recipe_visible(viewer,r.id)
 and staygrubby.social_can_view(viewer,p.id)
$function$;

create or replace function staygrubby.discover_recipes(viewer uuid)
 RETURNS TABLE(id uuid, title text, cuisine text, course text, kind text, cooks bigint, updated_at timestamp with time zone, entry jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select r.id,r.content->>'title',r.content->>'cuisine',r.content->>'course',coalesce(r.content->>'kind','recipe'),c.n,r.updated_at,
  jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title',
   'course',r.content->>'course','cuisine',r.content->>'cuisine','revision',r.revision,
   'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
   'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
   'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins',
   'photoID',r.content->>'photoID','source',staygrubby.recipe_content_for(viewer,r.owner_id,r.content,false)->>'source','cooked',c.n>0,'cooks',c.n,
   'kind',coalesce(r.content->>'kind','recipe'),
   'author',staygrubby.social_person(viewer,r.owner_id))
 from (select * from staygrubby.recipes x where x.visibility='friends' and x.moderation_state='active'
        and x.owner_id<>viewer order by x.updated_at desc,x.id desc limit 500) r
 join staygrubby.profiles pr on pr.account_id=r.owner_id and pr.share_audience='public'
 cross join lateral (select
   (select count(*) from staygrubby.recipe_cooks k where k.recipe_id=r.id and k.account_id<>r.owner_id
     and k.completed_at is not null and k.attempt_id is not null)
  +(select count(*) from staygrubby.recipe_forks f where f.source_recipe_id=r.id) n) c
 where viewer is not null and staygrubby.recipe_visible(viewer,r.id) and staygrubby.social_person(viewer,r.owner_id) is not null
$function$;

create or replace function staygrubby.recipe_api_before_owned_copy_options(action text, payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare actor uuid:=staygrubby.recipe_operation_actor(action); pid uuid:=(payload->>'postID')::uuid; rid uuid:=(payload->>'recipeID')::uuid;
 result jsonb; shared jsonb; content jsonb; r staygrubby.recipes%rowtype; c staygrubby.recipe_cooks%rowtype; attempt uuid:=(payload->>'attemptID')::uuid;
 fork_id uuid:=(payload->>'targetID')::uuid; version integer; source_owner uuid;
begin
 if octet_length(payload::text)>60000 then raise exception 'Invalid request' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=actor and status='active' for share;
 if not found or staygrubby.recipe_operation_actor(action) is distinct from actor then raise exception 'Account unavailable' using errcode='42501'; end if;
 if action='share_options' then
  if pid is not null then
   select source_attempt_id into attempt from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null;
  end if;
  if not exists(select 1 from staygrubby.cooking_attempts where account_id=actor and id=attempt and deleted_at is null) then raise exception 'Cook unavailable' using errcode='42501'; end if;
  select * into c from staygrubby.recipe_cooks where account_id=actor and attempt_id=attempt and completed_at is not null;
  if c.id is not null then rid:=c.recipe_id; version:=c.recipe_revision;
  else
   select l.recipe_id into rid from staygrubby.dish_recipes l join staygrubby.cooking_attempts a on a.account_id=actor and a.dish_id=l.dish_id
   where l.account_id=actor and a.id=attempt;
   select revision into version from staygrubby.recipes where id=rid;
  end if;
  select * into r from staygrubby.recipes where id=rid and owner_id=actor;
  if r.id is null then return jsonb_build_object('recipe',null); end if;
  select v.content into content from staygrubby.recipe_revisions v where v.recipe_id=rid and v.revision=version;
  return jsonb_build_object('recipe',staygrubby.recipe_card(actor,rid)||jsonb_build_object('content',content,'revision',version),'fromCookSnapshot',c.id is not null);
 elsif action='shared_post' then
  shared:=staygrubby.shared_recipe_card(actor,pid);
  if shared is null then raise exception 'Recipe unavailable' using errcode='42501'; end if; return shared;
 elsif action in('share_post','unshare_post') then
  if coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Confirm sharing change' using errcode='22023'; end if;
  perform 1 from staygrubby.social_posts where id=pid and author_id=actor and deleted_at is null and moderation_state='active' for update;
  if not found or staygrubby.recipe_operation_actor(action) is distinct from actor then raise exception 'Post unavailable' using errcode='42501'; end if;
  if action='unshare_post' then delete from staygrubby.post_recipes where post_id=pid;
  else perform staygrubby.share_post_recipe(actor,pid,rid,(payload->>'sourceRevision')::integer); end if;
  return '{}';
 elsif action in('fork_post','fork') then
  if fork_id is null or coalesce((payload->>'confirmed')::boolean,false) is not true then raise exception 'Confirm independent copy' using errcode='22023'; end if;
  if action='fork_post' then
   shared:=staygrubby.shared_recipe_card(actor,pid);
   if shared is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
   rid:=(shared->>'recipeID')::uuid;version:=(shared->>'revision')::integer;content:=shared->'content';
  else
   select * into r from staygrubby.recipes where id=rid and staygrubby.recipe_visible(actor,id);
   if r.id is null then raise exception 'Recipe unavailable' using errcode='42501'; end if;
   version:=r.revision;content:=staygrubby.recipe_content_for(actor,r.owner_id,r.content,false);
  end if;
  select owner_id into source_owner from staygrubby.recipes where id=rid;
  -- No foreign media ownership/reference transfer. The recipient may add their own photo.
  content:=content-'photoID';
  content:=jsonb_set(content,'{originalCreator}',to_jsonb(coalesce(content->>'originalCreator',staygrubby.social_person(actor,source_owner)->>'displayName','Original creator')));
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:recipe:'||fork_id::text,0));
  if staygrubby.recipe_operation_actor(action) is distinct from actor or not staygrubby.recipe_visible(actor,rid) or (action='fork_post' and staygrubby.shared_recipe_card(actor,pid) is null)
  then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  if exists(select 1 from staygrubby.recipes where id=fork_id) then
   if not exists(select 1 from staygrubby.recipes x join staygrubby.recipe_forks f on f.recipe_id=x.id where x.id=fork_id and x.owner_id=actor and f.source_recipe_id=rid and f.source_revision=version and f.source_post_id is not distinct from pid)
   then raise exception 'Copy identity unavailable' using errcode='42501'; end if;
  else
   insert into staygrubby.recipes(id,owner_id,content,visibility) values(fork_id,actor,content,'private');
   insert into staygrubby.recipe_forks(recipe_id,source_recipe_id,source_revision,source_owner_id,source_post_id) values(fork_id,rid,version,source_owner,pid);
  end if;
  return staygrubby.recipe_card(actor,fork_id);
 elsif action='fork_provenance' then
  if not exists(select 1 from staygrubby.recipes where id=rid and owner_id=actor) then raise exception 'Recipe unavailable' using errcode='42501'; end if;
  select jsonb_build_object('sourceRecipeID',case when staygrubby.recipe_visible(actor,f.source_recipe_id) then f.source_recipe_id end,
   'sourceRevision',f.source_revision,'creator',case when f.source_owner_id=actor or staygrubby.shared_friends(actor,f.source_owner_id) then staygrubby.social_person(actor,f.source_owner_id) end,
   'postID',case when staygrubby.social_can_view(actor,f.source_post_id) then f.source_post_id end) into result from staygrubby.recipe_forks f where f.recipe_id=rid;
  return jsonb_build_object('provenance',result);
 end if;
 return staygrubby.recipe_api_before_social(action,payload);
end $function$;

-- Library rows: your own Recipes carry their source details (Books you've used, a book's page); someone else's
-- never carry a family name, in the source or in the search text. A Component's older version is read the same way.
alter function staygrubby.recipe_api(text,jsonb) rename to recipe_api_before_sources;
revoke all on function staygrubby.recipe_api_before_sources(text,jsonb) from public,anon,authenticated;
create function staygrubby.recipe_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare actor uuid; result jsonb:=staygrubby.recipe_api_before_sources(action,payload);
begin
 if action='component_version' then
  return result||jsonb_build_object('content',staygrubby.recipe_content_for(staygrubby.media_owner(),
   (select r.owner_id from staygrubby.recipes r where r.id=(payload->>'recipeID')::uuid),result->'content'));
 end if;
 if action='components' or jsonb_typeof(result->'entries') is distinct from 'array' then return result; end if;
 actor:=staygrubby.recipe_operation_actor(action);
 select jsonb_set(result,'{entries}',coalesce(jsonb_agg(
   t.e
   ||case when action='library_index' and r.owner_id=actor and jsonb_typeof(r.content->'sourceDetails')='object' then jsonb_build_object('sourceDetails',r.content->'sourceDetails')
     -- A cookbook chosen in an older app has only its line.
     when action='library_index' and r.owner_id=actor and r.content->>'source' like 'Cookbook · _%' then jsonb_build_object('sourceDetails',jsonb_build_object('kind','cookbook','name',substr(r.content->>'source',length('Cookbook · ')+1)))
     else '{}'::jsonb end
   ||case when r.owner_id<>actor and t.e ? 'source' and seen.line is distinct from r.content->>'source' then jsonb_build_object('source',seen.line)
     ||case when t.e ? 'searchText' then jsonb_build_object('searchText',replace(t.e->>'searchText',r.content->>'source',seen.line)) else '{}'::jsonb end
    else '{}'::jsonb end
   order by t.ord),'[]'::jsonb))
 into result
 from jsonb_array_elements(result->'entries') with ordinality as t(e,ord)
 left join staygrubby.recipes r on r.id=(t.e->>'recipeID')::uuid and staygrubby.recipe_visible(actor,r.id)
 left join lateral (select staygrubby.recipe_content_for(actor,r.owner_id,r.content,false)->>'source' line) seen on r.id is not null;
 return result;
end $$;
revoke all on function staygrubby.recipe_api(text,jsonb) from public,anon;
grant execute on function staygrubby.recipe_api(text,jsonb) to authenticated;

notify pgrst,'reload schema';
commit;
