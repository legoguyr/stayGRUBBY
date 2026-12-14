-- Public sharing by default, with Sous Chefs only as the private option (owner decision, Guy,
-- December 13, 2026: "Flip all existing posts public"; explicit approval for this access change).
--
-- 1. profiles.share_audience ('public' | 'sous_chefs'), default 'public'. Every existing account gets
--    'public' from the column default: that is the owner-approved flip of existing shared posts and
--    Sous-Chef-shared Recipes. Nothing private changes: unpublished/deleted/hidden posts, private
--    Recipes (visibility='private'), cooks, rankings and Personal Notes stay owner-only.
--    Growth: one short text per profile; canonical account setting, erased with the profile.
-- 2. social_can_view: a published, active post is viewable by any active signed-in account when its
--    author is public, unless either side blocked the other. Sous Chefs keep access as before.
-- 3. recipe_visible: a Sous-Chef-shared Recipe (visibility='friends') of a public owner is viewable by
--    any active signed-in account, with the same block rule. Private Recipes are unchanged.
-- 4. The Pass stays Sous Chefs only: the cross-author listings (`social_feed page` and `activity_page`)
--    now also require the viewer to be the author or the author's Sous Chef. Kitchen and single-post,
--    Dish, Recipe, comment and photo reads follow the predicates above.
-- 5. social_identity: `get` returns shareAudience; new `audience` action sets it (Public also sets
--    discoverable, so one Public choice makes the Kitchen findable; Sous Chefs only leaves it).
-- 6. profile_link('author'): the person card of a shared post's or Recipe's author, for Request as
--    Sous Chef from a link you can't open; only for discoverable, unblocked authors, never content.
-- Nothing is deleted or rewritten; no grant is removed; anon gains nothing (every API stays
-- authenticated-only, and the website still fetches no data). Reverting = set share_audience to
-- 'sous_chefs' for an account (or all).

alter table staygrubby.profiles add column share_audience text not null default 'public'
 check (share_audience in ('public','sous_chefs'));

