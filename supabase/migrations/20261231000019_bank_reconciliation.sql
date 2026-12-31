-- Bank reconciliation (Office → Finance → Reconciliation): the bank's own
-- statement beside each account's bank book, a month at a time.
--
--  * office_bank_statement_lines: what the bank says, from the Excel template
--    or typed. Money here is in CHHETRUM (Nu. 1 = 100): banks count them, the
--    books are whole Ngultrum. A pair less than Nu. 1 apart still matches; what
--    is left is the statement's "Rounding".
--  * office_bank_matches + office_bank_match_lines: which lines are the same
--    money. One to one, one to many (a day's takings paid in together), or a
--    line and its reversal. A match whose lines changed or went no longer
--    counts (office_bank_groups).
--  * office_bank_remarks: a note on a book line the bank hasn't shown.
--  * office_bank_reconciliations: a month's closing balance, and when it is
--    finished: its figures as they were, and the book's entries locked.
--  * office_bank_audit: who did what; only added to.
--
-- It moves no money itself: "Add to the book" is an ordinary bank entry
-- (office_save_bank_entry), so the accounts and Expenses follow by themselves.
-- All of it needs office.bank, and is reached only through these functions.

-- The first day reconciled. The bank had everything before it, unless noted.
alter table public.office_bank_accounts add column if not exists reconcile_from date;

create table if not exists public.office_bank_statement_lines (
  id              uuid primary key default gen_random_uuid(),
  seq             bigint generated always as identity, -- the bank's order within a day
  organisation_id uuid not null references public.organisations (id) on delete cascade,
  account_id      uuid not null references public.office_bank_accounts (id) on delete cascade,
  on_day          date not null,
  kind            text not null default 'other' check (kind in ('cash_deposit', 'cash_withdrawal', 'cheque_deposit', 'cheque_payment',
                    'transfer', 'online', 'mobile', 'charges', 'interest', 'loan', 'standing', 'direct_deposit', 'returned_cheque',
                    'reversal', 'other')),
  reference       text check (char_length(reference) <= 60),
  cheque_no       text check (char_length(cheque_no) <= 30),
  description     text check (char_length(description) <= 200),
  money_in        bigint not null default 0 check (money_in between 0 and 10000000000),  -- chhetrum
  money_out       bigint not null default 0 check (money_out between 0 and 10000000000), -- chhetrum
  balance         bigint, -- chhetrum, as the bank printed it
  note            text check (char_length(note) <= 200),
  created_by      uuid constraint office_bank_statement_lines_created_by_fkey references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  constraint office_bank_statement_lines_one_way check ((money_in > 0) <> (money_out > 0))
);
create index if not exists office_bank_statement_lines_account on public.office_bank_statement_lines (account_id, on_day, seq);

create table if not exists public.office_bank_matches (
  id         uuid primary key default gen_random_uuid(),
  account_id uuid not null references public.office_bank_accounts (id) on delete cascade,
  how        text not null check (how in ('auto', 'manual', 'added')),
  created_by uuid constraint office_bank_matches_created_by_fkey references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists office_bank_matches_account on public.office_bank_matches (account_id);

create table if not exists public.office_bank_match_lines (
  match_id          uuid not null references public.office_bank_matches (id) on delete cascade,
  statement_line_id uuid references public.office_bank_statement_lines (id) on delete cascade,
  book_source       text check (book_source in ('payment', 'expense', 'entry')),
  book_id           uuid,
  constraint office_bank_match_lines_one_side check ((statement_line_id is null) = (book_id is not null) and (book_id is null) = (book_source is null))
);
create index if not exists office_bank_match_lines_match on public.office_bank_match_lines (match_id);
-- A line is matched once.
create unique index if not exists office_bank_match_lines_statement on public.office_bank_match_lines (statement_line_id) where statement_line_id is not null;
create unique index if not exists office_bank_match_lines_book on public.office_bank_match_lines (book_source, book_id) where book_id is not null;

create table if not exists public.office_bank_remarks (
  account_id  uuid not null references public.office_bank_accounts (id) on delete cascade,
  book_source text not null check (book_source in ('payment', 'expense', 'entry')),
  book_id     uuid not null,
  note        text not null check (char_length(note) between 1 and 200),
  primary key (account_id, book_source, book_id)
);

create table if not exists public.office_bank_reconciliations (
  account_id        uuid not null references public.office_bank_accounts (id) on delete cascade,
  month             date not null check (extract(day from month) = 1),
  statement_balance bigint, -- chhetrum, at the end of the month
  finished_at       timestamptz,
  finished_by       uuid constraint office_bank_reconciliations_finished_by_fkey references public.profiles (id) on delete set null,
  figures           jsonb, -- office_bank_figures when it was finished
  primary key (account_id, month)
);

create table if not exists public.office_bank_audit (
  id         bigint generated always as identity primary key,
  account_id uuid not null references public.office_bank_accounts (id) on delete cascade,
  month      date,
  action     text not null,
  details    text,
  by_id      uuid constraint office_bank_audit_by_fkey references public.profiles (id) on delete set null,
  at         timestamptz not null default now()
);
create index if not exists office_bank_audit_account on public.office_bank_audit (account_id, id);

alter table public.office_bank_statement_lines enable row level security;
alter table public.office_bank_matches         enable row level security;
alter table public.office_bank_match_lines     enable row level security;
alter table public.office_bank_remarks         enable row level security;
alter table public.office_bank_reconciliations enable row level security;
alter table public.office_bank_audit           enable row level security;
revoke all on public.office_bank_statement_lines, public.office_bank_matches, public.office_bank_match_lines, public.office_bank_remarks,
  public.office_bank_reconciliations, public.office_bank_audit from anon, authenticated;

-- ---------------------------------------------------------------------
-- 1. Working it out (inside only)
-- ---------------------------------------------------------------------

-- The account, for someone who keeps the bank book. [change]: held until the
-- end, so two people don't match the same line.
create or replace function public.office_bank_mine(account uuid, change boolean default true)
returns public.office_bank_accounts
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acc public.office_bank_accounts;
begin
  if change then
    select * into v_acc from public.office_bank_accounts a where a.id = account for update;
  else
    select * into v_acc from public.office_bank_accounts a where a.id = account;
  end if;
  if v_acc.id is null or not public.office_can(v_acc.organisation_id, 'office.bank') then
    raise exception 'This bank account isn''t there any more.';
  end if;
  return v_acc;
end;
$$;

create or replace function public.office_month_end(month date)
returns date
language sql
immutable
set search_path = ''
as $$ select (date_trunc('month', month) + interval '1 month - 1 day')::date $$;

-- The last day of the last finished month: nothing up to it changes.
create or replace function public.office_bank_locked(account uuid)
returns date
language sql
stable
security definer
set search_path = ''
as $$
  select public.office_month_end(max(r.month)) from public.office_bank_reconciliations r where r.account_id = account and r.finished_at is not null;
$$;

create or replace function public.office_bank_check_open(account uuid, on_day date)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if on_day <= public.office_bank_locked(account) then
    raise exception '% is reconciled and finished for this account. Reopen it in Reconciliation first.', to_char(on_day, 'FMMonth YYYY');
  end if;
end;
$$;

create or replace function public.office_bank_log(account uuid, month date, action text, details text)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.office_bank_audit (account_id, month, action, details, by_id)
  values (account, date_trunc('month', month)::date, action, left(details, 500), (select auth.uid()));
$$;

-- '1234.50' from chhetrum.
create or replace function public.office_nu(chhetrum bigint)
returns text
language sql
immutable
set search_path = ''
as $$ select 'Nu. ' || trim(to_char(chhetrum / 100.0, case when chhetrum % 100 = 0 then 'FM999,999,999,990' else 'FM999,999,999,990.00' end)) $$;

-- Each match: does it still hold (every line there, both sides the same to
-- less than Nu. 1), from which day it is whole, and what rounding it leaves.
create or replace function public.office_bank_groups(account uuid)
returns table (match_id uuid, valid boolean, done date, rounding bigint)
language sql
stable
security definer
set search_path = ''
as $$
  with book as (
    select l.source, l.id, l.on_day, (l.money_in - l.money_out) * 100 as net
    from public.office_bank_lines(account) l
    where l.on_day >= (select a.opening_on from public.office_bank_accounts a where a.id = account)
  ), g as (
    select m.id, count(ml.match_id) as lines, count(s.id) as said, count(b.id) as booked,
           max(coalesce(s.on_day, b.on_day)) as done, coalesce(sum(s.money_in - s.money_out), 0) - coalesce(sum(b.net), 0) as apart
    from public.office_bank_matches m
    left join public.office_bank_match_lines ml on ml.match_id = m.id
    left join public.office_bank_statement_lines s on s.id = ml.statement_line_id and s.account_id = account
    left join book b on b.source = ml.book_source and b.id = ml.book_id
    where m.account_id = account
    group by m.id
  )
  select g.id, g.lines >= 2 and g.lines = g.said + g.booked and abs(g.apart) < case when g.said > 0 and g.booked > 0 then 100 else 1 end,
         g.done, g.apart::bigint
  from g;
$$;

-- Every line up to [upto], and where it stands on that day: matched; open
-- (one side only; [later] when it was matched after that day); or before the
-- first day reconciled.
create or replace function public.office_bank_standing(account uuid, upto date)
returns table (side text, source text, id uuid, on_day date, net bigint, match_id uuid, state text, later boolean, note text)
language sql
stable
security definer
set search_path = ''
as $$
  with acc as (select a.opening_on, greatest(a.reconcile_from, a.opening_on) as start from public.office_bank_accounts a where a.id = account),
  g as (select * from public.office_bank_groups(account) x where x.valid),
  lines as (
    select 'bank' as side, null::text as source, s.id, s.on_day, s.money_in - s.money_out as net, s.note, ml.match_id
    from public.office_bank_statement_lines s
    left join public.office_bank_match_lines ml on ml.statement_line_id = s.id
    where s.account_id = account and s.on_day <= upto
    union all
    select 'book', l.source, l.id, l.on_day, (l.money_in - l.money_out) * 100, r.note, ml.match_id
    from public.office_bank_lines(account) l
    left join public.office_bank_match_lines ml on ml.book_source = l.source and ml.book_id = l.id
    left join public.office_bank_remarks r on r.account_id = account and r.book_source = l.source and r.book_id = l.id
    where l.on_day <= upto and l.on_day >= (select acc.opening_on from acc)
  )
  select l.side, l.source, l.id, l.on_day, l.net, case when g.done <= upto then g.match_id end,
         case when g.done <= upto then 'matched'
              when g.match_id is null and l.note is null and l.side = 'book' and l.on_day < acc.start then 'before'
              else 'open' end,
         coalesce(g.done > upto, false), l.note
  from lines l cross join acc left join g on g.match_id = l.match_id;
$$;

-- The reconciliation statement's figures at the end of [month], in chhetrum.
--   adjusted bank = statement + in the book only (in - out)
--   adjusted book = book + on the statement only (in - out)
-- What is left between them, less the rounding, is unexplained.
create or replace function public.office_bank_figures(account uuid, month date)
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  with s as (select * from public.office_bank_standing(account, public.office_month_end(month))),
  f as (
    select (select r.statement_balance from public.office_bank_reconciliations r where r.account_id = account and r.month = date_trunc('month', office_bank_figures.month)::date) as statement,
           (select a.opening_balance * 100 from public.office_bank_accounts a where a.id = account) + coalesce(sum(s.net) filter (where s.side = 'book'), 0) as book,
           coalesce(sum(s.net) filter (where s.state = 'open' and s.side = 'book' and s.net > 0), 0) as book_in,
           coalesce(-sum(s.net) filter (where s.state = 'open' and s.side = 'book' and s.net < 0), 0) as book_out,
           coalesce(sum(s.net) filter (where s.state = 'open' and s.side = 'bank' and s.net > 0), 0) as bank_in,
           coalesce(-sum(s.net) filter (where s.state = 'open' and s.side = 'bank' and s.net < 0), 0) as bank_out,
           coalesce((select sum(g.rounding) from public.office_bank_groups(account) g where g.valid and g.done <= public.office_month_end(month)), 0) as rounding,
           count(*) filter (where s.state = 'open' and s.side = 'book') as book_open,
           count(*) filter (where s.state = 'open' and s.side = 'bank') as bank_open
    from s
  )
  select jsonb_build_object('statement', f.statement, 'book', f.book, 'book_in', f.book_in, 'book_out', f.book_out, 'bank_in', f.bank_in,
                            'bank_out', f.bank_out, 'rounding', f.rounding, 'book_open', f.book_open, 'bank_open', f.bank_open,
                            'unexplained', (f.statement + f.book_in - f.book_out) - (f.book + f.bank_in - f.bank_out) - f.rounding)
  from f;
$$;

-- ---------------------------------------------------------------------
-- 2. Reading
-- ---------------------------------------------------------------------

-- A month of one account: its figures, every line of the month and every
-- one still open from before, and the matches. Book lines from the three
-- months before the start come too (state 'before'), to match or note.
create or replace function public.office_bank_reconciliation(account_id uuid, month date)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_month date := date_trunc('month', office_bank_reconciliation.month)::date;
  v_end date := public.office_month_end(office_bank_reconciliation.month);
  v_rec public.office_bank_reconciliations;
  v_figures jsonb;
begin
  v_acc := public.office_bank_mine(office_bank_reconciliation.account_id, false);
  if v_month is null then
    raise exception 'Choose the month.';
  end if;
  select * into v_rec from public.office_bank_reconciliations r where r.account_id = v_acc.id and r.month = v_month;
  v_figures := public.office_bank_figures(v_acc.id, v_month);
  return (
    with st as (select * from public.office_bank_standing(v_acc.id, v_end)),
    want as (
      select * from st
      where st.state = 'open' or (st.state = 'before' and st.on_day >= v_acc.reconcile_from - 92)
         or (st.state = 'matched' and st.match_id in (select x.match_id from st x where x.state = 'matched' group by x.match_id having max(x.on_day) >= v_month))
         or st.on_day >= v_month
    )
    select jsonb_build_object(
      'start', v_acc.reconcile_from,
      'locked', public.office_bank_locked(v_acc.id),
      'figures', v_figures,
      'finished_at', v_rec.finished_at,
      'finished_by', (select p.full_name from public.profiles p where p.id = v_rec.finished_by),
      'changed', v_rec.finished_at is not null and v_rec.figures is distinct from v_figures,
      'finished_figures', v_rec.figures,
      'last_balance', (select s.balance from public.office_bank_statement_lines s
                       where s.account_id = v_acc.id and s.on_day between v_month and v_end order by s.on_day desc, s.seq desc limit 1),
      'statement', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'on_day', s.on_day, 'kind', s.kind, 'reference', s.reference,
                                       'cheque_no', s.cheque_no, 'description', s.description, 'money_in', s.money_in, 'money_out', s.money_out,
                                       'balance', s.balance, 'note', s.note, 'match_id', w.match_id, 'later', w.later) order by s.on_day, s.seq)
                             from want w join public.office_bank_statement_lines s on s.id = w.id where w.side = 'bank'), '[]'),
      'book', coalesce((select jsonb_agg(to_jsonb(l) || jsonb_build_object('match_id', w.match_id, 'later', w.later, 'note', w.note, 'before', w.state = 'before',
                                           'against', b.against, 'cash_branch_id', b.cash_venue_id,
                                           'expense_category', (select e.category from public.gym_expenses e where l.source = 'entry' and e.source = 'bank' and e.source_id = l.id limit 1))
                                         order by l.on_day, l.at, l.id)
                        from want w join public.office_bank_lines(v_acc.id) l on l.source = w.source and l.id = w.id
                        left join public.office_bank_entries b on l.source = 'entry' and b.id = l.id where w.side = 'book'), '[]'),
      'matches', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'how', m.how, 'at', m.created_at, 'done', g.done, 'rounding', g.rounding,
                                              'by', (select p.full_name from public.profiles p where p.id = m.created_by)) order by g.done, m.created_at)
                           from public.office_bank_groups(v_acc.id) g join public.office_bank_matches m on m.id = g.match_id
                           where g.valid and g.done between v_month and v_end), '[]')));
