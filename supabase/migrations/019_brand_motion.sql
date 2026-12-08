begin;
-- Approved public marketing media only. Existing RLS and catalogue invalidation apply.
alter table public.storefront_content add column hero_video_url text not null default '' check (char_length(hero_video_url)<=1500 and (hero_video_url='' or hero_video_url ~ '^https://'));
alter table public.storefront_content add column hero_poster_url text not null default '' check (char_length(hero_poster_url)<=1500 and (hero_poster_url='' or hero_poster_url ~ '^https://'));
commit;
