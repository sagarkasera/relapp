create extension if not exists "pgcrypto";

create table if not exists public.users (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  password_hash text not null default '',
  auth_provider text not null default 'local',
  name text not null default '',
  handle text not null unique,
  bio text not null default '',
  avatar_url text not null default '',
  is_private boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.videos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  title text not null default '',
  caption text not null default '',
  video_url text not null,
  storage_bucket text not null default '',
  storage_path text not null default '',
  thumbnail_url text not null default '',
  music text not null default '',
  hashtags text[] not null default '{}',
  like_count int not null default 0,
  comment_count int not null default 0,
  view_count int not null default 0,
  shares_count int not null default 0,
  creator_name text not null default '',
  creator_handle text not null default '',
  creator_avatar_url text not null default '',
  is_published boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.video_likes (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_id, user_id)
);

create table if not exists public.video_saves (
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (video_id, user_id)
);

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  text text not null,
  like_count int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.comment_likes (
  comment_id uuid not null references public.comments(id) on delete cascade,
  user_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);

create table if not exists public.follows (
  follower_id uuid not null references public.users(id) on delete cascade,
  following_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, following_id)
);

create table if not exists public.user_blocks (
  blocker_id uuid not null references public.users(id) on delete cascade,
  blocked_id uuid not null references public.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id)
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  actor_id uuid references public.users(id) on delete set null,
  type text not null,
  video_id uuid references public.videos(id) on delete cascade,
  comment_id uuid references public.comments(id) on delete cascade,
  text text not null default '',
  is_read boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.video_reports (
  id uuid primary key default gen_random_uuid(),
  video_id uuid not null references public.videos(id) on delete cascade,
  reporter_id uuid not null references public.users(id) on delete cascade,
  reason text not null default 'other',
  details text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists videos_user_created_idx on public.videos (user_id, created_at desc);
create index if not exists videos_created_idx on public.videos (created_at desc);
create index if not exists comments_video_created_idx on public.comments (video_id, created_at desc);
create index if not exists notifications_user_created_idx on public.notifications (user_id, created_at desc);
create index if not exists follows_following_idx on public.follows (following_id);
create index if not exists follows_follower_idx on public.follows (follower_id);
create index if not exists video_likes_video_idx on public.video_likes (video_id);
create index if not exists video_likes_user_idx on public.video_likes (user_id);
create index if not exists video_saves_user_idx on public.video_saves (user_id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists trg_users_updated_at on public.users;
create trigger trg_users_updated_at
before update on public.users
for each row execute function public.set_updated_at();

drop trigger if exists trg_videos_updated_at on public.videos;
create trigger trg_videos_updated_at
before update on public.videos
for each row execute function public.set_updated_at();

drop trigger if exists trg_comments_updated_at on public.comments;
create trigger trg_comments_updated_at
before update on public.comments
for each row execute function public.set_updated_at();

drop trigger if exists trg_notifications_updated_at on public.notifications;
create trigger trg_notifications_updated_at
before update on public.notifications
for each row execute function public.set_updated_at();

create or replace function public.sync_video_like_count()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    update public.videos set like_count = like_count + 1 where id = new.video_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.videos set like_count = greatest(like_count - 1, 0) where id = old.video_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_video_like_count_insert on public.video_likes;
create trigger trg_video_like_count_insert
after insert on public.video_likes
for each row execute function public.sync_video_like_count();

drop trigger if exists trg_video_like_count_delete on public.video_likes;
create trigger trg_video_like_count_delete
after delete on public.video_likes
for each row execute function public.sync_video_like_count();

create or replace function public.sync_comment_like_count()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    update public.comments set like_count = like_count + 1 where id = new.comment_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.comments set like_count = greatest(like_count - 1, 0) where id = old.comment_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_comment_like_count_insert on public.comment_likes;
create trigger trg_comment_like_count_insert
after insert on public.comment_likes
for each row execute function public.sync_comment_like_count();

drop trigger if exists trg_comment_like_count_delete on public.comment_likes;
create trigger trg_comment_like_count_delete
after delete on public.comment_likes
for each row execute function public.sync_comment_like_count();

create or replace function public.sync_comment_count()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    update public.videos set comment_count = comment_count + 1 where id = new.video_id;
    return new;
  elsif tg_op = 'DELETE' then
    update public.videos set comment_count = greatest(comment_count - 1, 0) where id = old.video_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_comment_count_insert on public.comments;
create trigger trg_comment_count_insert
after insert on public.comments
for each row execute function public.sync_comment_count();

drop trigger if exists trg_comment_count_delete on public.comments;
create trigger trg_comment_count_delete
after delete on public.comments
for each row execute function public.sync_comment_count();