end;
$$;

-- Every month from the first to this one, each with its figures (the ones it
-- was finished with, once finished).
create or replace function public.office_bank_months(account_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
begin
  v_acc := public.office_bank_mine(office_bank_months.account_id, false);
  return coalesce((
    select jsonb_agg(jsonb_build_object('month', m::date, 'figures', coalesce(r.figures, public.office_bank_figures(v_acc.id, m::date)),
                                        'finished_at', r.finished_at, 'finished_by', (select p.full_name from public.profiles p where p.id = r.finished_by)) order by m)
    from generate_series(date_trunc('month', v_acc.reconcile_from), date_trunc('month', public.bhutan_today()), interval '1 month') m
    left join public.office_bank_reconciliations r on r.account_id = v_acc.id and r.month = m::date), '[]');
end;
$$;

-- Who did what, newest first.
create or replace function public.office_bank_audit_log(account_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
begin
  v_acc := public.office_bank_mine(office_bank_audit_log.account_id, false);
  return coalesce((
    select jsonb_agg(jsonb_build_object('at', x.at, 'month', x.month, 'action', x.action, 'details', x.details, 'by', p.full_name) order by x.id desc)
    from (select * from public.office_bank_audit a where a.account_id = v_acc.id order by a.id desc limit 5000) x
    left join public.profiles p on p.id = x.by_id), '[]');
end;
$$;

-- ---------------------------------------------------------------------
-- 3. The statement
-- ---------------------------------------------------------------------

-- The month to reconcile from. Moves until a month is finished, never past a
-- line already on the statement.
create or replace function public.office_bank_start(account_id uuid, month date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_month date := date_trunc('month', office_bank_start.month)::date;
begin
  v_acc := public.office_bank_mine(office_bank_start.account_id);
  if v_month is null or v_month < date_trunc('month', v_acc.opening_on) or v_month > public.bhutan_today() then
    raise exception 'Choose a month from % to this one.', to_char(v_acc.opening_on, 'FMMonth YYYY');
  end if;
  if public.office_bank_locked(v_acc.id) is not null then
    raise exception 'A month is already finished, so the first one stays.';
  end if;
  if exists (select 1 from public.office_bank_statement_lines s where s.account_id = v_acc.id and s.on_day < v_month) then
    raise exception 'The statement already has lines before %.', to_char(v_month, 'FMMonth YYYY');
  end if;
  update public.office_bank_accounts a set reconcile_from = v_month where a.id = v_acc.id;
  perform public.office_bank_log(v_acc.id, v_month, 'started', 'Reconciled from ' || to_char(v_month, 'FMMonth YYYY'));
end;
$$;

create or replace function public.office_bank_check_day(acc public.office_bank_accounts, on_day date)
returns void
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if acc.reconcile_from is null then
    raise exception 'Choose the first month to reconcile first.';
  end if;
  if on_day is null or on_day < greatest(acc.reconcile_from, acc.opening_on) or on_day > public.bhutan_today() then
    raise exception 'Choose a day from % to today.', to_char(greatest(acc.reconcile_from, acc.opening_on), 'FMDD Mon YYYY');
  end if;
  perform public.office_bank_check_open(acc.id, on_day);
end;
$$;

-- The bank's lines, in its order; all of them or none. One already there (the
-- same day, money, numbers, particulars and balance) isn't added again, so
-- statements may overlap.
create or replace function public.office_bank_import(account_id uuid, lines jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_lines jsonb := office_bank_import.lines;
  v_line jsonb;
  v_added int;
begin
  v_acc := public.office_bank_mine(office_bank_import.account_id);
  if jsonb_typeof(v_lines) is distinct from 'array' or jsonb_array_length(v_lines) not between 1 and 500 then
    raise exception 'Import 1 to 500 lines at a time.';
  end if;
  for v_line in select x from jsonb_array_elements(v_lines) x loop
    begin
      perform public.office_bank_check_day(v_acc, nullif(v_line ->> 'on_day', '')::date);
      if (coalesce((v_line ->> 'money_in')::bigint, 0) > 0) = (coalesce((v_line ->> 'money_out')::bigint, 0) > 0) then
        raise exception 'Give the money in or the money out, not both.';
      end if;
    exception when raise_exception then
      raise exception 'Row %: %', coalesce(v_line ->> 'row', '?'), sqlerrm;
    end;
  end loop;
  with incoming as (
    select x.*, row_number() over (partition by x.on_day, x.money_in, x.money_out, x.reference, x.cheque_no, lower(x.description), x.balance order by x.ord) as nth
    from (
      select o.ord, (o.l ->> 'on_day')::date as on_day, coalesce(nullif(o.l ->> 'kind', ''), 'other') as kind,
             nullif(trim(o.l ->> 'reference'), '') as reference, nullif(trim(o.l ->> 'cheque_no'), '') as cheque_no,
             nullif(trim(o.l ->> 'description'), '') as description, coalesce((o.l ->> 'money_in')::bigint, 0) as money_in,
             coalesce((o.l ->> 'money_out')::bigint, 0) as money_out, (o.l ->> 'balance')::bigint as balance
      from jsonb_array_elements(v_lines) with ordinality o (l, ord)) x
  )
  insert into public.office_bank_statement_lines (organisation_id, account_id, on_day, kind, reference, cheque_no, description, money_in, money_out, balance, created_by)
  select v_acc.organisation_id, v_acc.id, i.on_day, i.kind, i.reference, i.cheque_no, i.description, i.money_in, i.money_out, i.balance, (select auth.uid())
  from incoming i
  where i.nth > (select count(*) from public.office_bank_statement_lines s
                 where s.account_id = v_acc.id and s.on_day = i.on_day and s.money_in = i.money_in and s.money_out = i.money_out
                   and s.reference is not distinct from i.reference and s.cheque_no is not distinct from i.cheque_no
                   and lower(s.description) is not distinct from lower(i.description) and s.balance is not distinct from i.balance)
  order by i.ord;
  get diagnostics v_added = row_count;
  perform public.office_bank_log(v_acc.id, (select max((x ->> 'on_day')::date) from jsonb_array_elements(v_lines) x), 'imported',
    v_added || ' statement lines added, ' || (jsonb_array_length(v_lines) - v_added) || ' already there');
  return jsonb_build_object('added', v_added, 'skipped', jsonb_array_length(v_lines) - v_added);
end;
$$;

-- One line typed in, or put right. Changing the money of a matched line
-- undoes its match.
create or replace function public.office_bank_save_line(account_id uuid, line_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  d jsonb := coalesce(office_bank_save_line.details, '{}');
  v_acc public.office_bank_accounts;
  v_old public.office_bank_statement_lines;
  v_on date := nullif(d ->> 'on_day', '')::date;
  v_in bigint := coalesce((d ->> 'money_in')::bigint, 0);
  v_out bigint := coalesce((d ->> 'money_out')::bigint, 0);
  v_id uuid := office_bank_save_line.line_id;
begin
  v_acc := public.office_bank_mine(office_bank_save_line.account_id);
  if v_id is not null then
    select * into v_old from public.office_bank_statement_lines s where s.id = v_id and s.account_id = v_acc.id;
    if v_old.id is null then
      raise exception 'This line isn''t there any more.';
    end if;
    perform public.office_bank_check_open(v_acc.id, v_old.on_day);
  end if;
  perform public.office_bank_check_day(v_acc, v_on);
  if (v_in > 0) = (v_out > 0) then
    raise exception 'Give the money in or the money out, not both.';
  end if;
  if v_id is null then
    insert into public.office_bank_statement_lines (organisation_id, account_id, on_day, money_in, money_out, created_by)
    values (v_acc.organisation_id, v_acc.id, v_on, v_in, v_out, (select auth.uid())) returning id into v_id;
  end if;
  update public.office_bank_statement_lines s
     set on_day = v_on, money_in = v_in, money_out = v_out, kind = coalesce(nullif(d ->> 'kind', ''), 'other'),
         reference = nullif(trim(d ->> 'reference'), ''), cheque_no = nullif(trim(d ->> 'cheque_no'), ''), description = nullif(trim(d ->> 'description'), '')
   where s.id = v_id;
  perform public.office_bank_log(v_acc.id, v_on, case when v_old.id is null then 'line added' else 'line changed' end,
    case when v_old.id is not null then to_char(v_old.on_day, 'FMDD Mon YYYY') || ' ' || public.office_nu(v_old.money_in - v_old.money_out) || ' → ' else '' end
      || to_char(v_on, 'FMDD Mon YYYY') || ' ' || public.office_nu(v_in - v_out) || coalesce(' · ' || nullif(trim(d ->> 'description'), ''), ''));
  return v_id;
end;
$$;

create or replace function public.office_bank_delete_line(line_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_line public.office_bank_statement_lines;
begin
  select * into v_line from public.office_bank_statement_lines s where s.id = office_bank_delete_line.line_id;
  if v_line.id is null then
    raise exception 'This line isn''t there any more.';
  end if;
  perform public.office_bank_mine(v_line.account_id);
  perform public.office_bank_check_open(v_line.account_id, v_line.on_day);
  delete from public.office_bank_statement_lines s where s.id = v_line.id;
  perform public.office_bank_log(v_line.account_id, v_line.on_day, 'line removed',
    to_char(v_line.on_day, 'FMDD Mon YYYY') || ' ' || public.office_nu(v_line.money_in - v_line.money_out) || coalesce(' · ' || v_line.description, ''));
end;
$$;

-- What the statement ends the month with, in chhetrum.
create or replace function public.office_bank_set_balance(account_id uuid, month date, balance bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_month date := date_trunc('month', office_bank_set_balance.month)::date;
begin
  v_acc := public.office_bank_mine(office_bank_set_balance.account_id);
  if v_acc.reconcile_from is null or v_month is null or v_month < v_acc.reconcile_from or v_month > public.bhutan_today() then
    raise exception 'Choose a month from the first one reconciled to this one.';
  end if;
  if office_bank_set_balance.balance is null or abs(office_bank_set_balance.balance) > 1000000000000 then
    raise exception 'Give the balance the statement ends with.';
  end if;
  perform public.office_bank_check_open(v_acc.id, v_month);
  insert into public.office_bank_reconciliations (account_id, month, statement_balance) values (v_acc.id, v_month, office_bank_set_balance.balance)
  on conflict (account_id, month) do update set statement_balance = excluded.statement_balance;
  perform public.office_bank_log(v_acc.id, v_month, 'balance', 'Statement balance ' || public.office_nu(office_bank_set_balance.balance));
end;
$$;

-- ---------------------------------------------------------------------
-- 4. Matching
-- ---------------------------------------------------------------------

-- [groups]: [{"statement": [ids], "book": [{"source", "id"}]}]. Each group's
-- two sides must be the same money, to less than Nu. 1; one side alone must
-- cancel out (a payment and its reversal). [how]: auto or manual.
create or replace function public.office_bank_match(account_id uuid, groups jsonb, how text)
returns int
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_groups jsonb := office_bank_match.groups;
  v_group jsonb;
  v_id uuid;
  v_g record;
  v_new uuid[] := '{}';
begin
  v_acc := public.office_bank_mine(office_bank_match.account_id);
  if office_bank_match.how is null or office_bank_match.how not in ('auto', 'manual') or jsonb_typeof(v_groups) is distinct from 'array'
     or jsonb_array_length(v_groups) not between 1 and 2000 then
    raise exception 'Choose the lines to match.';
  end if;
  -- Matches that no longer hold (a payment voided, an entry changed) let go of their lines.
  delete from public.office_bank_matches m using public.office_bank_groups(v_acc.id) g where g.match_id = m.id and not g.valid;
  for v_group in select x from jsonb_array_elements(v_groups) x loop
    insert into public.office_bank_matches (account_id, how, created_by) values (v_acc.id, office_bank_match.how, (select auth.uid())) returning id into v_id;
    v_new := v_new || v_id;
    begin
      insert into public.office_bank_match_lines (match_id, statement_line_id)
      select v_id, x::uuid from jsonb_array_elements_text(coalesce(v_group -> 'statement', '[]')) x;
      insert into public.office_bank_match_lines (match_id, book_source, book_id)
      select v_id, x ->> 'source', (x ->> 'id')::uuid from jsonb_array_elements(coalesce(v_group -> 'book', '[]')) x;
    exception when unique_violation then
      raise exception 'One of these lines is already matched. Refresh and try again.';
    when foreign_key_violation then
      raise exception 'One of these lines isn''t there any more. Refresh and try again.';
    end;
  end loop;
  for v_g in select * from public.office_bank_groups(v_acc.id) g where g.match_id = any (v_new) loop
    if not v_g.valid then
      raise exception 'These lines aren''t the same money: they are % apart.', public.office_nu(abs(coalesce(v_g.rounding, 0)));
    end if;
    perform public.office_bank_check_open(v_acc.id, v_g.done);
  end loop;
  -- One from before the start was taken as already at the bank when the first month was finished.
  if public.office_bank_locked(v_acc.id) is not null and exists (
       select 1 from public.office_bank_match_lines ml join public.office_bank_lines(v_acc.id) l on l.source = ml.book_source and l.id = ml.book_id
       where ml.match_id = any (v_new) and l.on_day < v_acc.reconcile_from
         and not exists (select 1 from public.office_bank_remarks r where r.account_id = v_acc.id and r.book_source = l.source and r.book_id = l.id)) then
    raise exception 'A line from before the first month can''t be matched once a month is finished. Reopen the finished months first.';
  end if;
  perform public.office_bank_log(v_acc.id, (select max(g.done) from public.office_bank_groups(v_acc.id) g where g.match_id = any (v_new)),
    case when office_bank_match.how = 'auto' then 'matched automatically' else 'matched by hand' end,
    case when cardinality(v_new) > 1 then cardinality(v_new) || ' matches'
         else (select string_agg(public.office_nu(s.money_in - s.money_out) || ' on ' || to_char(s.on_day, 'FMDD Mon YYYY'), ', ')
               from public.office_bank_match_lines ml join public.office_bank_statement_lines s on s.id = ml.statement_line_id where ml.match_id = v_new[1]) end);
  return cardinality(v_new);
end;
$$;

create or replace function public.office_bank_unmatch(match_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_match public.office_bank_matches;
  v_done date;
  v_what text;
begin
  select * into v_match from public.office_bank_matches m where m.id = office_bank_unmatch.match_id;
  if v_match.id is null then
    raise exception 'This match isn''t there any more.';
  end if;
  perform public.office_bank_mine(v_match.account_id);
  select g.done into v_done from public.office_bank_groups(v_match.account_id) g where g.match_id = v_match.id;
  perform public.office_bank_check_open(v_match.account_id, v_done);
  select string_agg(public.office_nu(s.money_in - s.money_out) || ' on ' || to_char(s.on_day, 'FMDD Mon YYYY'), ', ') into v_what
  from public.office_bank_match_lines ml join public.office_bank_statement_lines s on s.id = ml.statement_line_id where ml.match_id = v_match.id;
  delete from public.office_bank_matches m where m.id = v_match.id;
  perform public.office_bank_log(v_match.account_id, v_done, 'match undone', v_what);
end;
$$;

-- A statement line the book doesn't have: an ordinary bank entry of the same
-- day and money ([details]: kind and the rest, as office_save_bank_entry
-- takes them), matched to it. The book is whole Ngultrum: rounded.
create or replace function public.office_bank_add_to_book(line_id uuid, details jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_line public.office_bank_statement_lines;
  v_entry uuid;
  v_match uuid;
begin
  select * into v_line from public.office_bank_statement_lines s where s.id = office_bank_add_to_book.line_id;
  if v_line.id is null then
    raise exception 'This line isn''t there any more.';
  end if;
  perform public.office_bank_mine(v_line.account_id);
  perform public.office_bank_check_open(v_line.account_id, v_line.on_day);
  delete from public.office_bank_matches m using public.office_bank_groups(v_line.account_id) g where g.match_id = m.id and not g.valid;
  if exists (select 1 from public.office_bank_match_lines ml where ml.statement_line_id = v_line.id) then
    raise exception 'This line is already matched.';
  end if;
  if (details ->> 'kind' in ('deposit', 'interest', 'money_in')) is distinct from (v_line.money_in > 0) then
    raise exception 'The statement has this as money %: choose what it was.', case when v_line.money_in > 0 then 'in' else 'out' end;
  end if;
  v_entry := public.office_save_bank_entry(v_line.account_id, null,
    jsonb_build_object('description', v_line.description, 'reference', coalesce(v_line.reference, v_line.cheque_no)) || details
      || jsonb_build_object('entry_on', v_line.on_day, 'amount', greatest(1, round((v_line.money_in + v_line.money_out) / 100.0))::int));
  insert into public.office_bank_matches (account_id, how, created_by) values (v_line.account_id, 'added', (select auth.uid())) returning id into v_match;
  insert into public.office_bank_match_lines (match_id, statement_line_id) values (v_match, v_line.id);
  insert into public.office_bank_match_lines (match_id, book_source, book_id) values (v_match, 'entry', v_entry);
  perform public.office_bank_log(v_line.account_id, v_line.on_day, 'added to the book',
    public.office_nu(v_line.money_in - v_line.money_out) || coalesce(' · ' || v_line.description, ''));
  return v_entry;
end;
$$;

-- Why a line is on one side only ('' takes the note away). [source] is empty
-- for a statement line. A noted book line from before the start counts as one
-- the bank hadn't shown.
create or replace function public.office_bank_note(account_id uuid, source text, line_id uuid, note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_note text := left(nullif(trim(office_bank_note.note), ''), 200);
  v_on date;
begin
  v_acc := public.office_bank_mine(office_bank_note.account_id);
  if office_bank_note.source is null then
    update public.office_bank_statement_lines s set note = v_note where s.id = office_bank_note.line_id and s.account_id = v_acc.id returning s.on_day into v_on;
  else
    select l.on_day into v_on from public.office_bank_lines(v_acc.id) l where l.source = office_bank_note.source and l.id = office_bank_note.line_id;
    if v_on < v_acc.reconcile_from and public.office_bank_locked(v_acc.id) is not null then
      raise exception 'A line from before the first month can''t change once a month is finished. Reopen the finished months first.';
    end if;
    if v_on is not null then
      delete from public.office_bank_remarks r where r.account_id = v_acc.id and r.book_source = office_bank_note.source and r.book_id = office_bank_note.line_id;
      if v_note is not null then
        insert into public.office_bank_remarks (account_id, book_source, book_id, note) values (v_acc.id, office_bank_note.source, office_bank_note.line_id, v_note);
      end if;
    end if;
  end if;
  if v_on is null then
    raise exception 'This line isn''t there any more.';
  end if;
  perform public.office_bank_log(v_acc.id, v_on, 'note', to_char(v_on, 'FMDD Mon YYYY') || ': ' || coalesce(v_note, 'note removed'));
end;
$$;

-- ---------------------------------------------------------------------
-- 5. Finishing a month
-- ---------------------------------------------------------------------

create or replace function public.office_bank_finish(account_id uuid, month date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_month date := date_trunc('month', office_bank_finish.month)::date;
  v_end date := public.office_month_end(office_bank_finish.month);
  v_locked date;
  v_figures jsonb;
  v_left int;
begin
  v_acc := public.office_bank_mine(office_bank_finish.account_id);
  if v_acc.reconcile_from is null or v_month is null or v_month < v_acc.reconcile_from then
    raise exception 'Choose a month from the first one reconciled.';
  end if;
  if v_end > public.bhutan_today() then
    raise exception '% isn''t over yet.', to_char(v_month, 'FMMonth YYYY');
  end if;
  v_locked := public.office_bank_locked(v_acc.id);
  if v_locked >= v_end then
    raise exception 'This month is already finished.';
  end if;
  if v_month > v_acc.reconcile_from and v_locked is distinct from v_month - 1 then
    raise exception 'Finish % first.', to_char(coalesce(v_locked + 1, v_acc.reconcile_from), 'FMMonth YYYY');
  end if;
  v_figures := public.office_bank_figures(v_acc.id, v_month);
  if v_figures ->> 'statement' is null then
    raise exception 'Give the balance the statement ends with first.';
  end if;
  if (v_figures ->> 'unexplained')::bigint <> 0 then
    raise exception '% is still unexplained.', public.office_nu(abs((v_figures ->> 'unexplained')::bigint));
  end if;
  select count(*) into v_left from public.office_bank_standing(v_acc.id, v_end) s where s.side = 'bank' and s.state = 'open' and s.note is null;
  if v_left > 0 then
    raise exception '% on the statement only: match each, add it to the book, or note why.', case when v_left = 1 then '1 line is' else v_left || ' lines are' end;
  end if;
  update public.office_bank_reconciliations r set finished_at = now(), finished_by = (select auth.uid()), figures = v_figures
   where r.account_id = v_acc.id and r.month = v_month;
  perform public.office_bank_log(v_acc.id, v_month, 'finished', 'Statement ' || public.office_nu((v_figures ->> 'statement')::bigint)
    || ', book ' || public.office_nu((v_figures ->> 'book')::bigint));
end;
$$;

-- Opens the last finished month again.
create or replace function public.office_bank_reopen(account_id uuid, month date)
returns void
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_acc public.office_bank_accounts;
  v_month date := date_trunc('month', office_bank_reopen.month)::date;
begin
  v_acc := public.office_bank_mine(office_bank_reopen.account_id);
  if public.office_bank_locked(v_acc.id) is distinct from public.office_month_end(v_month) then
    raise exception 'Only the last finished month can be reopened.';
  end if;
  update public.office_bank_reconciliations r set finished_at = null, finished_by = null, figures = null where r.account_id = v_acc.id and r.month = v_month;
  perform public.office_bank_log(v_acc.id, v_month, 'reopened', null);
end;
$$;

-- The book's own entries of a finished month stay as they are. (A payment or
-- expense changed elsewhere can't be stopped here: the month then says it
-- changed since.)
create or replace function public.office_bank_entries_locked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (old.account_id, old.entry_on, old.kind, old.amount) is not distinct from (new.account_id, new.entry_on, new.kind, new.amount) then
    return new;
  end if;
  -- The organisation or the account itself going takes everything with it.
  if tg_op <> 'INSERT' and exists (select 1 from public.organisations o where o.id = old.organisation_id)
     and exists (select 1 from public.office_bank_accounts a where a.id = old.account_id) then
    perform public.office_bank_check_open(old.account_id, old.entry_on);
  end if;
  if tg_op <> 'DELETE' then
    perform public.office_bank_check_open(new.account_id, new.entry_on);
    return new;
  end if;
  return old;
end;
$$;
drop trigger if exists office_bank_entries_locked on public.office_bank_entries;
create trigger office_bank_entries_locked before insert or update or delete on public.office_bank_entries
  for each row execute function public.office_bank_entries_locked();

-- As in 20261224000001, and an account with a statement stays.
create or replace function public.office_delete_bank_account(account_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acc public.office_bank_accounts;
begin
  select * into v_acc from public.office_bank_accounts a where a.id = office_delete_bank_account.account_id;
  if v_acc.id is null or not public.office_can(v_acc.organisation_id, 'office.bank') then
    raise exception 'This bank account isn''t there any more.';
  end if;
  if exists (select 1 from public.payments p where p.bank_account_id = v_acc.id)
     or exists (select 1 from public.gym_expenses e where e.bank_account_id = v_acc.id)
     or exists (select 1 from public.office_bank_statement_lines s where s.account_id = v_acc.id)
     or exists (select 1 from public.office_bank_entries x where x.account_id = v_acc.id) then
    raise exception 'Money has gone through this account, so it stays in the bank book. Turn it off instead.';
  end if;
  delete from public.office_bank_accounts a where a.id = v_acc.id;
end;
$$;

revoke all on function public.office_bank_mine(uuid, boolean), public.office_month_end(date), public.office_bank_locked(uuid),
  public.office_bank_check_open(uuid, date), public.office_bank_log(uuid, date, text, text), public.office_nu(bigint), public.office_bank_groups(uuid),
  public.office_bank_standing(uuid, date), public.office_bank_figures(uuid, date), public.office_bank_check_day(public.office_bank_accounts, date),
  public.office_bank_entries_locked() from public, anon, authenticated;
revoke all on function public.office_bank_reconciliation(uuid, date), public.office_bank_months(uuid), public.office_bank_audit_log(uuid),
  public.office_bank_start(uuid, date), public.office_bank_import(uuid, jsonb), public.office_bank_save_line(uuid, uuid, jsonb),
  public.office_bank_delete_line(uuid), public.office_bank_set_balance(uuid, date, bigint), public.office_bank_match(uuid, jsonb, text),
  public.office_bank_unmatch(uuid), public.office_bank_add_to_book(uuid, jsonb), public.office_bank_note(uuid, text, uuid, text),
  public.office_bank_finish(uuid, date), public.office_bank_reopen(uuid, date) from public, anon;
grant execute on function public.office_bank_reconciliation(uuid, date), public.office_bank_months(uuid), public.office_bank_audit_log(uuid),
  public.office_bank_start(uuid, date), public.office_bank_import(uuid, jsonb), public.office_bank_save_line(uuid, uuid, jsonb),
  public.office_bank_delete_line(uuid), public.office_bank_set_balance(uuid, date, bigint), public.office_bank_match(uuid, jsonb, text),
  public.office_bank_unmatch(uuid), public.office_bank_add_to_book(uuid, jsonb), public.office_bank_note(uuid, text, uuid, text),
  public.office_bank_finish(uuid, date), public.office_bank_reopen(uuid, date) to authenticated;
