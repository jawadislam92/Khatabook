-- One family book. "I gave / I got" and the budget book become one Add screen,
-- so a person's entry can carry the same things as a house expense: a type
-- from the book's list and one invoice (photo or PDF) in the receipts bucket.
-- House money stays in kharcha, person money stays in entries; nothing moves.

alter table public.entries
  add column kind text check (kind is null or char_length(btrim(kind)) between 1 and 40),
  add column receipt_path text
    check (receipt_path is null or (char_length(receipt_path) <= 300 and receipt_path like space_id::text || '/%'));

-- Same rules as before, plus: type and invoice change only on manual entries.
create or replace function public.check_entry()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_lock date;
  v_book_space uuid;
  v_party_space uuid;
begin
  select locked_until, space_id into v_lock, v_book_space from public.books where id = new.book_id and deleted_at is null;
  if v_book_space is null or v_book_space <> new.space_id then
    raise exception 'Book does not belong to this space' using errcode = 'check_violation';
  end if;
  select space_id into v_party_space from public.parties where id = new.party_id and deleted_at is null;
  if v_party_space is null or v_party_space <> new.space_id then
    raise exception 'Party does not belong to this space' using errcode = 'check_violation';
  end if;
  if v_lock is not null and new.entry_date <= v_lock then
    raise exception 'This month is locked' using errcode = 'check_violation';
  end if;
  if new.kind is not null then
    new.kind := btrim(new.kind);
  end if;
  if tg_op = 'UPDATE' then
    if v_lock is not null and old.entry_date <= v_lock then
      raise exception 'This month is locked' using errcode = 'check_violation';
    end if;
    if old.voided_at is not null then
      raise exception 'A voided entry cannot change' using errcode = 'check_violation';
    end if;
    if old.source_type <> 'manual' and (new.amount_paisa <> old.amount_paisa or new.direction <> old.direction
        or new.kind is distinct from old.kind or new.receipt_path is distinct from old.receipt_path) then
      raise exception 'Entries created from invoices or payments change through their source' using errcode = 'check_violation';
    end if;
    if new.space_id <> old.space_id or new.book_id <> old.book_id or new.created_by <> old.created_by
       or new.source_type <> old.source_type or new.reversal_of is distinct from old.reversal_of then
      raise exception 'That field cannot change' using errcode = 'check_violation';
    end if;
  elsif new.source_type <> 'manual' and (new.kind is not null or new.receipt_path is not null) then
    raise exception 'Entries created from invoices or payments have no type or invoice' using errcode = 'check_violation';
  end if;
  return new;
end $$;
revoke execute on function public.check_entry() from public, anon, authenticated;

-- Renaming a type also renames it on person entries.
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
  update public.entries set kind = v_new
    where space_id = v_space and kind = v_old and voided_at is null and source_type = 'manual';
end $$;
revoke execute on function public.rename_kharcha_kind(uuid, text) from public, anon;
grant execute on function public.rename_kharcha_kind(uuid, text) to authenticated;

-- Every family book starts with the home list, so the type chips are never
-- empty. Books that already have a list keep it as it is.
create or replace function public.seed_home_kinds(p_space uuid, p_by uuid)
returns void language sql security definer set search_path = public as $$
  insert into public.kharcha_kinds(space_id, name, sort, created_by)
  select p_space, k.code, k.ord::int, p_by
  from unnest(array['grocery','vegetables','milk','meat','bills','fuel','medicine','school','repairs','other'])
    with ordinality as k(code, ord)
  on conflict do nothing;
$$;
revoke execute on function public.seed_home_kinds(uuid, uuid) from public, anon, authenticated;

select public.seed_home_kinds(s.id, s.created_by)
from public.spaces s
where not s.business_enabled and s.deleted_at is null
  and not exists (select 1 from public.kharcha_kinds k where k.space_id = s.id);

create or replace function public.spaces_seed_kinds()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not new.business_enabled then
    perform public.seed_home_kinds(new.id, new.created_by);
  end if;
  return new;
end $$;
revoke execute on function public.spaces_seed_kinds() from public, anon, authenticated;
create trigger spaces_seed_kinds after insert on public.spaces
  for each row execute function public.spaces_seed_kinds();
