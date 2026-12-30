-- Shared link previews show the food (owner request, Guy, December 30, 2026): when a StayGrubby link is shared
-- in Messages, Instagram and similar apps, the preview shows the Dish or Recipe name and its photo.
--
-- Those apps read a link without signing in, so this is the one signed-out read in the product. It is kept
-- narrow:
-- 1. staygrubby.link_preview returns only a title and one already-shared photo's Storage location, for one exact
--    post or Recipe ID. It never returns a person, score, description, note, ingredient or list.
-- 2. It answers only when any signed-in account could open the item: published/shared, active, not deleted or
--    hidden, and the owner's share_audience is 'public'. Sous Chefs only, private, hidden, deleted and unknown
--    items all return null, so a preview cannot tell them apart. There is no viewer, so blocks cannot apply.
-- 3. Only service_role may call it (the link-preview Edge Function). anon and authenticated gain nothing, and no
--    policy, bucket, table or existing function changes.
-- A Recipe without its own photo uses the photo of the owner's newest public post that shares that Recipe; a
-- private cooking photo is never used.
-- Additive: two new functions. No table, column, index or data change, no growth. Reverting = drop both.
begin;

create function staygrubby.link_preview(kind text,target uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare owner uuid; result jsonb; photo text; recipe uuid; food jsonb;
begin
 if kind is null or kind not in ('post','recipe','post_recipe') or target is null then return null; end if;
 if kind='recipe' then
  select r.owner_id,r.id,r.content into owner,recipe,food from staygrubby.recipes r
  where r.id=target and r.moderation_state='active' and r.visibility='friends';
 else
  select p.author_id,case when p.photo_ready then p.photo_path end,jsonb_build_object('title',p.title) into owner,photo,food
  from staygrubby.social_posts p where p.id=target and p.published and p.deleted_at is null and p.moderation_state='active';
  if kind='post_recipe' and owner is not null then
   select r.id,v.content into recipe,food from staygrubby.post_recipes s
   join staygrubby.recipes r on r.id=s.recipe_id and r.owner_id=owner and r.moderation_state='active' and r.visibility='friends'
   join staygrubby.recipe_revisions v on v.recipe_id=s.recipe_id and v.revision=s.recipe_revision
   where s.post_id=target;
   if recipe is null then return null; end if;
  end if;
 end if;
 if owner is null or not exists(select 1 from staygrubby.accounts a join staygrubby.profiles p on p.account_id=a.id
  where a.id=owner and a.status='active' and p.social_state='active' and p.deleted_at is null and p.share_audience='public') then return null; end if;
 if nullif(btrim(food->>'title'),'') is null then return null; end if;
 result:=jsonb_build_object('title',left(btrim(food->>'title'),200));
 if photo is not null then return result||jsonb_build_object('bucket','social-photos','path',photo); end if;
 if recipe is null then return result; end if;
 select f.path into photo from staygrubby.recipe_photos f where f.id::text=food->>'photoID' and f.owner_id=owner and f.ready;
 if photo is not null then return result||jsonb_build_object('bucket','recipe-photos','path',photo); end if;
 select p.photo_path into photo from staygrubby.post_recipes s join staygrubby.social_posts p on p.id=s.post_id
 where s.recipe_id=recipe and p.author_id=owner and p.published and p.deleted_at is null and p.moderation_state='active' and p.photo_ready
 order by p.created_at desc,p.id desc limit 1;
 if photo is not null then return result||jsonb_build_object('bucket','social-photos','path',photo); end if;
 return result;
end $$;
revoke all on function staygrubby.link_preview(text,uuid) from public,anon,authenticated,service_role;

create function api.link_preview(kind text,target uuid) returns jsonb
language sql stable security definer set search_path='' as $$ select staygrubby.link_preview(kind,target) $$;
revoke all on function api.link_preview(text,uuid) from public,anon,authenticated;
grant execute on function api.link_preview(text,uuid) to service_role;

notify pgrst,'reload schema';
commit;
