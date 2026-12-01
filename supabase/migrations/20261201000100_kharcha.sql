-- Monthly kharcha book for family groups: house spending against a monthly
-- budget. Things bought for a person are ordinary ledger entries on that
-- person, so they never appear here. Business groups do not have it.

-- ---------------------------------------------------------------------------
-- budgets: one row per month in which the budget was set or changed. A month
-- without a row uses the latest earlier row, so a change never rewrites past
-- months. amount_paisa null means the book is switched off from that month.
-- ---------------------------------------------------------------------------
create table public.budgets (
  space_id      uuid not null references public.spaces(id) on delete cascade,
  month         date not null check (extract(day from month) = 1),
  amount_paisa  bigint check (amount_paisa is null or amount_paisa >= 0),
  set_by        uuid not null references auth.users(id),
  set_at        timestamptz not null default now(),
  primary key (space_id, month)
);
create index budgets_set_by_idx on public.budgets(set_by);
-- No audit trigger: the row has no single id, and set_by / set_at say who and when.

-- ---------------------------------------------------------------------------
-- kharcha: money out of (or into) the house budget.
-- ---------------------------------------------------------------------------
create table public.kharcha (
  id            uuid primary key default gen_random_uuid(),
  space_id      uuid not null references public.spaces(id) on delete cascade,
  direction     text not null default 'out' check (direction in ('out', 'in')),
  amount_paisa  bigint not null check (amount_paisa > 0),
  entry_date    date not null default current_date,
  item          text not null check (char_length(btrim(item)) between 1 and 120),
  kind          text check (kind is null or char_length(kind) between 1 and 40),
  note          text check (note is null or char_length(note) <= 500),
  created_by    uuid not null references auth.users(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  voided_at     timestamptz,
  voided_by     uuid references auth.users(id)
);
-- Lets the API attach the author's name (profiles:created_by), as entries do.
alter table public.kharcha add constraint kharcha_created_by_profile_fkey
  foreign key (created_by) references public.profiles(user_id);
create index kharcha_space_date_idx on public.kharcha(space_id, entry_date desc);
create index kharcha_created_by_idx on public.kharcha(created_by);
create index kharcha_voided_by_idx on public.kharcha(voided_by) where voided_by is not null;
create trigger kharcha_updated_at before update on public.kharcha
  for each row execute function public.set_updated_at();
create trigger audit_kharcha after insert or update or delete on public.kharcha
  for each row execute function public.audit_row();

-- Family groups only, and a row keeps its space, author and creation time.
-- Once deleted (voided) a row stays deleted.
create or replace function public.check_kharcha()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if exists (select 1 from public.spaces where id = new.space_id and business_enabled) then
      raise exception 'The kharcha book is for family groups' using errcode = 'check_violation';
    end if;
    if new.voided_at is not null or new.voided_by is not null then
      raise exception 'A new row cannot be deleted' using errcode = 'check_violation';
    end if;
    return new;
  end if;
  if new.space_id <> old.space_id or new.created_by <> old.created_by or new.created_at <> old.created_at then
    raise exception 'That field cannot change' using errcode = 'check_violation';
  end if;
  if old.voided_at is not null then
    raise exception 'This was deleted' using errcode = 'check_violation';
  end if;
  if new.voided_at is not null then
    new.voided_at := now();
    new.voided_by := auth.uid();
  else
    new.voided_by := null;
  end if;
  return new;
end $$;
revoke execute on function public.check_kharcha() from public, anon, authenticated;
create trigger kharcha_check before insert or update on public.kharcha
  for each row execute function public.check_kharcha();

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------
create or replace function public.budget_for(p_space uuid, p_month date default current_date)
returns bigint language sql stable security definer set search_path = public as $$
  select b.amount_paisa from public.budgets b
  where public.is_member(p_space) and b.space_id = p_space
    and b.month <= date_trunc('month', p_month)::date
  order by b.month desc limit 1
$$;
revoke execute on function public.budget_for(uuid, date) from public, anon;
grant execute on function public.budget_for(uuid, date) to authenticated;

create or replace function public.set_budget(p_space uuid, p_amount_paisa bigint, p_month date default current_date)
returns void language plpgsql security definer set search_path = public as $$
declare v_month date := date_trunc('month', p_month)::date;
begin
  if not public.has_role_at_least(p_space, 'manager') then
    raise exception 'Only the owner or a manager can set the budget' using errcode = '42501';
  end if;
  if exists (select 1 from public.spaces where id = p_space and business_enabled) then
    raise exception 'The kharcha book is for family groups' using errcode = 'check_violation';
  end if;
  if p_amount_paisa is not null and p_amount_paisa < 0 then
    raise exception 'The budget cannot be below zero' using errcode = 'check_violation';
  end if;
  insert into public.budgets(space_id, month, amount_paisa, set_by)
    values (p_space, v_month, p_amount_paisa, auth.uid())
  on conflict (space_id, month) do update
    set amount_paisa = excluded.amount_paisa, set_by = excluded.set_by, set_at = now();
end $$;
revoke execute on function public.set_budget(uuid, bigint, date) from public, anon;
grant execute on function public.set_budget(uuid, bigint, date) to authenticated;

-- ---------------------------------------------------------------------------
-- Row Level Security: members see and add; the creator or a manager edits;
-- nobody deletes (delete is a soft void).
-- ---------------------------------------------------------------------------
alter table public.budgets enable row level security;
alter table public.kharcha enable row level security;

create policy budgets_select on public.budgets for select using (public.is_member(space_id));

create policy kharcha_select on public.kharcha for select using (public.is_member(space_id));
create policy kharcha_insert on public.kharcha for insert
  with check (public.has_role_at_least(space_id, 'member') and created_by = (select auth.uid()));
create policy kharcha_update on public.kharcha for update
  using (
    public.has_role_at_least(space_id, 'manager')
    or (created_by = (select auth.uid()) and public.has_role_at_least(space_id, 'member'))
  )
  with check (
    public.has_role_at_least(space_id, 'manager')
    or (created_by = (select auth.uid()) and public.has_role_at_least(space_id, 'member'))
  );

grant select on public.budgets to authenticated;
grant select, insert, update on public.kharcha to authenticated;
revoke insert, update, delete on public.budgets from authenticated;
revoke delete on public.kharcha from authenticated;

-- Live updates for people watching the same family group.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.kharcha, public.budgets;
  end if;
end $$;
