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
