-- Delete my account (Google Play requires it, the privacy policy promises it).
--
-- delete_my_account() does the database part for the signed in person:
--   * books that are only theirs (the personal space, groups with no other
--     member, groups they already deleted as owner) are erased for good, with
--     everything in them and their audit rows;
--   * shared books they own pass to the longest standing manager, else member;
--   * they leave every shared book; what they wrote there stays with the book,
--     because the others rely on it, and shows as "Deleted user";
--   * their name, phone and photo are wiped, devices and inbox removed.
-- It returns the erased space ids so the delete_account Edge Function can
-- remove their files from storage, then soft delete the auth user (email gone,
-- sign in impossible). The auth row stays so old records keep a valid author.

-- Three guards must step aside while a whole book is being erased. The flag is
-- set only inside delete_my_account and only for that one statement.
create or replace function public.block_delete()
returns trigger language plpgsql set search_path = public as $$
begin
  if current_setting('app.erasing_account', true) = 'on' then
    return old;
  end if;
  raise exception 'Entries are never deleted. Use void_entry.' using errcode = '42501';
end $$;
revoke execute on function public.block_delete() from public, anon, authenticated;

create or replace function public.protect_last_owner()
returns trigger language plpgsql as $$
declare
  v_owners int;
begin
  if tg_op = 'DELETE' and current_setting('app.erasing_account', true) = 'on' then
    return old;
  end if;
  if (tg_op = 'DELETE' and old.role = 'owner')
     or (tg_op = 'UPDATE' and old.role = 'owner' and new.role <> 'owner') then
    select count(*) into v_owners from public.space_members
      where space_id = old.space_id and role = 'owner' and user_id <> old.user_id;
    if v_owners = 0 then
      raise exception 'A space must keep at least one owner' using errcode = 'check_violation';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;

create or replace function public.check_job_items()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_status public.job_status;
begin
  if tg_op = 'DELETE' and current_setting('app.erasing_account', true) = 'on' then
    return old;
  end if;
  select status into v_status from public.jobs where id = coalesce(new.job_id, old.job_id);
  if v_status in ('invoiced', 'paid') then
    raise exception 'This job is invoiced; its items are frozen' using errcode = 'check_violation';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
revoke execute on function public.check_job_items() from public, anon, authenticated;

create or replace function public.delete_my_account()
returns uuid[] language plpgsql security definer set search_path = public as $$
declare
  v_me    uuid := auth.uid();
  v_erase uuid[];
  v_space uuid;
  v_heir  uuid;
begin
  if v_me is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;

  select coalesce(array_agg(s.id), '{}') into v_erase
  from public.spaces s
  join public.space_members m on m.space_id = s.id and m.user_id = v_me
  where not exists (select 1 from public.space_members o
                    where o.space_id = s.id and o.user_id <> v_me)
     or (s.deleted_at is not null and m.role = 'owner');

  -- Shared books I own get a new owner before I leave.
  for v_space in
    select m.space_id from public.space_members m
    where m.user_id = v_me and m.role = 'owner' and not (m.space_id = any(v_erase))
  loop
    if not exists (select 1 from public.space_members
                   where space_id = v_space and role = 'owner' and user_id <> v_me) then
      select o.user_id into v_heir from public.space_members o
        where o.space_id = v_space and o.user_id <> v_me
        order by public.role_rank(o.role) desc, o.joined_at, o.user_id
        limit 1;
      update public.space_members set role = 'owner'
        where space_id = v_space and user_id = v_heir;
    end if;
  end loop;

  if cardinality(v_erase) > 0 then
    perform set_config('app.erasing_account', 'on', true);
    delete from public.spaces where id = any(v_erase);
    perform set_config('app.erasing_account', 'off', true);
    delete from public.audit_log
      where (table_name = 'spaces' and row_id = any(v_erase::text[]))
         or (old_row->>'space_id') = any(v_erase::text[])
         or (new_row->>'space_id') = any(v_erase::text[]);
  end if;

  delete from public.space_members where user_id = v_me;
  delete from public.invites where created_by = v_me and used_at is null;
  update public.parties set linked_user_id = null where linked_user_id = v_me;
  update public.scheduled_notifications
    set recipients = array_remove(recipients, v_me)
    where v_me = any(recipients) and sent_at is null and cancelled_at is null;
  update public.scheduled_notifications set cancelled_at = now()
    where cardinality(recipients) = 0 and sent_at is null and cancelled_at is null;
  delete from public.notifications where user_id = v_me;
  delete from public.devices where user_id = v_me;
  delete from public.client_errors where user_id = v_me;

  update public.profiles
    set display_name = 'Deleted user', phone_hash = null, phone_display = null, avatar_path = null
    where user_id = v_me;
  delete from public.audit_log where table_name = 'profiles' and row_id = v_me::text;

  return v_erase;
end $$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
