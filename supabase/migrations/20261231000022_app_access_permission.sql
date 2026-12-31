-- The right behind the App access page has the page's name on the Roles
-- screens too (it was Staff). Its key stays venue.staff.
update public.permissions set name = 'App access' where key = 'venue.staff' and name is distinct from 'App access';
