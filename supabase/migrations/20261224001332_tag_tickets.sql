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
