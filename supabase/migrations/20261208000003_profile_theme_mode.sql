-- Each person's light or dark (the bar's switch, Account -> Appearance), kept
-- on their account beside their colours, so every device they sign in on
-- opens in it. 'light' or 'dark'; null before they've chosen (light). The
-- pages outside the app are light whatever this says (the app decides).
-- Safe to re-run.

alter table public.profiles add column if not exists theme_mode text;

alter table public.profiles drop constraint if exists profiles_theme_mode;
alter table public.profiles add constraint profiles_theme_mode check (theme_mode is null or theme_mode in ('light', 'dark'));

-- They change their own ("profiles: update own"); nothing else is opened up.
grant update (theme_mode) on public.profiles to authenticated;
