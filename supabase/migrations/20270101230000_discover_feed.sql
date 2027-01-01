-- Discover (post-launch update; owner decisions December 16, 2026, build started January 1, 2027;
-- POST_LAUNCH_MAJOR_UPDATE_PLAN.md §3.2). New `social_feed` action `discover`: public Cook posts from
-- everyone, ranked by engagement with time decay, for the Discover tab of The Pass.
--
-- Safe migration (AGENTS.md workflow): read-only and additive. One new internal function keeps the
-- existing `social_feed` body byte-for-byte (`social_feed_before_discover`, no grants), and
-- `social_feed` gains one branch in front of it. Every existing action behaves exactly as before, so
-- shipped builds are unaffected. No table, column, index, grant change or write (growth: none).
-- Existing indexes cover the read (social_feed_order, social_likes_pkey, social_comments_visible,
-- cooking_origins_post).
--
-- Audience: only posts the viewer may already open (`social_can_view`: active accounts and profiles, no
-- block in either direction) whose creator shares publicly (profiles.share_audience='public'). Sous
-- Chefs only posts never appear, the viewer's own posts are left out, and a post with neither a photo nor
-- a Recipe is skipped (nothing to look at).
--
-- Score = (1 + Hands + 2·comments + 4·Sous Remakes + 3·Recipe saves) / (age in hours + 2)^1.4,
-- ×1.5 when the creator has 3 or fewer published posts (new creators get seen). Within the candidate set a
-- creator's third and later posts are halved at each step, so one person can't fill a page.
-- Candidates: the 500 newest eligible posts. Pages are stable: the client sends `asOf` (epoch seconds of
-- its first page) and `offset` (0, 25, … 475); age is measured from asOf and newer posts wait for the
-- next refresh. Response: {"posts":[social_post_card…], "hasMore": bool}.
-- Private Grub Rank data is never read here (taste fit, if any, happens on the device).
-- Never raises 40001/40P01.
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

create or replace function staygrubby.social_feed(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $function$
declare viewer uuid:=staygrubby.social_actor(); as_of timestamptz; skip numeric; rows jsonb; more boolean;
begin
 if action is distinct from 'discover' then return staygrubby.social_feed_before_discover(action,payload); end if;
 if payload is null or jsonb_typeof(payload)<>'object' or octet_length(payload::text)>256
  or jsonb_typeof(payload->'asOf') is distinct from 'number'
  or (payload ? 'offset' and jsonb_typeof(payload->'offset') is distinct from 'number')
 then raise exception 'Invalid Discover page' using errcode='22023'; end if;
 skip:=coalesce((payload->>'offset')::numeric,0);
 if skip<0 or skip>475 or skip<>floor(skip) or (payload->>'asOf')::numeric not between 0 and 100000000000
 then raise exception 'Invalid Discover page' using errcode='22023'; end if;
 as_of:=least(to_timestamp((payload->>'asOf')::double precision),now());
 if viewer is null or not exists(select 1 from staygrubby.accounts where id=viewer and status='active')
 then raise exception 'Account unavailable' using errcode='42501'; end if;

 with candidates as (
  select p.id,p.author_id,p.created_at from staygrubby.social_posts p
  join staygrubby.profiles pr on pr.account_id=p.author_id and pr.share_audience='public'
  where p.published and p.deleted_at is null and p.moderation_state='active' and p.created_at<=as_of
   and p.author_id<>viewer
   and (p.photo_path is not null or exists(select 1 from staygrubby.post_recipes r where r.post_id=p.id))
   and staygrubby.social_can_view(viewer,p.id)
  order by p.created_at desc,p.id desc limit 500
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
end $function$;

commit;
