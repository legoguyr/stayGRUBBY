-- Every Kitchen is always findable by username (owner decision, December 13, 2026).
-- Guy couldn't find @jack in Find Sous Chefs because onboarding had saved every profile as
-- private (discoverable=false). Search now has no opt-out: the only thing that hides a person
-- from someone's search is a block in either direction (already enforced by social_person).
--
-- 1. discoverable defaults to true for new profiles.
-- 2. A BEFORE trigger pins discoverable=true on every insert/update, so an older app build that
--    still sends discoverable=false through social_identity can't hide anyone. The column stays
--    (no drop/rename) so existing RPC payloads and responses keep their shape.
-- 3. One-time backfill: existing profiles with discoverable=false become findable.
--    Share audience (Public / Sous Chefs only), friendships, blocks and content visibility are
--    unchanged. Names were pre-checked against check_public_text, which the existing
--    screen_social_profile_text trigger re-runs when discoverable changes.
-- No new table; growth, retention and capacity are unchanged.
begin;
alter table staygrubby.profiles alter column discoverable set default true;

create function staygrubby.profile_always_findable() returns trigger
language plpgsql set search_path='' as $$
begin
 new.discoverable := true;
 return new;
end $$;
revoke all on function staygrubby.profile_always_findable() from public,anon,authenticated;

-- Named to sort before screen_social_profile_text, so screening sees the pinned value.
create trigger force_profile_findable before insert or update of discoverable on staygrubby.profiles
for each row execute function staygrubby.profile_always_findable();

update staygrubby.profiles set discoverable=true where not discoverable;
commit;
