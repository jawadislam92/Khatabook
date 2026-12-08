-- Who recorded what: house spending counts for the member who wrote it.
begin;
create schema if not exists test;
create table if not exists test.failures(label text);
\i supabase/tests/helpers.sql
grant usage on schema test to authenticated;
grant all on all tables in schema test to authenticated;
grant execute on all functions in schema test to authenticated;

do $$
declare
  ali uuid; awais uuid; omar uuid; fam uuid; bk uuid; p uuid; k uuid; tok text;
  n int; gave bigint; got bigint;
begin
  ali := test.new_user('ali@u.com', 'Ali'); awais := test.new_user('awais@u.com', 'Awais');
  omar := test.new_user('omar@u.com', 'Omar');
  perform test.login(ali);
  fam := public.create_space('Ghar');
  tok := public.create_invite(fam, 'member');
  perform test.login(awais);
  perform public.accept_invite(tok);

  -- Awais writes house money out and in, and one person entry.
  insert into public.kharcha(space_id, direction, amount_paisa, item, created_by)
    values (fam, 'out', 50000, 'Tap fix', awais) returning id into k;
  insert into public.kharcha(space_id, direction, amount_paisa, item, created_by)
    values (fam, 'in', 20000, 'Salary', awais);
  select id into bk from public.books where space_id = fam and is_default;
  insert into public.parties(space_id, name, created_by) values (fam, 'Bhaijaan', awais) returning id into p;
  insert into public.entries(space_id, book_id, party_id, direction, amount_paisa, created_by)
    values (fam, bk, p, 'gave', 10000, awais);

  perform test.login(ali);
  select entries_count, gave_paisa, got_paisa into n, gave, got
    from public.space_member_stats where space_id = fam and user_id = awais;
  perform test.check(n = 3, 'house rows and person entries both count');
  perform test.check(gave = 60000, 'house money out adds to gave');
  perform test.check(got = 20000, 'house money in adds to got');
  select entries_count into n from public.space_member_stats where space_id = fam and user_id = ali;
  perform test.check(n = 0, 'a member who wrote nothing has 0');

  -- A removed house row stops counting.
  perform test.login(awais);
  update public.kharcha set voided_at = now(), voided_by = awais where id = k;
  select entries_count, gave_paisa into n, gave
    from public.space_member_stats where space_id = fam and user_id = awais;
  perform test.check(n = 2 and gave = 10000, 'a removed house row stops counting');

  -- A stranger sees no rows of this book.
  perform test.login(omar);
  select count(*) into n from public.space_member_stats where space_id = fam;
  perform test.check(n = 0, 'a stranger sees nothing');
end $$;

do $$
declare n int;
begin
  select count(*) into n from test.failures;
  if n > 0 then raise exception '% test(s) failed', n; end if;
  raise notice 'All member stats tests passed';
end $$;
rollback;
