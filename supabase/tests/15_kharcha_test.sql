-- Kharcha book: budget per month, house spending, roles, family groups only.
begin;
create schema if not exists test;
create table if not exists test.failures(label text);
\i supabase/tests/helpers.sql
grant usage on schema test to authenticated;
grant all on all tables in schema test to authenticated;
grant execute on all functions in schema test to authenticated;

do $$
declare
  ali uuid; awais uuid; sara uuid; omar uuid; fam uuid; shop uuid; k1 uuid; k2 uuid; tok text;
  n int; amt bigint;
begin
  ali := test.new_user('ali@k.com', 'Ali'); awais := test.new_user('awais@k.com', 'Awais');
  sara := test.new_user('sara@k.com', 'Sara'); omar := test.new_user('omar@k.com', 'Omar');
  perform test.login(ali);
  fam := public.create_space('Ghar');
  shop := public.create_space('Shop', true);
  tok := public.create_invite(fam, 'member'); perform test.login(awais); perform public.accept_invite(tok);
  perform test.login(ali);
  tok := public.create_invite(fam, 'viewer'); perform test.login(sara); perform public.accept_invite(tok);

  -- Budget: owner sets it, history picks the right month.
  perform test.login(ali);
  perform test.check(public.budget_for(fam, '2026-11-15') is null, 'no budget before it is set');
  perform public.set_budget(fam, 10000000, '2026-11-20');
  perform public.set_budget(fam, 12000000, '2027-01-05');
  perform test.check(public.budget_for(fam, '2026-11-30') = 10000000, 'the month it was set');
  perform test.check(public.budget_for(fam, '2026-12-10') = 10000000, 'a later month uses the last budget');
  perform test.check(public.budget_for(fam, '2027-02-01') = 12000000, 'a change applies from its month');
  perform test.check(public.budget_for(fam, '2026-10-01') is null, 'earlier months stay without a budget');
  perform public.set_budget(fam, 11000000, '2026-11-01');
  perform test.check(public.budget_for(fam, '2026-11-01') = 11000000, 'setting the same month again replaces it');
  perform test.check(test.fails(format('select public.set_budget(%L, -5)', fam)), 'no budget below zero');
  perform test.check(test.fails(format('select public.set_budget(%L, 100)', shop)), 'a business group has no budget');
  perform test.check(test.fails(format('insert into public.budgets(space_id, month, amount_paisa, set_by) values (%L, ''2026-12-01'', 1, %L)', fam, ali)),
    'budgets change only through set_budget');

  perform test.login(awais);
  perform test.check(test.fails(format('select public.set_budget(%L, 100)', fam)), 'a member cannot set the budget');
  perform test.check(public.budget_for(fam, '2026-12-01') = 11000000, 'a member can read the budget');

  -- Kharcha: member adds, viewer and stranger cannot.
  insert into public.kharcha(space_id, amount_paisa, entry_date, item, kind, created_by)
    values (fam, 250000, '2026-12-02', 'Atta 20 kg', 'grocery', awais) returning id into k1;
  insert into public.kharcha(space_id, direction, amount_paisa, entry_date, item, created_by)
    values (fam, 'in', 500000, '2026-12-03', 'From Ammi', awais) returning id into k2;
  perform test.check(k1 is not null and k2 is not null, 'a member adds kharcha');
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 1, ''x'', %L)', fam, ali)),
    'cannot add as someone else');
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by, voided_at) values (%L, 1, ''x'', %L, now())', fam, awais)),
    'cannot add a deleted row');
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 0, ''x'', %L)', fam, awais)),
    'amount must be above zero');
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 1, ''  '', %L)', fam, awais)),
    'item is needed');

  perform test.login(sara);
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 1, ''x'', %L)', fam, sara)),
    'a viewer cannot add');
  select count(*) into n from public.kharcha where space_id = fam;
  perform test.check(n = 2, 'a viewer sees the book');

  perform test.login(omar);
  select count(*) into n from public.kharcha where space_id = fam;
  perform test.check(n = 0, 'a stranger sees nothing');
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 1, ''x'', %L)', fam, omar)),
    'a stranger cannot add');

  perform test.login(ali);
  perform test.check(test.fails(format('insert into public.kharcha(space_id, amount_paisa, item, created_by) values (%L, 1, ''x'', %L)', shop, ali)),
    'a business group has no kharcha book');

  -- Edit and delete: creator or manager only; deleted stays deleted.
  perform test.login(sara);
  update public.kharcha set amount_paisa = 1 where id = k1;
  select amount_paisa into amt from public.kharcha where id = k1;
  perform test.check(amt = 250000, 'a viewer cannot edit');
  perform test.login(awais);
  update public.kharcha set amount_paisa = 260000, item = 'Atta 20 kg (Chakki)' where id = k1;
  select amount_paisa into amt from public.kharcha where id = k1;
  perform test.check(amt = 260000, 'the creator edits');
  perform test.check(test.fails(format('update public.kharcha set created_by = %L where id = %L', ali, k1)), 'the author cannot change');
  perform test.login(ali);
  update public.kharcha set voided_at = now() where id = k2;
  select count(*) into n from public.kharcha where id = k2 and voided_by = ali;
  perform test.check(n = 1, 'the owner deletes and is recorded');
  perform test.check(test.fails(format('update public.kharcha set voided_at = null where id = %L', k2)), 'a deleted row stays deleted');
  perform test.check(test.fails(format('delete from public.kharcha where id = %L', k1)), 'nothing is erased');

  select coalesce(sum(amount_paisa), 0) into amt from public.kharcha
    where space_id = fam and voided_at is null and entry_date >= '2026-12-01' and entry_date < '2027-01-01' and direction = 'out';
  perform test.check(amt = 260000, 'month spending ignores deleted rows');

  -- A deleted group hides the book.
  perform public.delete_space(fam);
  select count(*) into n from public.kharcha where space_id = fam;
  perform test.check(n = 0, 'a deleted group hides the book');
  perform test.check(public.budget_for(fam, '2026-12-01') is null, 'a deleted group hides the budget');
end $$;

do $$
declare n int;
begin
  select count(*) into n from test.failures;
  if n > 0 then raise exception '% test(s) failed', n; end if;
  raise notice 'All kharcha tests passed';
end $$;
rollback;
