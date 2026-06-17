import { Router } from 'express';
import { authMiddleware } from '../middleware/authMiddleware.js';
import { getPool } from '../config/db.js';
import { asyncHandler } from '../utils/asyncHandler.js';
import { parsePagination } from '../utils/pagination.js';

const router = Router();

function mapUser(row) {
  if (!row) return null;
  return {
    id: row.id,
    email: row.email,
    name: row.name,
    handle: row.handle,
    bio: row.bio,
    avatar_url: row.avatar_url,
    is_private: row.is_private,
    created_at: row.created_at,
  };
}

router.get(
  '/me',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const user = await db.query(
      'select id, email, name, handle, bio, avatar_url, is_private, created_at from users where id = $1 limit 1',
      [req.user.id],
    );
    if (user.rowCount === 0) return res.status(404).json({ message: 'User not found' });

    const stats = await db.query(
      `select
         (select count(*) from videos where user_id = $1) as posts,
         (select count(*) from follows where following_id = $1) as followers,
         (select count(*) from follows where follower_id = $1) as following,
         (select coalesce(sum(view_count), 0) from videos where user_id = $1) as total_views`,
      [req.user.id],
    );

    return res.json({
      user: mapUser(user.rows[0]),
      stats: stats.rows[0],
    });
  }),
);

router.patch(
  '/me',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { name, handle, bio, avatar_url, is_private } = req.body;
    const result = await db.query(
      `update users
       set name = coalesce($2, name),
           handle = coalesce($3, handle),
           bio = coalesce($4, bio),
           avatar_url = coalesce($5, avatar_url),
           is_private = coalesce($6, is_private),
           updated_at = now()
       where id = $1
       returning id, email, name, handle, bio, avatar_url, is_private, created_at`,
      [req.user.id, name, handle, bio, avatar_url, is_private],
    );
    if (result.rowCount === 0) return res.status(404).json({ message: 'User not found' });
    return res.json({ user: mapUser(result.rows[0]) });
  }),
);

router.get(
  '/search',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const q = String(req.query.q || '').trim();
    const { limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select id, email, name, handle, bio, avatar_url, created_at
       from users
       where ($1 = '' or name ilike $2 or handle ilike $2 or bio ilike $2)
       order by created_at desc
       limit $3 offset $4`,
      [q, `%${q}%`, limit, offset],
    );
    return res.json({
      items: rows.rows.map(mapUser),
      page: Number(req.query.page || 1),
      limit,
    });
  }),
);

router.get(
  '/:id',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const userResult = await db.query(
      'select id, email, name, handle, bio, avatar_url, is_private, created_at from users where id = $1 limit 1',
      [req.params.id],
    );
    if (userResult.rowCount === 0) return res.status(404).json({ message: 'User not found' });

    const stats = await db.query(
      `select
         (select count(*) from videos where user_id = $1) as posts,
         (select count(*) from follows where following_id = $1) as followers,
         (select count(*) from follows where follower_id = $1) as following,
         (select coalesce(sum(view_count), 0) from videos where user_id = $1) as total_views`,
      [req.params.id],
    );

    return res.json({
      user: mapUser(userResult.rows[0]),
      stats: stats.rows[0],
    });
  }),
);

router.post(
  '/:id/follow',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const targetId = req.params.id;
    if (targetId === req.user.id) return res.status(400).json({ message: 'Cannot follow yourself' });

    const existing = await db.query(
      'select 1 from follows where follower_id = $1 and following_id = $2 limit 1',
      [req.user.id, targetId],
    );

    if (existing.rowCount > 0) {
      await db.query('delete from follows where follower_id = $1 and following_id = $2', [
        req.user.id,
        targetId,
      ]);
      return res.json({ following: false });
    }

    await db.query(
      'insert into follows (follower_id, following_id) values ($1, $2) on conflict do nothing',
      [req.user.id, targetId],
    );
    await db.query(
      `insert into notifications (user_id, actor_id, type, text)
       values ($1, $2, 'follow', $3)`,
      [targetId, req.user.id, `${req.user.name || 'Someone'} started following you`],
    );
    return res.status(201).json({ following: true });
  }),
);

router.post(
  '/:id/block',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const targetId = req.params.id;
    if (targetId === req.user.id) return res.status(400).json({ message: 'Cannot block yourself' });

    const existing = await db.query(
      'select 1 from user_blocks where blocker_id = $1 and blocked_id = $2 limit 1',
      [req.user.id, targetId],
    );

    if (existing.rowCount > 0) {
      await db.query('delete from user_blocks where blocker_id = $1 and blocked_id = $2', [
        req.user.id,
        targetId,
      ]);
      return res.json({ blocked: false });
    }

    await db.query(
      'insert into user_blocks (blocker_id, blocked_id) values ($1, $2) on conflict do nothing',
      [req.user.id, targetId],
    );
    return res.status(201).json({ blocked: true });
  }),
);

router.get(
  '/:id/followers',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select u.id, u.email, u.name, u.handle, u.bio, u.avatar_url, u.created_at
       from follows f
       join users u on u.id = f.follower_id
       where f.following_id = $1
       order by f.created_at desc
       limit $2 offset $3`,
      [req.params.id, limit, offset],
    );
    return res.json({ items: rows.rows.map(mapUser), limit, offset });
  }),
);

router.get(
  '/:id/following',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select u.id, u.email, u.name, u.handle, u.bio, u.avatar_url, u.created_at
       from follows f
       join users u on u.id = f.following_id
       where f.follower_id = $1
       order by f.created_at desc
       limit $2 offset $3`,
      [req.params.id, limit, offset],
    );
    return res.json({ items: rows.rows.map(mapUser), limit, offset });
  }),
);

export default router;
