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
