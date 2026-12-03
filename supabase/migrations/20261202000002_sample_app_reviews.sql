-- Three sample Health Pro reviews, shown, so the Welcome page's quote card
-- can be seen before members have written any (the user's call, for a
-- demo). Like the test places of 20261128000002, each is marked "(Test)"
-- where visitors see it, and no member is behind it (user_id null). Remove
-- them by hand with supabase/remove_sample_reviews.sql. Safe to re-run:
-- each is added once.

insert into public.app_reviews (id, user_id, short_name, rating, comment, status) values
  ('5a3b1e00-0000-4000-8000-000000000001', null, 'Dechen W. (Test)', 5,
   'Health Pro has made it so easy to find nearby fitness and wellness services. Highly recommended!', 'shown'),
  ('5a3b1e00-0000-4000-8000-000000000002', null, 'Karma T. (Test)', 5,
   'One QR code works at every place I go to, and I can always see how many days are left on my package.', 'shown'),
  ('5a3b1e00-0000-4000-8000-000000000003', null, 'Sonam P. (Test)', 4,
   'I found a yoga class near me in minutes and asked to join right from the app.', 'shown')
on conflict (id) do nothing;
