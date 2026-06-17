-- Run this once in Supabase SQL Editor.

create extension if not exists "pgcrypto";

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default '',
  handle text unique,
  bio text not null default '',
  avatar_url text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null default '',
  caption text not null default '',
  video_url text not null,
  storage_bucket text not null default 'videos',
  storage_path text not null default '',
  thumbnail_url text not null default '',
  music text not null default '',
  hashtags text[] not null default '{}',
  likes text[] not null default '{}',
  like_count int not null default 0,
  comment_count int not null default 0,
  view_count int not null default 0,
  shares_count int not null default 0,
  creator_name text not null default '',
  creator_handle text not null default '',
  creator_avatar_url text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.videos add column if not exists storage_bucket text not null default 'videos';
alter table public.videos add column if not exists storage_path text not null default '';
alter table public.videos add column if not exists creator_name text not null default '';
alter table public.videos add column if not exists creator_handle text not null default '';
alter table public.videos add column if not exists creator_avatar_url text not null default '';
alter table public.videos add column if not exists like_count int not null default 0;
alter table public.videos add column if not exists comment_count int not null default 0;
alter table public.videos add column if not exists view_count int not null default 0;

create index if not exists videos_user_created_at_idx on public.videos (user_id, created_at desc);
create index if not exists videos_created_at_idx on public.videos (created_at desc);

create or replace function public.increment_video_view_count(video_id uuid)
returns void
language plpgsql
security definer
as $$
begin
  update public.videos
  set view_count = view_count + 1
  where id = video_id;
end;
$$;

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  text text not null,
  likes text[] not null default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists comments_video_created_at_idx on public.comments (video_id, created_at desc);

create table if not exists public.video_likes (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_id, user_id)
);

alter table public.video_likes enable row level security;

drop policy if exists "video likes read" on public.video_likes;
create policy "video likes read"
on public.video_likes
for select
using (true);

drop policy if exists "video likes insert own" on public.video_likes;
create policy "video likes insert own"
on public.video_likes
for insert
with check (auth.uid() = user_id);

drop policy if exists "video likes delete own" on public.video_likes;
create policy "video likes delete own"
on public.video_likes
for delete
using (auth.uid() = user_id);

create index if not exists video_likes_video_idx on public.video_likes (video_id);
create index if not exists video_likes_user_idx on public.video_likes (user_id);

create or replace function public.sync_video_like_count()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    update public.videos
    set like_count = like_count + 1
    where id = new.video_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.videos
    set like_count = greatest(like_count - 1, 0)
    where id = old.video_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists on_video_like_insert on public.video_likes;
create trigger on_video_like_insert
after insert on public.video_likes
for each row execute function public.sync_video_like_count();

drop trigger if exists on_video_like_delete on public.video_likes;
create trigger on_video_like_delete
after delete on public.video_likes
for each row execute function public.sync_video_like_count();

create or replace function public.sync_video_comment_count()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    update public.videos
    set comment_count = comment_count + 1
    where id = new.video_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.videos
    set comment_count = greatest(comment_count - 1, 0)
    where id = old.video_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists on_comment_insert on public.comments;
create trigger on_comment_insert
after insert on public.comments
for each row execute function public.sync_video_comment_count();

drop trigger if exists on_comment_delete on public.comments;
create trigger on_comment_delete
after delete on public.comments
for each row execute function public.sync_video_comment_count();

create table if not exists public.follows (
  follower_id uuid not null references auth.users(id) on delete cascade,
  following_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, following_id)
);

create index if not exists follows_following_idx on public.follows (following_id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists set_videos_updated_at on public.videos;
create trigger set_videos_updated_at
before update on public.videos
for each row execute function public.set_updated_at();

drop trigger if exists set_comments_updated_at on public.comments;
create trigger set_comments_updated_at
before update on public.comments
for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;
alter table public.videos enable row level security;
alter table public.comments enable row level security;
alter table public.follows enable row level security;

drop policy if exists "profiles read" on public.profiles;
create policy "profiles read"
on public.profiles
for select
using (true);

drop policy if exists "profiles insert own" on public.profiles;
create policy "profiles insert own"
on public.profiles
for insert
with check (auth.uid() = id);

drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own"
on public.profiles
for update
using (auth.uid() = id);

drop policy if exists "videos read" on public.videos;
create policy "videos read"
on public.videos
for select
using (true);

drop policy if exists "videos insert own" on public.videos;
create policy "videos insert own"
on public.videos
for insert
with check (auth.uid() = user_id);

drop policy if exists "videos update own" on public.videos;
create policy "videos update own"
on public.videos
for update
using (auth.uid() = user_id);

drop policy if exists "videos delete own" on public.videos;
create policy "videos delete own"
on public.videos
for delete
using (auth.uid() = user_id);

insert into storage.buckets (id, name, public)
values ('videos', 'videos', true)
on conflict (id) do update
set name = excluded.name,
    public = excluded.public;

drop policy if exists "videos bucket read" on storage.objects;
create policy "videos bucket read"
on storage.objects
for select
using (bucket_id = 'videos');

drop policy if exists "videos bucket insert own" on storage.objects;
create policy "videos bucket insert own"
on storage.objects
for insert
with check (
  bucket_id = 'videos'
  and auth.role() = 'authenticated'
);

drop policy if exists "videos bucket update own" on storage.objects;
create policy "videos bucket update own"
on storage.objects
for update
using (
  bucket_id = 'videos'
  and auth.role() = 'authenticated'
);

drop policy if exists "videos bucket delete own" on storage.objects;
create policy "videos bucket delete own"
on storage.objects
for delete
using (
  bucket_id = 'videos'
  and auth.role() = 'authenticated'
);

drop policy if exists "comments read" on public.comments;
create policy "comments read"
on public.comments
for select
using (true);

drop policy if exists "comments insert own" on public.comments;
create policy "comments insert own"
on public.comments
for insert
with check (auth.uid() = user_id);

drop policy if exists "comments update own" on public.comments;
create policy "comments update own"
on public.comments
for update
using (auth.uid() = user_id);

drop policy if exists "comments delete own" on public.comments;
create policy "comments delete own"
on public.comments
for delete
using (auth.uid() = user_id);

drop policy if exists "follows read" on public.follows;
create policy "follows read"
on public.follows
for select
using (true);

drop policy if exists "follows insert own" on public.follows;
create policy "follows insert own"
on public.follows
for insert
with check (auth.uid() = follower_id);

drop policy if exists "follows delete own" on public.follows;
create policy "follows delete own"
on public.follows
for delete
using (auth.uid() = follower_id);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, name, handle, bio, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'name', ''),
    coalesce(new.raw_user_meta_data->>'handle', '@user-' || substring(new.id::text, 1, 8)),
    coalesce(new.raw_user_meta_data->>'bio', ''),
    coalesce(new.raw_user_meta_data->>'avatar_url', '')
  )
  on conflict (id) do update
  set name = excluded.name,
      handle = excluded.handle,
      bio = excluded.bio,
      avatar_url = excluded.avatar_url;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();
