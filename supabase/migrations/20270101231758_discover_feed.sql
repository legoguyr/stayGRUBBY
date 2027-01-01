-- Discover (post-launch update; owner decisions December 16, 2026 and January 1, 2027: "the discover page
-- [is] the one with all options in the search line ... built for discovery"; POST_LAUNCH_MAJOR_UPDATE_PLAN.md
-- §3.1-3.3). Four new read-only `social_feed` actions for the Discover side of The Pass:
--   discover          {asOf, offset, cuisine?, course?} -> {posts:[social_post_card], hasMore}
--   discover_home     {}                                -> {facets:[{kind,value,count}], recipes:[entry], people:[person]}
--   discover_recipes  {cuisine?, course?, kind?}        -> {entries:[entry]}   (up to 25)
--   discover_search   {query, kind?}                           -> {posts, entries, people, cuisines:[{value,count}]}
--
-- Safe migration (AGENTS.md workflow): read-only and additive. `social_feed_before_discover` keeps the
-- current `social_feed` body byte-for-byte (internal, no grants) and `social_feed` gains one branch in
-- front of it, so every existing action behaves exactly as before and shipped builds are unaffected.
-- Two internal helper functions (no grants). No table, column, index, extension, grant change or write
-- (growth: none). Existing indexes cover the reads at today's size (43 posts, 22 shared Recipes); search
-- uses bounded substring matching over the capped candidate sets. pg_trgm indexes wait until search cost
-- shows up (plan §2), each as its own safe migration.
--
-- Audience: only what the viewer may already open. Posts: `social_can_view` (active accounts and
-- profiles, no block either way), creator shares publicly (profiles.share_audience='public'), published,
-- active, not deleted, not the viewer's own, and with a photo or a Recipe. Recipes: `recipe_visible`
-- (visibility='friends', moderation active), owner shares publicly, owner is not the viewer and
-- `social_person` is visible (blocks). People: `social_person` (discoverable, active, unblocked), public,
-- not the viewer, not already a Sous Chef, with at least one eligible post. Sous Chefs only posts and
-- private Recipes never appear. Private Grub Rank data is never read here (taste fit happens on device).
--
-- Post score = (1 + Hands + 2*comments + 4*Sous Remakes + 3*Recipe saves) / (age in hours + 2)^1.4,
-- x1.5 when the creator has 3 or fewer published posts; a creator's third and later candidates are halved
-- at each step so one person can't fill a page. Candidates: the 500 newest eligible posts at `asOf`
-- (epoch seconds of the client's first page); `offset` 0..475 in steps the client chooses. Pages are
-- stable because age is measured from asOf. Recipe order: cooks by other people and saves first, then
-- newest; a Recipe nobody has cooked yet still shows, below cooked ones.
-- `kind` ('recipe' | 'component', from Recipe content, default 'recipe') lets Build a Dish ask for public
-- components only; each entry carries it. Cuisine values: posts store {"id","label"} (or a plain string on older rows), Recipes a plain label;
-- both are compared case-insensitively by label. Never raises 40001/40P01.
begin;

create function staygrubby.social_feed_before_discover(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $function$
declare viewer uuid:=staygrubby.social_actor(); source staygrubby.social_posts%rowtype;
 dish uuid; rows jsonb; ranked boolean:=payload->>'order'='highestRated';
begin
 if action is distinct from 'dish' then return staygrubby.social_feed_before_dish_cooks(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>2048
  or coalesce(payload->>'order','recent') not in ('recent','highestRated')
  or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null))
  or (ranked and payload->>'beforeID' is not null and payload->>'beforeScore' is null)
 then raise exception 'Invalid Dish page' using errcode='22023'; end if;
 select * into source from staygrubby.social_posts p
  where p.id=(payload->>'postID')::uuid and staygrubby.social_can_view(viewer,p.id);
 if source.id is null then raise exception 'Dish unavailable' using errcode='42501'; end if;
 select a.dish_id into dish from staygrubby.cooking_attempts a join staygrubby.dishes d
  on d.account_id=a.account_id and d.id=a.dish_id and d.deleted_at is null
  where a.account_id=source.author_id and a.id=source.source_attempt_id and a.deleted_at is null;
 select coalesce(jsonb_agg(page.card order by page.score desc,page.created_at desc,page.id desc),'[]'::jsonb) into rows from (
  select p.id,p.created_at,case when ranked then coalesce(p.score_text::numeric,-1) else 0 end score,
   staygrubby.social_post_card(viewer,p.id) card
  from staygrubby.cooking_attempts a join staygrubby.social_posts p
   on p.author_id=a.account_id and p.source_attempt_id=a.id
  where a.account_id=source.author_id and a.dish_id=dish and a.deleted_at is null
   and p.id<>source.id and p.deleted_at is null and p.published and p.moderation_state='active'
   and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeID' is null or
    (case when ranked then coalesce(p.score_text::numeric,-1) else 0 end,p.created_at,p.id) <
    (case when ranked then (payload->>'beforeScore')::numeric else 0 end,
     to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by score desc,p.created_at desc,p.id desc limit 25
 ) page;
 return jsonb_build_object('posts',rows);
end $function$;
revoke all on function staygrubby.social_feed_before_discover(text,jsonb) from public,anon,authenticated,service_role;

-- Eligible Discover posts for a viewer at a moment (newest first, at most 500). Internal.
create function staygrubby.discover_posts(viewer uuid, as_of timestamptz)
returns table(id uuid, author_id uuid, created_at timestamptz, title text, cuisine text, course text)
language sql stable security definer set search_path='' as $function$
 select p.id,p.author_id,p.created_at,p.title,
  case jsonb_typeof(p.safe_metadata->'cuisine') when 'object' then p.safe_metadata->'cuisine'->>'label'
   when 'string' then p.safe_metadata->>'cuisine' end,
  case jsonb_typeof(p.safe_metadata->'course') when 'string' then p.safe_metadata->>'course' end
 from staygrubby.social_posts p
 join staygrubby.profiles pr on pr.account_id=p.author_id and pr.share_audience='public'
 where viewer is not null and p.published and p.deleted_at is null and p.moderation_state='active' and p.created_at<=as_of
  and p.author_id<>viewer
  and (p.photo_path is not null or exists(select 1 from staygrubby.post_recipes r where r.post_id=p.id))
  and staygrubby.social_can_view(viewer,p.id)
 order by p.created_at desc,p.id desc limit 500
$function$;
revoke all on function staygrubby.discover_posts(uuid,timestamptz) from public,anon,authenticated,service_role;

-- Public Recipes a viewer may open, as Recipe-row entries with their cook count (at most 500 newest). Internal.
create function staygrubby.discover_recipes(viewer uuid)
returns table(id uuid, title text, cuisine text, course text, kind text, cooks bigint, updated_at timestamptz, entry jsonb)
language sql stable security definer set search_path='' as $function$
 select r.id,r.content->>'title',r.content->>'cuisine',r.content->>'course',coalesce(r.content->>'kind','recipe'),c.n,r.updated_at,
  jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title',
   'course',r.content->>'course','cuisine',r.content->>'cuisine','revision',r.revision,
   'createdAt',extract(epoch from r.created_at),'updatedAt',extract(epoch from r.updated_at),
   'yield',r.content->>'yield','prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes',
   'elapsedMinutes',r.content->'elapsedMinutes','creatorMetadata',r.content ? 'metadataOrigins',
   'photoID',r.content->>'photoID','source',r.content->>'source','cooked',c.n>0,'cooks',c.n,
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
revoke all on function staygrubby.discover_recipes(uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_feed(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $function$
declare viewer uuid:=staygrubby.social_actor(); as_of timestamptz; skip numeric; rows jsonb; more boolean;
 want_cuisine text; want_course text; want_kind text; q text; pattern text; result jsonb;
begin
 if action is null or action not in ('discover','discover_home','discover_recipes','discover_search') then
  return staygrubby.social_feed_before_discover(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>512
 then raise exception 'Invalid Discover request' using errcode='22023'; end if;
 if viewer is null or not exists(select 1 from staygrubby.accounts where id=viewer and status='active')
 then raise exception 'Account unavailable' using errcode='42501'; end if;
 want_cuisine:=nullif(btrim(payload->>'cuisine'),''); want_course:=nullif(btrim(payload->>'course'),'');
 want_kind:=nullif(btrim(payload->>'kind'),'');
 if length(want_cuisine)>60 or length(want_course)>40 or want_kind not in ('recipe','component') then raise exception 'Invalid Discover request' using errcode='22023'; end if;

 if action='discover' then
  if jsonb_typeof(payload->'asOf') is distinct from 'number'
   or (payload ? 'offset' and jsonb_typeof(payload->'offset') is distinct from 'number')
  then raise exception 'Invalid Discover page' using errcode='22023'; end if;
  skip:=coalesce((payload->>'offset')::numeric,0);
  if skip<0 or skip>475 or skip<>floor(skip) or (payload->>'asOf')::numeric not between 0 and 100000000000
  then raise exception 'Invalid Discover page' using errcode='22023'; end if;
  as_of:=least(to_timestamp((payload->>'asOf')::double precision),now());
  with candidates as (
   select c.* from staygrubby.discover_posts(viewer,as_of) c
   where (want_cuisine is null or lower(c.cuisine)=lower(want_cuisine))
    and (want_course is null or lower(c.course)=lower(want_course))
  ), hands as (
   select l.post_id,count(*) n from staygrubby.social_likes l join candidates c on c.id=l.post_id group by 1
  ), talk as (
   select m.post_id,count(*) n from staygrubby.social_comments m join candidates c on c.id=m.post_id
   where m.deleted_at is null and m.moderation_state='active' group by 1
  ), remakes as (
   select o.post_id,count(*) n from staygrubby.cooking_origins o join candidates c on c.id=o.post_id
   where o.kind='recreated' and o.completed_at is not null and o.attempt_id is not null and o.account_id<>c.author_id group by 1
  ), saves as (
   select f.source_post_id post_id,count(*) n from staygrubby.recipe_forks f join candidates c on c.id=f.source_post_id group by 1
  ), creators as (
   select a.author_id,(select count(*) from staygrubby.social_posts p
    where p.author_id=a.author_id and p.published and p.deleted_at is null)<=3 newcomer
   from (select distinct author_id from candidates) a
  ), scored as (
   select c.id,c.author_id,c.created_at,
    (1+coalesce(h.n,0)+2*coalesce(t.n,0)+4*coalesce(r.n,0)+3*coalesce(s.n,0))::double precision
     / power(greatest(extract(epoch from (as_of-c.created_at)),0)/3600.0+2,1.4)
     * case when w.newcomer then 1.5 else 1 end base
   from candidates c join creators w on w.author_id=c.author_id
   left join hands h on h.post_id=c.id left join talk t on t.post_id=c.id
   left join remakes r on r.post_id=c.id left join saves s on s.post_id=c.id
  ), ranked as (
   select s.id,s.created_at,s.base*power(0.5,greatest(row_number() over (partition by s.author_id order by s.base desc,s.id)-2,0)) score
   from scored s
  ), page as (
   select x.id,row_number() over (order by x.score desc,x.created_at desc,x.id desc) n
   from (select * from ranked order by score desc,created_at desc,id desc offset skip limit 26) x
  )
  select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,page.id) order by page.n) filter (where page.n<=25),'[]'::jsonb),
   coalesce(bool_or(page.n>25),false)
  into rows,more from page;
  return jsonb_build_object('posts',rows,'hasMore',more);
 end if;

 if action='discover_recipes' then
  select coalesce(jsonb_agg(x.entry order by x.cooks desc,x.updated_at desc,x.id),'[]'::jsonb) into rows from (
   select r.* from staygrubby.discover_recipes(viewer) r
   where (want_kind is null or r.kind=want_kind) and (want_cuisine is null or lower(r.cuisine)=lower(want_cuisine))
    and (want_course is null or lower(r.course)=lower(want_course))
   order by r.cooks desc,r.updated_at desc,r.id limit 25) x;
  return jsonb_build_object('entries',rows);
 end if;

 if action='discover_home' then
  with posts as (select * from staygrubby.discover_posts(viewer,now())),
  recipes as (select * from staygrubby.discover_recipes(viewer)),
  facets as (
   select 'cuisine' kind,initcap(lower(v)) value,count(*) n from (
    select cuisine v from posts where cuisine is not null union all select cuisine from recipes where cuisine is not null) a
   group by 2
   union all
   select 'course',lower(v),count(*) from (
    select course v from posts where course is not null union all select course from recipes where course is not null) b
   group by 2
  )
  select jsonb_build_object(
   'facets',(select coalesce(jsonb_agg(jsonb_build_object('kind',f.kind,'value',f.value,'count',f.n) order by f.n desc,f.kind,f.value),'[]'::jsonb)
    from (select * from facets order by n desc,kind,value limit 16) f),
   'recipes',(select coalesce(jsonb_agg(r.entry order by r.cooks desc,r.updated_at desc,r.id),'[]'::jsonb)
    from (select * from recipes order by cooks desc,updated_at desc,id limit 3) r),
   'people',(select coalesce(jsonb_agg(p.person order by p.n desc,p.latest desc,p.author_id),'[]'::jsonb) from (
     select * from (
      select a.author_id,count(*) n,max(a.created_at) latest,staygrubby.social_person(viewer,a.author_id) person
      from posts a group by a.author_id) g
     where g.person is not null and g.person->>'relationship' in ('none','incoming')
     order by g.n desc,g.latest desc,g.author_id limit 10) p))
  into result;
  return result;
 end if;

 -- discover_search
 q:=lower(btrim(coalesce(payload->>'query','')));
 if left(q,1) in ('@','#') then q:=btrim(substr(q,2)); end if;
 if length(q)<2 or length(q)>60 then raise exception 'Invalid search' using errcode='22023'; end if;
 pattern:='%'||replace(replace(replace(q,'\','\\'),'%','\%'),'_','\_')||'%';
 with posts as (select * from staygrubby.discover_posts(viewer,now())),
 recipes as (select * from staygrubby.discover_recipes(viewer) r where want_kind is null or r.kind=want_kind)
 select jsonb_build_object(
  'posts',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,x.id) order by x.created_at desc,x.id),'[]'::jsonb) from (
    select id,created_at from posts where lower(title) like pattern or lower(coalesce(cuisine,'')) like pattern
    order by created_at desc,id limit 10) x),
  'entries',(select coalesce(jsonb_agg(x.entry order by x.cooks desc,x.updated_at desc,x.id),'[]'::jsonb) from (
    select * from recipes where lower(coalesce(title,'')) like pattern or lower(coalesce(cuisine,'')) like pattern
    order by cooks desc,updated_at desc,id limit 10) x),
  'people',(select coalesce(jsonb_agg(x.person order by x.username),'[]'::jsonb) from (
    select staygrubby.social_person(viewer,p.account_id) person,p.username from staygrubby.profiles p
    where p.account_id<>viewer and p.deleted_at is null and p.social_state='active' and p.username is not null
     and (lower(p.username) like pattern or lower(coalesce(p.display_name,'')) like pattern)
     and staygrubby.social_person(viewer,p.account_id) is not null
    order by p.username limit 10) x),
  'cuisines',(select coalesce(jsonb_agg(jsonb_build_object('value',x.value,'count',x.n) order by x.n desc,x.value),'[]'::jsonb) from (
    select initcap(lower(v)) value,count(*) n from (
     select cuisine v from posts where cuisine is not null union all select cuisine from recipes where cuisine is not null) a
    where lower(v) like pattern group by 1 order by 2 desc,1 limit 5) x))
 into result;
 return result;
end $function$;

commit;
