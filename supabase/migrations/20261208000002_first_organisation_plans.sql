-- The first organisation plans (20261208000001), so the Welcome page's
-- section shows from the start: Starter (free while we launch), Growth
-- (Nu. 1,500 a month, was Nu. 2,000, first month free, Most popular, stands
-- out) and Multi-branch ("Ask us", Talk to us by email to
-- healthprobhutan@gmail.com). The team changes them in Admin ->
-- Organisation plans.
-- Added only while there are no plans at all, so plans the team already
-- has are kept. Safe to re-run.

insert into public.organisation_plans (id, name, tagline, icon, badge, price, compare_price, billing_period, price_note,
                                       features, excluded, button_label, button_link, featured, active, sort_order)
select v.id, v.name, v.tagline, v.icon, v.badge, v.price, v.compare_price, v.billing_period, v.price_note,
       v.features, v.excluded, v.button_label, v.button_link, v.featured, true, v.sort_order
from (values
  ('0a9e1a00-0000-4000-8000-000000000001'::uuid, 'Starter', 'For one small place', 'storefront', null::text,
   0::numeric, null::numeric, 'month', 'Free while we launch',
   array['Members and check-in', 'Packages and renewals'], array['Online payments'],
   null::text, null::text, false, 10),
  ('0a9e1a00-0000-4000-8000-000000000002'::uuid, 'Growth', 'Most places', 'rocket', 'Most popular',
   1500, 2000, 'month', 'First month free',
   array['Everything in Starter', 'Online payments by bank QR', 'Trainers and classes'], array[]::text[],
   null, null, true, 20),
  ('0a9e1a00-0000-4000-8000-000000000003'::uuid, 'Multi-branch', 'Several places', 'building', null,
   null, null, 'month', null,
   array['Every branch in one account', 'Reports across branches'], array[]::text[],
   'Talk to us', 'mailto:healthprobhutan@gmail.com', false, 30)
) as v(id, name, tagline, icon, badge, price, compare_price, billing_period, price_note,
       features, excluded, button_label, button_link, featured, sort_order)
where not exists (select 1 from public.organisation_plans)
on conflict (id) do nothing;
