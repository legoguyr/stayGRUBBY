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
