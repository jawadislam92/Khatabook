begin;
create schema if not exists test;
create table if not exists test.failures(label text);
\i supabase/tests/helpers.sql
grant usage on schema test to authenticated;
grant all on all tables in schema test to authenticated;
grant execute on all functions in schema test to authenticated;

do $$
declare
  ali uuid; bilal uuid; omar uuid;
  personal uuid; solo uuid; soloshop uuid; shop uuid; omars uuid;
  b uuid; c uuid; cust uuid; item uuid; job uuid; inv uuid; tok text;
  ali_shop_entry uuid; ali_omar_entry uuid; erased uuid[]; n int; txt text; r public.member_role;
begin
  ali := test.new_user('ali@x.com', 'Ali'); bilal := test.new_user('bilal@x.com', 'Bilal'); omar := test.new_user('omar@x.com', 'Omar');
  update public.profiles set phone_display = '0300 1234567', phone_hash = 'h' where user_id = ali;
  select id into personal from public.spaces where created_by = ali and name = 'Family';

  perform test.login(ali);
  -- A family book only Ali uses, with a house expense and a person entry.
  solo := public.create_space('Solo');
  insert into public.kharcha(space_id, amount_paisa, item, created_by) values (solo, 50000, 'Milk', ali);
  select id into b from public.books where space_id = solo;
  insert into public.parties(space_id, name, created_by) values (solo, 'Cousin', ali) returning id into c;
  insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, created_by) values (solo, b, c, 'gave', 1000, ali);

  -- A business only Ali uses, with an invoiced job (its items are frozen).
  soloshop := public.create_space('Solo shop', true);
  insert into public.parties(space_id, name, is_customer, created_by) values (soloshop, 'Mr Khan', true, ali) returning id into cust;
  insert into public.items(space_id, name_en, unit, sale_price_paisa, created_by) values (soloshop, 'Camera', 'pc', 450000, ali) returning id into item;
  job := public.create_job(soloshop, cust, 'Install', 'cctv_install', now() + interval '1 hour', array[ali]);
  perform public.set_job_status(job, 'working');
  insert into public.job_items(job_id, space_id, item_id, description, qty, unit_price_paisa, created_by)
    values (job, soloshop, item, 'Camera', 1, 450000, ali);
  perform public.set_job_status(job, 'finished');
  inv := public.issue_invoice(job, 0, 100000, 'cash', null);

  -- A shared business Ali owns, Bilal is a manager there.
  shop := public.create_space('Shop', true);
  tok := public.create_invite(shop, 'manager');
  perform test.login(bilal); perform public.accept_invite(tok);
  perform test.login(ali);
  select id into b from public.books where space_id = shop;
  insert into public.parties(space_id, name, created_by) values (shop, 'Supplier', ali) returning id into c;
  insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, created_by)
    values (shop, b, c, 'gave', 2000, ali) returning id into ali_shop_entry;

  -- Omar's family book, Ali is a member and wrote there.
  perform test.login(omar);
  omars := public.create_space('Omar family');
  tok := public.create_invite(omars, 'member');
  perform test.login(ali); perform public.accept_invite(tok);
  select id into b from public.books where space_id = omars;
  insert into public.parties(space_id, name, created_by) values (omars, 'Dhobi', ali) returning id into c;
  insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, created_by)
    values (omars, b, c, 'gave', 3000, ali) returning id into ali_omar_entry;

  perform test.logout();
  update public.parties set linked_user_id = ali where id = c;
  insert into public.devices(user_id, fcm_token, platform) values (ali, 'tok-ali', 'android');

  -- Signed out nobody can call it.
  perform test.check(test.fails('select public.delete_my_account()'), 'needs a signed in person');

  perform test.login(ali);
  erased := public.delete_my_account();
  perform test.logout();

  perform test.check(personal = any(erased) and solo = any(erased) and soloshop = any(erased), 'own books are listed for file clean up');
  perform test.check(not (shop = any(erased)) and not (omars = any(erased)), 'shared books are not erased');
  select count(*) into n from public.spaces where id = any(array[personal, solo, soloshop]);
  perform test.check(n = 0, 'own books are erased for good');
  select count(*) into n from public.entries where space_id = any(array[personal, solo, soloshop]);
  perform test.check(n = 0, 'their entries are gone');
  select count(*) into n from public.kharcha where space_id = solo;
  perform test.check(n = 0, 'house expenses are gone');
  select count(*) into n from public.invoices where space_id = soloshop;
  perform test.check(n = 0, 'invoices of an own business are gone');
  select count(*) into n from public.audit_log
    where (old_row->>'space_id') = any(array[solo, soloshop]::text[])
       or (new_row->>'space_id') = any(array[solo, soloshop]::text[])
       or (table_name = 'spaces' and row_id = any(array[solo, soloshop]::text[]));
  perform test.check(n = 0, 'no audit copy of erased books is kept');

  select role into r from public.space_members where space_id = shop and user_id = bilal;
  perform test.check(r = 'owner', 'the manager takes over a shared book');
  select count(*) into n from public.space_members where user_id = ali;
  perform test.check(n = 0, 'left every book');
  select count(*) into n from public.entries where id in (ali_shop_entry, ali_omar_entry);
  perform test.check(n = 2, 'what they wrote in shared books stays');
  select count(*) into n from public.parties where linked_user_id = ali;
  perform test.check(n = 0, 'no person stays linked to the account');

  select display_name into txt from public.profiles where user_id = ali;
  perform test.check(txt = 'Deleted user', 'name is replaced');
  select count(*) into n from public.profiles where user_id = ali and (phone_display is not null or phone_hash is not null);
  perform test.check(n = 0, 'phone is wiped');
  select count(*) into n from public.devices where user_id = ali;
  perform test.check(n = 0, 'push tokens are removed');

  perform test.login(bilal);
  select count(*) into n from public.entries where space_id = shop;
  perform test.check(n >= 1, 'the new owner still sees the book');
  perform test.login(omar);
  select count(*) into n from public.spaces where id = omars;
  perform test.check(n = 1, 'other people''s books are untouched');
end $$;

do $$ begin
  if exists (select 1 from test.failures) then
    raise exception 'delete account tests failed: %', (select string_agg(label, ', ') from test.failures);
  end if;
  raise notice 'All delete account tests passed';
end $$;
rollback;
