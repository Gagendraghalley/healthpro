-- Removes the three "(Test)" sample Health Pro reviews of migration
-- 20261202000002 (the only reviews with no member behind them). Run it by
-- hand in the Supabase SQL editor once the demo is over; members' own
-- reviews stay.
delete from public.app_reviews where user_id is null;
