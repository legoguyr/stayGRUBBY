-- Credit is visible to everyone who can open the posts (owner decision, Guy, December 24, 2026: "Show credit
-- to everyone" - anyone who can open both posts sees who inspired it; blocked people and private posts stay
-- hidden). Until now only the credited person and their Sous Chefs saw it, the rule from before sharing
-- became public by default (December 13, 2026).
--
-- * cook_credit_person drops only the Sous Chef condition. The credited post must still be viewable by this
--   viewer (social_can_view: published, not removed or hidden, its author Public or a Sous Chef, no block)
--   and social_person still hides blocked, deleted and inactive people. "Cooked with" is unchanged.
-- * The Cook page (`social_cooking own`) follows the same rule for the person a remake was made from.
--
-- Two read-only function bodies: no table, column, index, grant or data change (growth: none). The response
-- shape is unchanged, so shipped app builds keep working. Never raises 40001/40P01.
begin;
create or replace function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person) where staygrubby.social_can_view(viewer,post)
$$;

create or replace function staygrubby.social_cooking_before_tag_prefill(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare owner uuid; result jsonb:=staygrubby.social_cooking_before_original(action,payload); origins jsonb;
begin
 if action is distinct from 'own' then return result; end if;
 owner:=staygrubby.social_actor();
 select coalesce(jsonb_agg(e.value
  ||coalesce((select jsonb_build_object('creator',credit.person) from staygrubby.cooking_origins mine
   cross join lateral (select staygrubby.cook_credit_person(owner,mine.creator_id,mine.post_id) person) credit
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and mine.kind='recreated' and credit.person is not null),'{}'::jsonb)
  ||coalesce((select jsonb_build_object('original',staygrubby.cook_credit_person(owner,o.creator_id,o.post_id))
   from staygrubby.cooking_origins mine cross join lateral staygrubby.cook_original(mine.id) o
   where mine.id=(e.value->>'id')::uuid and mine.account_id=owner and o.creator_id not in (mine.creator_id,owner)),'{}'::jsonb) order by e.ordinality),'[]'::jsonb)
 into origins from jsonb_array_elements(result->'origins') with ordinality e(value,ordinality);
 return result||jsonb_build_object('origins',origins);
end $$;
notify pgrst,'reload schema';
commit;
