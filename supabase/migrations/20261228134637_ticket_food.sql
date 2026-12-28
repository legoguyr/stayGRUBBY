-- Tickets show the food they are about (owner request, Guy, December 28, 2026: "the notification page still
-- looks old, lets update that to match more of the UI/UX of the pass").
--
-- social_notifications: every Ticket about a post also returns the post's `title` and `photoPath`, and a Recipe
-- Ticket returns the Recipe's `title` and `photoID`. Both are read live, only while the recipient can already
-- open that post or Recipe (social_can_view / recipe_visible); photo bytes stay behind the same Storage checks.
-- No comment text, score or note is added.
--
-- Additive: one behavior-preserving function replacement. No table, column, index, policy, grant or data change.
-- Older builds ignore the new keys and work unchanged.
begin;

create or replace function staygrubby.social_notifications_api(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid:=staygrubby.social_actor(); result jsonb; unread integer;
begin
 if octet_length(payload::text)>4096 then raise exception 'Invalid notifications request' using errcode='22023'; end if;
 if action='read' then
  if not staygrubby.social_notice_visible(owner,(payload->>'targetID')::uuid) then raise exception 'Notification unavailable' using errcode='42501'; end if;
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action='readAll' then
  update staygrubby.social_notifications n set read_at=now() where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 elsif action='delete' then
  -- Keep the dedupe tombstone: a delayed source retry must not recreate a dismissed notice.
  update staygrubby.social_notifications set read_at=now() where id=(payload->>'targetID')::uuid and recipient_id=owner and read_at is null;
 elsif action<>'page' then raise exception 'Unknown notification action' using errcode='22023'; end if;
 select count(*) into unread from staygrubby.social_notifications n where recipient_id=owner and read_at is null and staygrubby.social_notice_visible(owner,n.id);
 select coalesce(jsonb_agg(card order by created_at desc,id desc),'[]'::jsonb) into result from (
  select n.created_at,n.id,jsonb_build_object('id',n.id,'kind',n.kind,'actor',staygrubby.social_person(owner,n.actor_id),'targetID',n.target_id,
   'postID',case when n.kind in('like','recreated') then n.target_id when n.kind='comment' then (select post_id from staygrubby.social_comments where id=n.target_id)
    when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end,
   'createdAt',extract(epoch from n.created_at),'read',n.read_at is not null)
   ||case when n.kind in('invited','joined') then jsonb_build_object('title',(select e.metadata->>'title' from staygrubby.shared_cooks e where e.id=n.target_id)) else '{}'::jsonb end
   ||case when n.kind='recipe_shared' and exists(select 1 from staygrubby.recipe_tags t join staygrubby.recipes r on r.id=t.recipe_id
     where t.recipe_id=n.target_id and t.account_id=owner and r.owner_id=n.actor_id and n.dedupe_key='recipe-tag:'||t.recipe_id::text||':'||owner::text)
    then jsonb_build_object('tagged',true,'title',(select r.content->>'title' from staygrubby.recipes r where r.id=n.target_id),
     'canRank',not exists(select 1 from staygrubby.recipe_cooks c join staygrubby.cooking_attempts a on a.account_id=c.account_id and a.id=c.attempt_id and a.deleted_at is null
      where c.account_id=owner and c.recipe_id=n.target_id and c.completed_at is not null)) else '{}'::jsonb end
   -- The post or Recipe a Ticket is about: its name and photo, only while this viewer can open it.
   ||coalesce((select jsonb_strip_nulls(jsonb_build_object('title',p.title,
      'photoPath',case when p.photo_ready then p.photo_path end)) from staygrubby.social_posts p
     where p.id=case when n.kind in('like','recreated','post_shared') then n.target_id
       when n.kind='comment' then (select c.post_id from staygrubby.social_comments c where c.id=n.target_id)
       when n.kind in('invited','joined') then staygrubby.shared_event_post(owner,n.target_id) end
      and staygrubby.social_can_view(owner,p.id)),'{}'::jsonb)
   ||case when n.kind='recipe_shared' then coalesce((select jsonb_strip_nulls(jsonb_build_object('title',r.content->>'title','photoID',r.content->>'photoID'))
     from staygrubby.recipes r where r.id=n.target_id and staygrubby.recipe_visible(owner,r.id)),'{}'::jsonb) else '{}'::jsonb end
   ||case when n.kind='invited' then jsonb_build_object('canRank',exists(select 1 from staygrubby.shared_participants s
     where s.event_id=n.target_id and s.account_id=owner and s.state in('pending','joining'))) else '{}'::jsonb end card
  from staygrubby.social_notifications n where recipient_id=owner and staygrubby.social_notice_visible(owner,n.id)
  and (payload->>'beforeTime' is null or(n.created_at,n.id)<(to_timestamp((payload->>'beforeTime')::double precision),(payload->>'beforeID')::uuid))
  order by n.created_at desc,n.id desc limit 25) page;
 return jsonb_build_object('notifications',result,'unread',unread);
end $$;

notify pgrst,'reload schema';
commit;
