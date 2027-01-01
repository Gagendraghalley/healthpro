-- The categories of a branch's items, as a master list: picked when an item is
-- added, and added, renamed and removed by Sales management in Items & stock.
-- Each branch has its own, as it has its own items. An item keeps its
-- category's name (the counter and the sales read it as before); a trigger
-- spells it as the master does, and adds one that isn't there yet (Excel).

create table if not exists public.sales_categories (
  id         uuid primary key default gen_random_uuid(),
  venue_id   uuid not null references public.venues (id) on delete cascade,
  name       text not null check (char_length(name) between 1 and 40),
  created_by uuid constraint sales_categories_created_by_fkey references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create unique index if not exists sales_categories_venue_name on public.sales_categories (venue_id, lower(name));

alter table public.sales_categories enable row level security;
revoke all on public.sales_categories from anon, authenticated;
grant select on public.sales_categories to authenticated;
drop policy if exists "sales_categories: who sells or manages" on public.sales_categories;
create policy "sales_categories: who sells or manages" on public.sales_categories for select to authenticated
  using (public.has_venue_permission(venue_id, 'sales.counter') or public.has_venue_permission(venue_id, 'sales.manage'));

-- What the items have now; the spelling most of them use.
insert into public.sales_categories (venue_id, name)
select distinct on (x.venue_id, lower(x.name)) x.venue_id, x.name
from (select i.venue_id, trim(i.category) as name, count(*) as n from public.sales_items i
      where nullif(trim(i.category), '') is not null group by 1, 2) x
order by x.venue_id, lower(x.name), x.n desc, x.name
on conflict do nothing;
update public.sales_items i set category = c.name from public.sales_categories c
where c.venue_id = i.venue_id and lower(c.name) = lower(trim(i.category)) and i.category <> c.name;

create or replace function public.sales_item_category()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := nullif(regexp_replace(trim(coalesce(new.category, '')), '\s+', ' ', 'g'), '');
begin
  if v_name is not null then
    insert into public.sales_categories (venue_id, name, created_by) values (new.venue_id, v_name, (select auth.uid())) on conflict do nothing;
    select c.name into v_name from public.sales_categories c where c.venue_id = new.venue_id and lower(c.name) = lower(v_name);
  end if;
  new.category := v_name;
  return new;
end;
$$;
drop trigger if exists sales_item_category on public.sales_items;
create trigger sales_item_category before insert or update of category on public.sales_items
  for each row execute function public.sales_item_category();

-- A new category (category_id null), or another name for one: its items follow.
create or replace function public.sales_save_category(venue_id uuid, category_id uuid, name text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
#variable_conflict use_column
declare
  v_venue uuid := sales_save_category.venue_id;
  v_id uuid := sales_save_category.category_id;
  v_name text := regexp_replace(trim(coalesce(sales_save_category.name, '')), '\s+', ' ', 'g');
  v_old text;
begin
  if not public.has_venue_permission(v_venue, 'sales.manage') then
    raise exception 'Only those with Sales management can change the categories.';
  end if;
  if char_length(v_name) not between 2 and 40 then
    raise exception 'Give the category a name (2 to 40 characters).';
  end if;
  if lower(v_name) = 'other' then
    raise exception 'Items with no category are under Other already.';
  end if;
  if exists (select 1 from public.sales_categories c where c.venue_id = v_venue and lower(c.name) = lower(v_name) and c.id is distinct from v_id) then
    raise exception 'There is already a category called %.', v_name;
  end if;
  if v_id is null then
    insert into public.sales_categories (venue_id, name, created_by) values (v_venue, v_name, (select auth.uid())) returning id into v_id;
    return v_id;
  end if;
  select c.name into v_old from public.sales_categories c where c.id = v_id and c.venue_id = v_venue for update;
  if v_old is null then
    raise exception 'This category isn''t there any more.';
  end if;
  update public.sales_categories c set name = v_name where c.id = v_id;
  update public.sales_items i set category = v_name, updated_by = (select auth.uid()) where i.venue_id = v_venue and lower(i.category) = lower(v_old);
  return v_id;
end;
$$;

-- Only an empty one goes: its items would lose their place without a word.
create or replace function public.sales_delete_category(category_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.sales_categories;
  v_items int;
begin
  select c.* into v from public.sales_categories c where c.id = sales_delete_category.category_id for update;
  if v.id is null or not public.has_venue_permission(v.venue_id, 'sales.manage') then
    raise exception 'This category isn''t there any more.';
  end if;
  select count(*) into v_items from public.sales_items i where i.venue_id = v.venue_id and lower(i.category) = lower(v.name);
  if v_items > 0 then
    raise exception '% has % item(s). Move them to another category first.', v.name, v_items;
  end if;
  delete from public.sales_categories c where c.id = v.id;
end;
$$;

revoke all on function public.sales_item_category() from public, anon, authenticated;
revoke all on function public.sales_save_category(uuid, uuid, text), public.sales_delete_category(uuid) from public, anon;
grant execute on function public.sales_save_category(uuid, uuid, text), public.sales_delete_category(uuid) to authenticated;
