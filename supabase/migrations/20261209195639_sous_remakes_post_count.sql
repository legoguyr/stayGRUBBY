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
