-- "Who recorded what" on a family book counted only person entries, so house
-- spending (kharcha) never showed who wrote it. Count both: house money out
-- with gave, house money in with got. Same columns as before.
create or replace view public.space_member_stats with (security_invoker = true) as
  with rec as (
    select e.space_id, e.created_by, e.direction::text as direction,
           e.amount_paisa, e.created_at
    from public.entries e
    where e.voided_at is null and e.source_type <> 'reversal'
    union all
    select k.space_id, k.created_by,
           case k.direction when 'out' then 'gave' else 'got' end,
           k.amount_paisa, k.created_at
    from public.kharcha k
    where k.voided_at is null
  )
  select m.space_id, m.user_id, pr.display_name, m.role, m.joined_at,
         count(r.created_by)::int as entries_count,
         coalesce(sum(r.amount_paisa) filter (where r.direction = 'gave'), 0)::bigint as gave_paisa,
         coalesce(sum(r.amount_paisa) filter (where r.direction = 'got'), 0)::bigint as got_paisa,
         max(r.created_at) as last_entry_at
  from public.space_members m
  left join public.profiles pr on pr.user_id = m.user_id
  left join rec r on r.space_id = m.space_id and r.created_by = m.user_id
  group by m.space_id, m.user_id, pr.display_name, m.role, m.joined_at;

grant select on public.space_member_stats to authenticated;
