-- Tagged Sous Chefs show on the post right away (owner request, Guy, December 28, 2026: "I don't see the
-- tagged people on the pass. Shouldn't it show?"). Until now "Cooked with" waited until the tagged person had
-- ranked their own cook (`joined`), so a tag that was sent but not ranked yet showed to nobody, not even
-- its author. Recipe tags already show at once (recipe_tags_api); cook tags now follow the same rule.
--
-- * Shown: pending, joining and joined tags. Declining or removing a tag still takes the name off.
-- * Audience unchanged: the tagged person must still be the author's Sous Chef, and the viewer sees only
--   themselves or their own Sous Chefs in the line. Blocked, deleted and inactive people stay hidden.
-- * A remake keeps "Inspired by / Original by" when it also has tags: `provenance` stays `recreated` and
--   carries `people` beside the credit. Before, the tags replaced the credit. Older app builds ignore the
--   extra field there and keep showing the credit.
-- * Each person is named once, also when two people tagged each other for the same cook.
--
-- One read-only function body: no table, column, index, grant or data change (growth: none). Never raises
-- 40001/40P01.
begin;
create or replace function staygrubby.social_post_card_before_recipes(viewer uuid,post uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare card jsonb:=staygrubby.social_post_card_before_shared(viewer,post); p staygrubby.social_posts%rowtype;
 origin staygrubby.cooking_origins%rowtype; people jsonb; creator jsonb; original jsonb; credit jsonb;
begin
 if card is null then return null; end if;
 select * into p from staygrubby.social_posts where id=post;
 select * into origin from staygrubby.cooking_origins where account_id=p.author_id and attempt_id=p.source_attempt_id and completed_at is not null;
 if origin.kind='recreated' then
  creator:=staygrubby.cook_credit_person(viewer,origin.creator_id,origin.post_id);
  select staygrubby.cook_credit_person(viewer,o.creator_id,o.post_id) into original from staygrubby.cook_original(origin.id) o
  where o.creator_id not in (origin.creator_id,p.author_id);
  if creator is not null or original is not null then
   credit:=jsonb_strip_nulls(jsonb_build_object('kind','recreated','creator',creator,'original',original));
  end if;
 end if;
 select coalesce(jsonb_agg(x.person order by x.person->>'username'),'[]'::jsonb) into people from (
  select staygrubby.social_person(viewer,t.account_id) person from (
   select s.account_id from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
   where e.owner_id=p.author_id and e.source_attempt_id=p.source_attempt_id and s.state in('pending','joining','joined')
   union
   select origin.creator_id where origin.kind='together'
  ) t
  where staygrubby.shared_friends(p.author_id,t.account_id) and (t.account_id=viewer or staygrubby.shared_friends(viewer,t.account_id))
 ) x where x.person is not null;
 if credit is not null then
  card:=card||jsonb_build_object('provenance',credit||case when jsonb_array_length(people)>0 then jsonb_build_object('people',people) else '{}'::jsonb end);
 elsif jsonb_array_length(people)>0 then
  card:=card||jsonb_build_object('provenance',jsonb_build_object('kind','together','people',people));
 end if;
 return card;
end $$;
notify pgrst,'reload schema';
commit;
