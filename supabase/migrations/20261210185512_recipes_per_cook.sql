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