create or replace function staygrubby.social_public_reader(viewer uuid,author uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer<>author and not staygrubby.social_blocked(viewer,author)
 and exists(select 1 from staygrubby.profiles ap join staygrubby.accounts aa on aa.id=ap.account_id
  where ap.account_id=author and ap.share_audience='public' and ap.social_state='active' and ap.deleted_at is null and aa.status='active')
 and exists(select 1 from staygrubby.profiles vp join staygrubby.accounts va on va.id=vp.account_id
  where vp.account_id=viewer and vp.social_state='active' and vp.deleted_at is null and va.status='active')
$$;
revoke all on function staygrubby.social_public_reader(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_pass_member(viewer uuid,author uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer=author or exists(select 1 from staygrubby.friendships f
  where f.low_id=least(viewer,author) and f.high_id=greatest(viewer,author) and f.state='friends')
$$;
revoke all on function staygrubby.social_pass_member(uuid,uuid) from public,anon,authenticated,service_role;

create or replace function staygrubby.social_can_view(viewer uuid,post uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.social_posts p
 join staygrubby.accounts a on a.id=p.author_id and a.status='active'
 join staygrubby.profiles profile on profile.account_id=a.id and profile.social_state='active' and profile.deleted_at is null
 where exists(select 1 from staygrubby.accounts va join staygrubby.profiles vp on vp.account_id=va.id
  where va.id=viewer and va.status='active' and vp.social_state='active' and vp.deleted_at is null)
 and p.id=post and p.deleted_at is null and p.published and p.moderation_state='active'
 and (viewer=p.author_id or (not staygrubby.social_blocked(viewer,p.author_id) and (profile.share_audience='public' or exists(
  select 1 from staygrubby.friendships f where f.low_id=least(viewer,p.author_id) and f.high_id=greatest(viewer,p.author_id) and f.state='friends')))))
$$;

create or replace function staygrubby.recipe_visible(viewer uuid,recipe uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from staygrubby.recipes r join staygrubby.accounts a on a.id=r.owner_id and a.status='active'
 where r.id=recipe and (r.owner_id=viewer or (r.moderation_state='active' and r.visibility='friends'
  and (staygrubby.shared_friends(viewer,r.owner_id) or staygrubby.social_public_reader(viewer,r.owner_id)))))
$$;

create or replace function staygrubby.social_feed_before_profile(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 if action='post' then
  if not staygrubby.social_can_view(viewer,(payload->>'postID')::uuid) then raise exception 'Post unavailable' using errcode='42501'; end if;
  return jsonb_build_object('posts',jsonb_build_array(staygrubby.social_post_card(viewer,(payload->>'postID')::uuid)));
 end if;
 if action<>'page' then raise exception 'Unknown feed action' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select staygrubby.social_post_card(viewer,p.id) card,p.created_at,p.id from staygrubby.social_posts p
  where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_pass_member(viewer,p.author_id) and staygrubby.social_can_view(viewer,p.id)
   and (payload->>'beforeTime' is null or(p.created_at,p.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by p.created_at desc,p.id desc limit 25) rows;
 return jsonb_build_object('posts',result);
end $$;

create or replace function staygrubby.social_feed_before_dish_cooks(action text, payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare viewer uuid:=staygrubby.social_actor(); result jsonb;
begin
 if action<>'activity_page' then return staygrubby.social_feed_before_recipe_activity(action,payload); end if;
 if octet_length(payload::text)>1024 or ((payload->>'beforeTime' is null)<>(payload->>'beforeID' is null)) then raise exception 'Invalid cursor' using errcode='22023'; end if;
 perform 1 from staygrubby.accounts where id=viewer and status='active' for share;
 if not found or staygrubby.social_actor() is distinct from viewer then raise exception 'Account unavailable' using errcode='42501'; end if;
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select * from (
   select p.id,p.created_at,jsonb_build_object('kind','cook','post',staygrubby.social_post_card(viewer,p.id)) card
   from staygrubby.social_posts p where p.published and p.deleted_at is null and p.moderation_state='active' and staygrubby.social_pass_member(viewer,p.author_id) and staygrubby.social_can_view(viewer,p.id)
   union all
   select a.id,a.created_at,jsonb_build_object('kind','recipe_created','recipe',jsonb_build_object(
    'id',a.id,'isAuthor',r.owner_id=viewer,'createdAt',extract(epoch from a.created_at),'author',staygrubby.social_person(viewer,r.owner_id),
    'entry',jsonb_build_object('recipeID',r.id,'recipeTitle',r.content->>'title','dishTitle',r.content->>'title','revision',r.revision,
      'updatedAt',extract(epoch from r.updated_at),'createdAt',extract(epoch from r.created_at),
      'course',r.content->>'course','cuisine',r.content->>'cuisine','yield',r.content->>'yield',
      'prepMinutes',r.content->'prepMinutes','cookMinutes',r.content->'cookMinutes','elapsedMinutes',r.content->'elapsedMinutes',
      'photoID',r.content->>'photoID'))) card
   from staygrubby.recipe_activity a join staygrubby.recipes r on r.id=a.recipe_id
   where r.visibility='friends' and staygrubby.social_pass_member(viewer,r.owner_id) and staygrubby.recipe_visible(viewer,r.id) and staygrubby.social_person(viewer,r.owner_id) is not null
    and exists(select 1 from staygrubby.profiles p where p.account_id=r.owner_id and p.social_state='active' and p.deleted_at is null)
  ) visible where payload->>'beforeTime' is null or (created_at,id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid)
  order by created_at desc,id desc limit 25
 ) page;
 return jsonb_build_object('activities',result);
end $$;

alter function staygrubby.social_identity(text,jsonb) rename to social_identity_before_audience;
revoke all on function staygrubby.social_identity_before_audience(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_identity(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb;
begin
 if octet_length(coalesce(payload,'{}'::jsonb)::text)>4096 then raise exception 'Invalid profile' using errcode='22023'; end if;
 if action='audience' then
  if payload->>'shareAudience' is null or payload->>'shareAudience' not in ('public','sous_chefs') then raise exception 'Choose who can see what you share' using errcode='22023'; end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('staygrubby:social-profile:'||owner::text,0));
  perform 1 from staygrubby.accounts where id=owner and status='active' for share;
  if not found or staygrubby.social_actor() is distinct from owner then raise exception 'Account unavailable' using errcode='42501'; end if;
  -- One Public concept: going public also makes the Kitchen findable by username (discoverable).
  update staygrubby.profiles set share_audience=payload->>'shareAudience',
   discoverable=case when payload->>'shareAudience'='public' then true else discoverable end
  where account_id=owner and deleted_at is null
   and (share_audience<>payload->>'shareAudience' or (payload->>'shareAudience'='public' and not discoverable));
  result:=staygrubby.social_identity_before_audience('get','{}'::jsonb);
 else
  result:=staygrubby.social_identity_before_audience(action,payload);
 end if;
 return result||jsonb_build_object('shareAudience',(select share_audience from staygrubby.profiles where account_id=owner and deleted_at is null));
end $$;
revoke all on function staygrubby.social_identity(text,jsonb) from public,anon;
grant execute on function staygrubby.social_identity(text,jsonb) to authenticated;

create or replace function staygrubby.profile_link(action text,payload jsonb default '{}'::jsonb) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); person jsonb; peer uuid; handle text:=payload->>'username'; kind text:=payload->>'targetType'; target uuid;
begin
 if octet_length(payload::text)>4096 then raise exception 'Link unavailable' using errcode='22023'; end if;
 if action='author' then
  if kind is null or kind not in ('post','recipe') or coalesce(payload->>'targetID','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then raise exception 'Link unavailable' using errcode='22023'; end if;
  target:=(payload->>'targetID')::uuid;
  if kind='post' then
   select p.author_id into peer from staygrubby.social_posts p
   where p.id=target and p.deleted_at is null and p.published and p.moderation_state='active';
  else
   select r.owner_id into peer from staygrubby.recipes r where r.id=target and r.moderation_state='active';
  end if;
  select pr.account_id into peer from staygrubby.profiles pr
  where pr.account_id=peer and pr.discoverable and pr.deleted_at is null and pr.social_state='active';
  person:=staygrubby.social_person(owner,peer);
  if person is null then raise exception 'Link unavailable' using errcode='42501'; end if;
  return jsonb_build_object('people',jsonb_build_array(person),'isOwn',peer=owner);
 end if;
 if action<>'resolve' or handle !~ '^[a-z0-9]+(_[a-z0-9]+)*$' or length(handle) not between 3 and 24 then raise exception 'Link unavailable' using errcode='22023'; end if;
 select r.account_id into peer from staygrubby.profile_routes r join staygrubby.profiles p on p.account_id=r.account_id where r.username=handle and p.discoverable and p.deleted_at is null;
 person:=staygrubby.social_person(owner,peer);
 if person is null then raise exception 'Link unavailable' using errcode='42501'; end if;
 return jsonb_build_object('people',jsonb_build_array(person),'isOwn',peer=owner);
end $$;
revoke all on function staygrubby.profile_link(text,jsonb) from public,anon;
grant execute on function staygrubby.profile_link(text,jsonb) to authenticated;

notify pgrst,'reload schema';
