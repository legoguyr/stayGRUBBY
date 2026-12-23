-- Remakes credit the original creator too (owner decision, Guy, December 23, 2026: "I like the last
-- person and the creator so 2"). A post made with Make My Version keeps `provenance.creator` (the person
-- it was made from) and gains `provenance.original`, the first creator of the chain, so the app reads
-- "Inspired by @sam · Original by @guy". `original` is left out when it is the same person as `creator`
-- or the post's own author. `social_cooking own` (the Cook page) returns the same extra field.
--
-- * cook_original follows the existing links (cooking_origins -> the post it came from -> that cook's own
--   origin ...) at read time, at most 16 steps. A cook without its own link (Cook Again of a remake) uses
--   the link of its Dish's first cook, because a remake always starts its own Dish.
-- * cook_credit_person holds the existing visibility rule for a credited person in one place, unchanged:
--   the person themselves or their Sous Chefs, while the credited post is viewable and nobody is blocked.
--   Each credited person is checked on their own, so one can show without the other.
--
-- * A copied Recipe (recipe_forks) keeps the original creator's name when its owner edits it ("the recipe
--   should be kept at the creator and creator only"). fork/fork_post already set originalCreator once and
--   carry it through every later copy; the trigger only stops an edit from replacing it.
--
-- Additive: no table, column, index, grant or change to existing rows (growth: none), and Sous Remakes
-- counting is unchanged. Older app builds ignore the new field. Never raises 40001/40P01.
begin;
create function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person)
 where (viewer=person or staygrubby.shared_friends(viewer,person)) and staygrubby.social_can_view(viewer,post)
$$;
revoke all on function staygrubby.cook_credit_person(uuid,uuid,uuid) from public,anon,authenticated,service_role;

-- The first link of the chain that `origin` belongs to: who created it, and from which post it spread.
create function staygrubby.cook_original(origin uuid) returns table(creator_id uuid,post_id uuid)
language sql stable security definer set search_path='' as $$
 with recursive chain as (
  select o.creator_id,o.post_id,1 depth from staygrubby.cooking_origins o
  where o.id=origin and o.kind='recreated' and o.creator_id is not null and o.post_id is not null
  union all
  select up.creator_id,up.post_id,chain.depth+1 from chain
  join staygrubby.social_posts p on p.id=chain.post_id
  join staygrubby.cooking_attempts made on made.account_id=p.author_id and made.id=p.source_attempt_id
  cross join lateral (
   select o.creator_id,o.post_id from staygrubby.cooking_origins o
   join staygrubby.cooking_attempts a on a.account_id=o.account_id and a.id=o.attempt_id
   where o.account_id=p.author_id and o.kind='recreated' and o.completed_at is not null
    and o.creator_id is not null and o.post_id is not null and a.dish_id=made.dish_id
    and (a.id=made.id or not exists(select 1 from staygrubby.cooking_attempts earlier
     where earlier.account_id=a.account_id and earlier.dish_id=a.dish_id and earlier.sequence_number<a.sequence_number))
   order by (a.id=made.id) desc,o.completed_at limit 1
  ) up
  where chain.depth<16
 )
 select chain.creator_id,chain.post_id from chain order by depth desc limit 1
$$;
revoke all on function staygrubby.cook_original(uuid) from public,anon,authenticated,service_role;

-- Same function as before (November's Shared Cooking layer of the post card) plus `original`.
create or replace function staygrubby.social_post_card_before_recipes(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb; original jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' then
  creator:=staygrubby.cook_credit_person(viewer,origin.creator_id,origin.post_id);
  select staygrubby.cook_credit_person(viewer,o.creator_id,o.post_id) into original from staygrubby.cook_original(origin.id) o
  where o.creator_id not in (origin.creator_id,p.author_id);
  if creator is not null or original is not null then
   card:=card||jsonb_build_object('provenance',jsonb_strip_nulls(jsonb_build_object('kind','recreated','creator',creator,'original',original)));
  end if;
 end if;
 select coalesce(jsonb_agg(staygrubby.social_person(viewer,s.account_id) order by s.account_id),'[]'::jsonb) into people
 from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
 where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state='joined'
 and staygrubby.shared_friends(p.author_id,s.account_id) and (s.account_id=viewer or staygrubby.shared_friends(viewer,s.account_id));
 if origin.kind='together' and staygrubby.shared_friends(p.author_id,origin.creator_id) and (viewer=origin.creator_id or staygrubby.shared_friends(viewer,origin.creator_id)) then
  people:=people||jsonb_build_array(staygrubby.social_person(viewer,origin.creator_id));
 end if;
 if jsonb_array_length(people)>0 then card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people)); end if;
 return card;
end $$;

alter function staygrubby.social_cooking(text,jsonb) rename to social_cooking_before_original;
revoke all on function staygrubby.social_cooking_before_original(text,jsonb) from public,anon,authenticated,service_role;
create function staygrubby.social_cooking(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; result jsonb:=staygrubby.social_cooking_before_original(action,payload); origins jsonb;
begin
 if action is distinct from 'own' then return result; end if;
 owner:=staygrubby.social_actor();
 select coalesce(jsonb_agg(e.value||coalesce((
   select jsonb_build_object('original',staygrubby.cook_credit_person(owner,o.creator_id,o.post_id))
   from staygrubby.cooking_origins mine cross join lateral staygrubby.cook_original(mine.id) o
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and o.creator_id not in (mine.creator_id,owner)),'{}'::jsonb) order by e.ordinality),'[]'::jsonb)
 into origins from jsonb_array_elements(result->'origins') with ordinality e(value,ordinality);
 return result||jsonb_build_object('origins',origins);
end $$;
revoke all on function staygrubby.social_cooking(text,jsonb) from public,anon;
grant execute on function staygrubby.social_cooking(text,jsonb) to authenticated;
create function staygrubby.keep_recipe_original_creator() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if old.content->>'originalCreator' is not null and new.content->>'originalCreator' is distinct from old.content->>'originalCreator'
  and exists(select 1 from staygrubby.recipe_forks f where f.recipe_id=new.id) then
  new.content:=jsonb_set(new.content,'{originalCreator}',old.content->'originalCreator');
 end if;
 return new;
end $$;
revoke all on function staygrubby.keep_recipe_original_creator() from public,anon,authenticated,service_role;
create trigger keep_recipe_original_creator before update of content on staygrubby.recipes
 for each row execute function staygrubby.keep_recipe_original_creator();
notify pgrst,'reload schema';
commit;
