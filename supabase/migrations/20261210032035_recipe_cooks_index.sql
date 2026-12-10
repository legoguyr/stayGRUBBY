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
