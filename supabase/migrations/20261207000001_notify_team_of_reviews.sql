-- The Health Pro team is told (bell and push) when a member's review of
-- Health Pro comes in: a new one, or a change to one they had already shown
-- or hidden. Not again while it still waits, so editing it over and over
-- sends one message. Everyone with 'reviews.manage' is told, super admins
-- included; never the member who wrote it. Safe to re-run.

-- Tells every active person whose platform role allows [perm] (and every
-- super admin); not the caller.
create or replace function public.notify_platform_permission(p_perm text, p_title text, p_body text default null,
                                                             p_link text default null)
returns void
language sql
security definer
set search_path = ''
as $$
  insert into public.notifications (user_id, title, body, link)
  select p.id, p_title, p_body, p_link
  from public.profiles p
  where p.is_active and p.id is distinct from (select auth.uid())
    and (p.role = 'admin' or exists (
      select 1
      from public.user_roles ur
      join public.roles r on r.id = ur.role_id and r.is_active and r.scope = 'platform'
      join public.role_permissions rp on rp.role_id = r.id and rp.permission_key = p_perm
      where ur.user_id = p.id
    ));
$$;

revoke all on function public.notify_platform_permission(text, text, text, text) from public, anon, authenticated;

-- As in 20261202000001, and now the team is told.
create or replace function public.save_app_review(stars int, words text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_words text := btrim(coalesce(words, ''));
  v_parts text[];
  v_name text;
  v_was text;
  v_id uuid;
begin
  if v_user is null or not public.can_review_app() then
    raise exception 'Only members (with a package at a place on Health Pro) can review Health Pro'
      using errcode = '42501';
  end if;
  if stars is null or stars not between 1 and 5 then
    raise exception 'Choose 1 to 5 stars' using errcode = '22023';
  end if;
  if char_length(v_words) not between 10 and 500 then
    raise exception 'Write 10 to 500 characters' using errcode = '22023';
  end if;

  select regexp_split_to_array(btrim(p.full_name), '\s+') into v_parts from public.profiles p where p.id = v_user;
  v_name := case
    when v_parts is null or coalesce(v_parts[1], '') = '' then 'Member'
    when cardinality(v_parts) = 1 then left(v_parts[1], 40)
    else left(v_parts[1], 40) || ' ' || upper(left(v_parts[cardinality(v_parts)], 1)) || '.'
  end;

  -- Where theirs stood before: none, waiting, shown or hidden.
  select r.status into v_was from public.app_reviews r where r.user_id = v_user;

  insert into public.app_reviews (user_id, short_name, rating, comment)
  values (v_user, v_name, stars, v_words)
  on conflict (user_id) do update
    set short_name = excluded.short_name, rating = excluded.rating, comment = excluded.comment, status = 'waiting'
  returning id into v_id;

  if v_was is distinct from 'waiting' then
    perform public.notify_platform_permission('reviews.manage',
      case when v_was is null then 'New Health Pro review' else 'Health Pro review changed' end,
      v_name || ' gave ' || stars || case when stars = 1 then ' star' else ' stars' end || ': "'
        || case when char_length(v_words) > 140 then left(v_words, 140) || '…' else v_words end
        || '". Show it on the welcome page or hide it.',
      '/admin/reviews');
  end if;
  return v_id;
end;
$$;

revoke all on function public.save_app_review(int, text) from public;
grant execute on function public.save_app_review(int, text) to authenticated;
