-- One Kitchen page for everyone (owner request, Guy, December 25, 2026: "I want a sous profile page to
-- look like the one we build ... I can also see who their sous r ... a list of sous and a button to
-- follow/request ... We have one profile page only").
--
-- New read-only RPC api.kitchen for another person's Kitchen:
--  * 'summary' {peerID}: Signature Dishes (best shared score per Dish, top 3), Dish and cook counts, the
--    three newest cooks and the Sous Chef count.
--  * 'sous_chefs' {peerID, afterUsername?}: that person's Sous Chefs as the same person cards
--    social_people returns, each with the caller's own relationship, 50 per page; the caller is `selfID`.
--
-- Who can read it is the existing sharing rule and nothing wider: the person, their Sous Chefs, and any
-- active signed-in account when their Kitchen is Public (shared_friends / social_public_reader, both of
-- which refuse a block in either direction). "Sous Chefs only" Kitchens stay closed to everyone else.
-- Everything cooking-related comes only from posts this viewer can already open (social_can_view), through
-- the same post card: unshared cooks, the private Grub Rank, its totals, locked scores and notes are never
-- read. People the caller has blocked, or who blocked them, are left out of the list and the count.
--
-- Additive and read-only: no table, column, index, policy, grant removal or data change. Growth: none
-- (uses social_post_author and the friendships key/index). Older app builds never call it. Never raises
-- 40001/40P01.
begin;
create function staygrubby.kitchen_readable(viewer uuid,target uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select viewer=target or staygrubby.shared_friends(viewer,target) or staygrubby.social_public_reader(viewer,target)
$$;
revoke all on function staygrubby.kitchen_readable(uuid,uuid) from public,anon,authenticated,service_role;

create function staygrubby.kitchen_sous_chefs(target uuid) returns table(account_id uuid)
language sql stable security definer set search_path='' as $$
 select f.high_id from staygrubby.friendships f where f.low_id=target and f.state='friends'
 union all
 select f.low_id from staygrubby.friendships f where f.high_id=target and f.state='friends'
$$;
revoke all on function staygrubby.kitchen_sous_chefs(uuid) from public,anon,authenticated,service_role;

create function staygrubby.kitchen(action text,payload jsonb default '{}'::jsonb) returns jsonb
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
  'signature',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by score desc,created_at desc,id desc),'[]'::jsonb) from signature),
  'recent',(select coalesce(jsonb_agg(staygrubby.social_post_card(viewer,id) order by created_at desc,id desc),'[]'::jsonb) from recent))
 into result;
 return result;
end $$;
revoke all on function staygrubby.kitchen(text,jsonb) from public,anon,service_role;
grant execute on function staygrubby.kitchen(text,jsonb) to authenticated;
create function api.kitchen(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$ select staygrubby.kitchen(action,payload) $$;
revoke all on function api.kitchen(text,jsonb) from public,anon,service_role;
grant execute on function api.kitchen(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
