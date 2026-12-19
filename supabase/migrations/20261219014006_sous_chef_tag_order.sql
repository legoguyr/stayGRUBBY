-- Tag a Sous Chef lists the people you cook with most first (owner request, December 19, 2026:
-- "orders them in when you last tagged them or ... how often you tag someone ... not alphabetical").
--
-- New read-only RPC api.sous_chef_tags('frequent'): the caller's current, taggable Sous Chefs that
-- they have tagged before, best first, as the same person cards social_people returns. Each past tag
-- (a shared_participants row on one of the caller's own shared_cooks, any state but 'removed') is
-- worth 1 point that halves every 90 days, so someone tagged often or recently ranks high and an old
-- habit fades. Ties go to the most recent tag, then username. Capped at 20 people.
--
-- Additive and read-only: no table, column, index, grant removal or data change. It reads only the
-- caller's own tagging history and applies the same eligibility as social_cooking eligible_selection
-- (friends, shared_friends, social_person visible), so it exposes nothing the caller can't already
-- see. Older app builds never call it; the client falls back to alphabetical order when it fails.
-- No new table; growth, retention and capacity are unchanged (uses shared_cooks unique(owner_id,…)
-- and the shared_participants primary key).
begin;
create function staygrubby.sous_chef_tags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare owner uuid := staygrubby.social_actor(); people jsonb;
begin
 if action is distinct from 'frequent' or octet_length(coalesce(payload,'{}'::jsonb)::text)>1024
 then raise exception 'Invalid social request' using errcode='22023'; end if;
 select coalesce(jsonb_agg(card order by score desc,last_tagged desc,username),'[]'::jsonb) into people from (
  select p.username,t.score,t.last_tagged,staygrubby.social_person(owner,t.account_id) card
  from (
   select s.account_id,
    sum(power(0.5::float8,greatest(extract(epoch from (now()-e.created_at)),0)/(90*86400.0))) score,
    max(e.created_at) last_tagged
   from staygrubby.shared_cooks e join staygrubby.shared_participants s on s.event_id=e.id
   where e.owner_id=owner and s.account_id<>owner and s.state<>'removed'
   group by s.account_id
  ) t join staygrubby.profiles p on p.account_id=t.account_id
  where p.username is not null and p.deleted_at is null and staygrubby.shared_friends(owner,t.account_id)
  order by t.score desc,t.last_tagged desc,p.username limit 20
 ) ranked where card is not null;
 return jsonb_build_object('people',people);
end $$;
revoke all on function staygrubby.sous_chef_tags(text,jsonb) from public,anon;
grant execute on function staygrubby.sous_chef_tags(text,jsonb) to authenticated;
create function api.sous_chef_tags(action text,payload jsonb default '{}'::jsonb) returns jsonb
language sql stable security invoker set search_path='' as $$ select staygrubby.sous_chef_tags(action,payload) $$;
revoke all on function api.sous_chef_tags(text,jsonb) from public,anon;
grant execute on function api.sous_chef_tags(text,jsonb) to authenticated;
notify pgrst,'reload schema';
commit;
