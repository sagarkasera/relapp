import { Router } from 'express';
import { authMiddleware } from '../middleware/authMiddleware.js';
import { getPool } from '../config/db.js';
import { asyncHandler } from '../utils/asyncHandler.js';
import { parsePagination } from '../utils/pagination.js';

const router = Router();

router.get(
  '/me',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select * from notifications
       where user_id = $1
       order by created_at desc
       limit $2 offset $3`,
      [req.user.id, limit, offset],
    );
    return res.json({ items: rows.rows, page, limit });
  }),
);

router.post(
  '/:id/read',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    await db.query(
      'update notifications set is_read = true, updated_at = now() where id = $1 and user_id = $2',
      [req.params.id, req.user.id],
    );
    return res.json({ read: true });
  }),
);

router.post(
  '/read-all',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    await db.query('update notifications set is_read = true, updated_at = now() where user_id = $1', [
      req.user.id,
    ]);
    return res.json({ read: true });
  }),
);

export default router;

