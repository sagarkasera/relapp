import { Router } from 'express';
import { authMiddleware, optionalAuthMiddleware } from '../middleware/authMiddleware.js';
import { getPool } from '../config/db.js';
import { asyncHandler } from '../utils/asyncHandler.js';
import { parsePagination } from '../utils/pagination.js';

const router = Router();

function mapComment(row) {
  return {
    id: row.id,
    video_id: row.video_id,
    user_id: row.user_id,
    text: row.text,
    like_count: Number(row.like_count || 0),
    created_at: row.created_at,
    updated_at: row.updated_at,
    is_liked: Boolean(row.is_liked),
  };
}

router.get(
  '/video/:videoId',
  optionalAuthMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select c.*,
        exists(select 1 from comment_likes cl where cl.comment_id = c.id and cl.user_id = $2) as is_liked
       from comments c
       where c.video_id = $1
       order by c.created_at desc
       limit $3 offset $4`,
      [req.params.videoId, req.user?.id || null, limit, offset],
    );
    return res.json({ items: rows.rows.map(mapComment), page, limit });
  }),
);

router.post(
  '/video/:videoId',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { text } = req.body;
    if (!text || !String(text).trim()) {
      return res.status(400).json({ message: 'text required' });
    }

    const result = await db.query(
      'insert into comments (video_id, user_id, text) values ($1, $2, $3) returning *',
      [req.params.videoId, req.user.id, String(text).trim()],
    );

    const author = await db.query('select user_id from videos where id = $1 limit 1', [
      req.params.videoId,
    ]);
    if (author.rowCount > 0 && author.rows[0].user_id !== req.user.id) {
      await db.query(
        `insert into notifications (user_id, actor_id, type, video_id, comment_id, text)
         values ($1, $2, 'comment', $3, $4, $5)`,
        [
          author.rows[0].user_id,
          req.user.id,
          req.params.videoId,
          result.rows[0].id,
          `${req.user.name || 'Someone'} commented on your reel`,
        ],
      );
    }

    return res.status(201).json({ comment: mapComment(result.rows[0]) });
  }),
);

router.patch(
  '/:id',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { text } = req.body;
    const result = await db.query(
      `update comments
       set text = coalesce($2, text), updated_at = now()
       where id = $1 and user_id = $3
       returning *`,
      [req.params.id, text, req.user.id],
    );
    if (result.rowCount === 0) return res.status(404).json({ message: 'Comment not found' });
    return res.json({ comment: mapComment(result.rows[0]) });
  }),
);

router.delete(
  '/:id',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const result = await db.query(
      'delete from comments where id = $1 and user_id = $2 returning id',
      [req.params.id, req.user.id],
    );
    if (result.rowCount === 0) return res.status(404).json({ message: 'Comment not found' });
    return res.json({ deleted: true });
  }),
);

router.post(
  '/:id/like',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const existing = await db.query(
      'select 1 from comment_likes where comment_id = $1 and user_id = $2 limit 1',
      [req.params.id, req.user.id],
    );

    if (existing.rowCount > 0) {
      await db.query('delete from comment_likes where comment_id = $1 and user_id = $2', [
        req.params.id,
        req.user.id,
      ]);
      return res.json({ liked: false });
    }

    await db.query('insert into comment_likes (comment_id, user_id) values ($1, $2)', [
      req.params.id,
      req.user.id,
    ]);
    return res.status(201).json({ liked: true });
  }),
);

export default router;
