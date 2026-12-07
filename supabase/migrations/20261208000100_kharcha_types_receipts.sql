-- Budget book, part two.
-- 1. Each book keeps its own list of types (Grocery, Rent, Fuel ...). Anyone
--    who can add to the book can add, rename or remove a type, and every
--    member sees the same list. Built in types are stored as codes so each
--    person reads them in their own language; own types are stored as written.
-- 2. An expense can carry one invoice or receipt (a photo or a PDF) kept in
--    the private "receipts" storage bucket under <space_id>/<kharcha_id>/.

-- ---------------------------------------------------------------------------
-- kharcha_kinds
-- ---------------------------------------------------------------------------
create table public.kharcha_kinds (
  id          uuid primary key default gen_random_uuid(),
  space_id    uuid not null references public.spaces(id) on delete cascade,
  name        text not null check (char_length(btrim(name)) between 1 and 40),
  sort        int not null default 0,
  created_by  uuid not null default auth.uid() references auth.users(id),
  created_at  timestamptz not null default now()
);
create unique index kharcha_kinds_space_name_idx on public.kharcha_kinds(space_id, lower(btrim(name)));
create index kharcha_kinds_created_by_idx on public.kharcha_kinds(created_by);
create trigger audit_kharcha_kinds after insert or update or delete on public.kharcha_kinds
  for each row execute function public.audit_row();

-- Family groups only, like the book itself; a type keeps its space and author.
create or replace function public.check_kharcha_kind()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if exists (select 1 from public.spaces where id = new.space_id and business_enabled) then
      raise exception 'The kharcha book is for family groups' using errcode = 'check_violation';
    end if;
    new.name := btrim(new.name);
    return new;
  end if;
  if new.space_id <> old.space_id or new.created_by <> old.created_by then
    raise exception 'That field cannot change' using errcode = 'check_violation';
  end if;
  new.name := btrim(new.name);
  return new;
end $$;
revoke execute on function public.check_kharcha_kind() from public, anon, authenticated;
create trigger kharcha_kinds_check before insert or update on public.kharcha_kinds
  for each row execute function public.check_kharcha_kind();

alter table public.kharcha_kinds enable row level security;
create policy kharcha_kinds_select on public.kharcha_kinds for select using (public.is_member(space_id));
create policy kharcha_kinds_insert on public.kharcha_kinds for insert
  with check (public.has_role_at_least(space_id, 'member') and created_by = (select auth.uid()));
create policy kharcha_kinds_update on public.kharcha_kinds for update
  using (public.has_role_at_least(space_id, 'member'))
  with check (public.has_role_at_least(space_id, 'member'));
create policy kharcha_kinds_delete on public.kharcha_kinds for delete
  using (public.has_role_at_least(space_id, 'member'));
grant select, insert, update, delete on public.kharcha_kinds to authenticated;

-- Renames a type in the list and on the book's earlier expenses, so the month
-- totals keep one line per type.
create or replace function public.rename_kharcha_kind(p_id uuid, p_name text)
returns void language plpgsql security definer set search_path = public as $$
declare v_space uuid; v_old text; v_new text := btrim(p_name);
begin
  select space_id, name into v_space, v_old from public.kharcha_kinds where id = p_id;
  if v_space is null or not public.has_role_at_least(v_space, 'member') then
    raise exception 'Type not found' using errcode = '42501';
  end if;
  if char_length(v_new) not between 1 and 40 then
    raise exception 'The name must be 1 to 40 letters' using errcode = 'check_violation';
  end if;
  update public.kharcha_kinds set name = v_new where id = p_id;
  update public.kharcha set kind = v_new
    where space_id = v_space and kind = v_old and voided_at is null;
end $$;
revoke execute on function public.rename_kharcha_kind(uuid, text) from public, anon;
grant execute on function public.rename_kharcha_kind(uuid, text) to authenticated;

-- Books that are already on get the home list they had, plus any own types
-- already used, so nothing changes for them.
insert into public.kharcha_kinds(space_id, name, sort, created_by)
select b.space_id, k.code, k.ord::int, b.set_by
from (select distinct on (space_id) space_id, set_by from public.budgets order by space_id, month) b
cross join unnest(array['grocery','vegetables','milk','meat','bills','fuel','medicine','school','repairs','other'])
  with ordinality as k(code, ord)
on conflict do nothing;

insert into public.kharcha_kinds(space_id, name, sort, created_by)
select x.space_id, x.kind, 100 + row_number() over (partition by x.space_id order by x.n desc)::int, x.created_by
from (
  select space_id, btrim(kind) as kind, count(*) as n, (array_agg(created_by))[1] as created_by
  from public.kharcha
  where kind is not null and btrim(kind) <> ''
  group by space_id, btrim(kind)
) x
on conflict do nothing;

-- ---------------------------------------------------------------------------
-- Receipts
-- ---------------------------------------------------------------------------
alter table public.kharcha add column receipt_path text
  check (receipt_path is null or (char_length(receipt_path) <= 300 and receipt_path like space_id::text || '/%'));

-- The group a receipt file belongs to: the first folder of its path. Null for
-- anything that is not a group id.
create or replace function public.receipt_space(p_name text)
returns uuid language plpgsql immutable set search_path = public as $$
begin
  return split_part(p_name, '/', 1)::uuid;
exception when others then
  return null;
end $$;
grant execute on function public.receipt_space(text) to authenticated;

do $$
begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
    values ('receipts', 'receipts', false, 5242880,
            array['image/jpeg', 'image/png', 'image/webp', 'application/pdf'])
    on conflict (id) do nothing;

    execute $p$create policy receipts_select on storage.objects for select to authenticated
      using (bucket_id = 'receipts' and public.is_member(public.receipt_space(name)))$p$;
    execute $p$create policy receipts_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'receipts' and public.has_role_at_least(public.receipt_space(name), 'member'))$p$;
    execute $p$create policy receipts_delete on storage.objects for delete to authenticated
      using (bucket_id = 'receipts' and public.has_role_at_least(public.receipt_space(name), 'member'))$p$;
  end if;
end $$;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.kharcha_kinds;
  end if;
end $$;
