-- Roles & permissions says "organisation" and "branch", like the rest of the
-- app (it said "venue", and "the gym" for any kind of organisation). Only the
-- words people read: the keys stay as they are.
update public.permissions p set name = w.name, description = w.description
from (values
  ('venue.edit',           'Organisation details',   'Change details, photos and how to pay'),
  ('venues.verify',        'Verify organisations',   'See every organisation and its branches, and verify or send back new ones'),
  ('organisations.manage', 'Organisations',          'Make organisations and choose which branches belong to each'),
  ('gym.approve_joins',    'Approve join requests',
   'Add or decline requests to join when the organisation leaves them to those allowed (Membership settings)')
) w (key, name, description)
where p.key = w.key and (p.name, p.description) is distinct from (w.name, w.description);

-- A role's description the team has changed since is theirs: left alone.
update public.roles r set description = w.now
from (values
  ('owner',          'Owns the venue: can do everything there', 'Owns the organisation: can do everything there'),
  ('manager',        'Runs the venue: details, plans, prices and income', 'Runs the organisation: details, plans, prices and income'),
  ('platform_admin', 'Runs Health Pro day to day: users, roles, masters, venues and modules',
                     'Runs Health Pro day to day: users, roles, master data, organisations and modules')
) w (key, was, now)
where r.key = w.key and r.organisation_id is null and r.description = w.was;
