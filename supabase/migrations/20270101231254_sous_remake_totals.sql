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
