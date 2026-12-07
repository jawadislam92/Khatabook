-- One family book: type and invoice on person entries, home list for new books.
begin;
create schema if not exists test;
create table if not exists test.failures(label text);
\i supabase/tests/helpers.sql
grant usage on schema test to authenticated;
grant all on all tables in schema test to authenticated;
grant execute on all functions in schema test to authenticated;

do $$
declare
  ali uuid; awais uuid; omar uuid; fam uuid; other uuid; shop uuid; bk uuid; p uuid; e uuid; e2 uuid; sys uuid;
  t uuid; n int; s text; bal bigint; tok text;
begin
  ali := test.new_user('ali@u.com', 'Ali'); awais := test.new_user('awais@u.com', 'Awais');
  omar := test.new_user('omar@u.com', 'Omar');
  perform test.login(ali);
  fam := public.create_space('Ghar');
  shop := public.create_space('Shop', true);
  tok := public.create_invite(fam, 'member');
  perform test.login(awais);
  perform public.accept_invite(tok);
  other := public.create_space('Awais ghar');

  -- A new family book starts with the home list; a business book has none.
  perform test.login(ali);
  select count(*) into n from public.kharcha_kinds where space_id = fam;
  perform test.check(n = 10, 'a new family book gets the home list');
  select count(*) into n from public.kharcha_kinds where space_id = shop;
  perform test.check(n = 0, 'a business book gets no list');

  select id into bk from public.books where space_id = fam and is_default;
  insert into public.parties(space_id, name, created_by) values (fam, 'Bhaijaan', ali) returning id into p;

  -- A member saves a person entry with a type, then attaches an invoice.
  perform test.login(awais);
  insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, note, kind, created_by)
    values (fam, bk, p, 'gave', 250000, 'Shoes for Bhaijaan', ' shopping ', awais) returning id into e;
  select kind into s from public.entries where id = e;
  perform test.check(s = 'shopping', 'a person entry keeps its type, trimmed');
  update public.entries set receipt_path = fam::text || '/e-' || e::text || '/a.jpg' where id = e;
  select receipt_path into s from public.entries where id = e;
  perform test.check(s like fam::text || '/%', 'the creator attaches an invoice');
  perform test.check(test.fails(format('update public.entries set receipt_path = %L where id = %L', other::text || '/x.jpg', e)),
    'an invoice cannot point at another group');

  -- A stranger can neither see nor change it.
  perform test.login(omar);
  select count(*) into n from public.entries where id = e;
  perform test.check(n = 0, 'a stranger cannot see the entry');
  update public.entries set kind = 'x' where id = e;
  perform test.login(ali);
  select kind into s from public.entries where id = e;
  perform test.check(s = 'shopping', 'a stranger cannot change the type');

  -- Balances are not touched by type or invoice.
  select balance_paisa into bal from public.party_balances where party_id = p;
  perform test.check(bal = 250000, 'the balance counts the amount only');

  -- Renaming a type renames it on person entries too.
  select id into t from public.kharcha_kinds where space_id = fam and name = 'other';
  update public.entries set kind = 'other' where id = e;
  perform public.rename_kharcha_kind(t, 'Misc');
  select kind into s from public.entries where id = e;
  perform test.check(s = 'Misc', 'rename updates person entries');

  -- Entries from invoices or payments cannot carry a type or invoice.
  perform test.logout();
  sys := public.system_entry(fam, p, 'got', 100000, 'Payment', 'payment', null, ali);
  perform test.login(ali);
  perform test.check(test.fails(format('update public.entries set kind = ''fuel'' where id = %L', sys)),
    'a payment entry cannot get a type');
  perform test.logout();
  perform test.check(test.fails(format(
    'insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, kind, source_type, created_by) values (%L, %L, %L, ''gave'', 1, ''fuel'', ''invoice'', %L)',
    fam, bk, p, ali)), 'an invoice entry is created without a type');
end $$;

do $$
declare n int;
begin
  select count(*) into n from test.failures;
  if n > 0 then raise exception '% test(s) failed', n; end if;
  raise notice 'All unified book tests passed';
end $$;
rollback;
