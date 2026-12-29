-- "Inspired by" and "Original by" open that post (owner request, Guy, December 29, 2026: what should tapping
-- them open; recommended option under his standing rule). Until now the app only received the person.
--
-- * cook_credit_person adds `postID`, the credited post, to the person it returns. Both readers of the credit
--   gain it: post cards and the Cook page (`social_cooking own`).
-- * Nothing new is revealed: the person is still returned only while this viewer may open that exact post
--   (social_can_view) and social_person allows the person, so a null result stays null.
--
-- One read-only function body: no table, column, index, grant, access rule or data change (growth: none).
-- Shipped builds ignore the extra key. Never raises 40001/40P01.
-- Rollback: run the previous body from 20261224001625_credit_visible_to_everyone (the same line without the
-- `||jsonb_build_object(...)`); the app then opens the person's Kitchen as before.
begin;
create or replace function staygrubby.cook_credit_person(viewer uuid,person uuid,post uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select staygrubby.social_person(viewer,person)||jsonb_build_object('postID',post) where staygrubby.social_can_view(viewer,post)
$$;
notify pgrst,'reload schema';
commit;
