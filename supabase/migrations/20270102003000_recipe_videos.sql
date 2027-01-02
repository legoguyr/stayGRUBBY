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
