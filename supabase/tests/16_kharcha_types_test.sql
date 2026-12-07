-- Budget book types list per book, renames, receipt paths.
begin;
create schema if not exists test;
create table if not exists test.failures(label text);
\i supabase/tests/helpers.sql
grant usage on schema test to authenticated;
grant all on all tables in schema test to authenticated;
grant execute on all functions in schema test to authenticated;

do $$
declare
  ali uuid; awais uuid; sara uuid; omar uuid; fam uuid; shop uuid; t1 uuid; t2 uuid; k1 uuid; tok text;
  n int; s text;
begin
  ali := test.new_user('ali@t.com', 'Ali'); awais := test.new_user('awais@t.com', 'Awais');
  sara := test.new_user('sara@t.com', 'Sara'); omar := test.new_user('omar@t.com', 'Omar');
  perform test.login(ali);
  fam := public.create_space('Ghar');
  shop := public.create_space('Shop', true);
  tok := public.create_invite(fam, 'member'); perform test.login(awais); perform public.accept_invite(tok);
  perform test.login(ali);
  tok := public.create_invite(fam, 'viewer'); perform test.login(sara); perform public.accept_invite(tok);

  -- A member adds types; everyone in the book sees them.
  perform test.login(awais);
  insert into public.kharcha_kinds(space_id, name, sort) values (fam, '  Rent ', 1) returning id into t1;
  insert into public.kharcha_kinds(space_id, name, sort) values (fam, 'Tuition', 2) returning id into t2;
  select name into s from public.kharcha_kinds where id = t1;
  perform test.check(s = 'Rent', 'spaces around a name are trimmed');
  perform test.check(test.fails(format('insert into public.kharcha_kinds(space_id, name) values (%L, ''rent'')', fam)),
    'the same name twice is refused');
  perform test.check(test.fails(format('insert into public.kharcha_kinds(space_id, name) values (%L, ''   '')', fam)),
    'an empty name is refused');

  perform test.login(sara);
  select count(*) into n from public.kharcha_kinds where space_id = fam;
  perform test.check(n = 12, 'a viewer sees the types');
  perform test.check(test.fails(format('insert into public.kharcha_kinds(space_id, name, created_by) values (%L, ''Fuel'', %L)', fam, sara)),
    'a viewer cannot add a type');
  delete from public.kharcha_kinds where id = t1;
  select count(*) into n from public.kharcha_kinds where id = t1;
  perform test.check(n = 1, 'a viewer cannot remove a type');

  perform test.login(omar);
  select count(*) into n from public.kharcha_kinds where space_id = fam;
  perform test.check(n = 0, 'a stranger sees no types');
  perform test.check(test.fails(format('select public.rename_kharcha_kind(%L, ''X'')', t1)), 'a stranger cannot rename');

  perform test.login(ali);
  perform test.check(test.fails(format('insert into public.kharcha_kinds(space_id, name, created_by) values (%L, ''Fuel'', %L)', shop, ali)),
    'a business group has no types');

  -- Rename changes the list and earlier expenses of that type.
  perform test.login(awais);
  insert into public.kharcha(space_id, amount_paisa, item, kind, created_by)
    values (fam, 500000, 'December rent', 'Rent', awais) returning id into k1;
  perform test.login(ali);
  perform public.rename_kharcha_kind(t1, 'House rent');
  select kind into s from public.kharcha where id = k1;
  perform test.check(s = 'House rent', 'rename updates earlier expenses');
  select name into s from public.kharcha_kinds where id = t1;
  perform test.check(s = 'House rent', 'rename updates the list');
  perform test.check(test.fails(format('select public.rename_kharcha_kind(%L, '''')', t1)), 'cannot rename to nothing');

  -- Removing a type leaves earlier expenses as they were.
  perform test.login(awais);
  delete from public.kharcha_kinds where id = t1;
  select count(*) into n from public.kharcha_kinds where id = t1;
  perform test.check(n = 0, 'a member removes a type');
  select kind into s from public.kharcha where id = k1;
  perform test.check(s = 'House rent', 'removing a type keeps earlier expenses');

  -- Receipt path must sit under the book's own folder.
  update public.kharcha set receipt_path = fam::text || '/' || k1::text || '/a.jpg' where id = k1;
  select receipt_path into s from public.kharcha where id = k1;
  perform test.check(s like fam::text || '/%', 'the creator attaches a receipt');
  perform test.check(test.fails(format('update public.kharcha set receipt_path = %L where id = %L', shop::text || '/x.jpg', k1)),
    'a receipt cannot point at another group');
  perform test.check(public.receipt_space(fam::text || '/x/y.pdf') = fam, 'receipt_space reads the group');
  perform test.check(public.receipt_space('not-a-uuid/y.pdf') is null, 'receipt_space ignores bad paths');

  -- A deleted group hides its types.
  perform test.login(ali);
  perform public.delete_space(fam);
  select count(*) into n from public.kharcha_kinds where space_id = fam;
  perform test.check(n = 0, 'a deleted group hides its types');
end $$;

do $$
declare n int;
begin
  select count(*) into n from test.failures;
  if n > 0 then raise exception '% test(s) failed', n; end if;
  raise notice 'All kharcha types tests passed';
end $$;
rollback;
