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
