-- First create and confirm the chosen administrator in Authentication > Users.
-- Replace the placeholder with the actual authorized administrator email. Run once.
do $$ declare uid uuid; begin
 select id into strict uid from auth.users where lower(email)=lower('REPLACE_WITH_AUTHORIZED_ADMIN_EMAIL') and email_confirmed_at is not null;
 insert into public.admins(user_id) values(uid) on conflict do nothing;
end $$;
select count(*) as authorized_admin_count from public.admins;
