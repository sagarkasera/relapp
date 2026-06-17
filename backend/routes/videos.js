import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { authMiddleware, optionalAuthMiddleware } from '../middleware/authMiddleware.js';
import { getPool } from '../config/db.js';
import { createPresignedUpload } from '../config/s3.js';
import { asyncHandler } from '../utils/asyncHandler.js';
import { parsePagination } from '../utils/pagination.js';

const router = Router();

function mapVideo(row) {
  if (!row) return null;
  return {
    id: row.id,
    user_id: row.user_id,
    title: row.title,
    caption: row.caption,
    video_url: row.video_url,
    storage_bucket: row.storage_bucket,
    storage_path: row.storage_path,
    thumbnail_url: row.thumbnail_url,
    music: row.music,
    hashtags: row.hashtags || [],
    like_count: Number(row.like_count || 0),
    comment_count: Number(row.comment_count || 0),
    view_count: Number(row.view_count || 0),
    shares_count: Number(row.shares_count || 0),
    creator_name: row.creator_name,
    creator_handle: row.creator_handle,
    creator_avatar_url: row.creator_avatar_url,
    created_at: row.created_at,
    updated_at: row.updated_at,
    is_saved: Boolean(row.is_saved),
    is_liked: Boolean(row.is_liked),
  };
}

function blockedFilter(alias = 'v') {
  return `
    not exists (
      select 1 from user_blocks b
      where b.blocker_id = $1 and b.blocked_id = ${alias}.user_id
    )
    and not exists (
      select 1 from user_blocks b
      where b.blocker_id = ${alias}.user_id and b.blocked_id = $1
    )
  `;
}

router.get(
  '/feed',
  optionalAuthMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const q = String(req.query.q || '').trim();
    const userId = req.user?.id || null;

    const filters = [];
    const params = [];
    let cursor = 1;

    if (userId) {
      params.push(userId);
      filters.push(blockedFilter('v'));
      cursor += 1;
    }

    if (q) {
      params.push(`%${q}%`);
      filters.push(
        `(v.caption ilike $${cursor} or v.title ilike $${cursor} or v.music ilike $${cursor} or exists (
          select 1 from unnest(v.hashtags) tag where tag ilike $${cursor}
        ))`,
      );
      cursor += 1;
    }

    const selectLikes = userId
      ? `exists(select 1 from video_likes vl where vl.video_id = v.id and vl.user_id = $1) as is_liked,
         exists(select 1 from video_saves vs where vs.video_id = v.id and vs.user_id = $1) as is_saved`
      : `false as is_liked, false as is_saved`;

    params.push(limit, offset);

    const sql = `select v.*, ${selectLikes}
       from videos v
       ${filters.length > 0 ? `where ${filters.join(' and ')}` : ''}
       order by v.created_at desc
       limit $${cursor} offset $${cursor + 1}`;

    const rows = await db.query(sql, params);

    return res.json({
      items: rows.rows.map(mapVideo),
      page,
      limit,
    });
  }),
);

router.get(
  '/trending',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select * from videos
       order by like_count desc, view_count desc, created_at desc
       limit $1 offset $2`,
      [limit, offset],
    );
    return res.json({ items: rows.rows.map(mapVideo), page, limit });
  }),
);

router.get(
  '/user/:userId',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select * from videos
       where user_id = $1
       order by created_at desc
       limit $2 offset $3`,
      [req.params.userId, limit, offset],
    );
    return res.json({ items: rows.rows.map(mapVideo), page, limit });
  }),
);

router.get(
  '/saved/me',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { page, limit, offset } = parsePagination(req.query);
    const rows = await db.query(
      `select v.*, true as is_saved
       from video_saves vs
       join videos v on v.id = vs.video_id
       where vs.user_id = $1
       order by vs.created_at desc
       limit $2 offset $3`,
      [req.user.id, limit, offset],
    );
    return res.json({ items: rows.rows.map(mapVideo), page, limit });
  }),
);

router.get(
  '/:id',
  asyncHandler(async (req, res) => {
    const db = getPool();
    const rows = await db.query('select * from videos where id = $1 limit 1', [req.params.id]);
    if (rows.rowCount === 0) return res.status(404).json({ message: 'Video not found' });
    return res.json({ video: mapVideo(rows.rows[0]) });
  }),
);

router.post(
  '/presign',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const bucket = process.env.AWS_S3_BUCKET;
    if (!bucket) return res.status(500).json({ message: 'AWS_S3_BUCKET is not configured' });

    const { fileName, contentType = 'video/mp4' } = req.body;
    if (!fileName) return res.status(400).json({ message: 'fileName required' });

    const safeName = String(fileName)
      .trim()
      .replace(/\s+/g, '_')
      .replace(/[^A-Za-z0-9._-]/g, '_');
    const key = `videos/${req.user.id}/${Date.now()}_${randomUUID()}_${safeName}`;
    const signed = await createPresignedUpload({
      bucket,
      key,
      contentType,
      expiresIn: Number(process.env.S3_PRESIGN_EXPIRES || 900),
    });

    return res.status(201).json({
      bucket,
      key,
      uploadUrl: signed.uploadUrl,
      publicUrl: signed.publicUrl,
      contentType,
    });
  }),
);

router.post(
  '/',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const {
      title = '',
      caption = '',
      videoUrl,
      storageBucket = process.env.AWS_S3_BUCKET || '',
      storagePath = '',
      thumbnailUrl = '',
      music = '',
      hashtags = [],
      creatorName = req.user.name || '',
      creatorHandle = req.user.handle || '',
      creatorAvatarUrl = '',
    } = req.body;

    if (!videoUrl) return res.status(400).json({ message: 'videoUrl required' });

    const result = await db.query(
      `insert into videos (
        user_id, title, caption, video_url, storage_bucket, storage_path,
        thumbnail_url, music, hashtags, creator_name, creator_handle, creator_avatar_url
      ) values ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)
      returning *`,
      [
        req.user.id,
        title,
        caption,
        videoUrl,
        storageBucket,
        storagePath,
        thumbnailUrl,
        music,
        Array.isArray(hashtags) ? hashtags : [],
        creatorName,
        creatorHandle,
        creatorAvatarUrl,
      ],
    );

    return res.status(201).json({ video: mapVideo(result.rows[0]) });
  }),
);

router.post(
  '/:id/view',
  asyncHandler(async (req, res) => {
    const db = getPool();
    await db.query('update videos set view_count = view_count + 1 where id = $1', [req.params.id]);
    return res.json({ ok: true });
  }),
);

router.post(
  '/:id/like',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const existing = await db.query(
      'select 1 from video_likes where video_id = $1 and user_id = $2 limit 1',
      [req.params.id, req.user.id],
    );

    if (existing.rowCount > 0) {
      await db.query('delete from video_likes where video_id = $1 and user_id = $2', [
        req.params.id,
        req.user.id,
      ]);
      return res.json({ liked: false });
    }

    await db.query('insert into video_likes (video_id, user_id) values ($1, $2)', [
      req.params.id,
      req.user.id,
    ]);

    const author = await db.query('select user_id from videos where id = $1 limit 1', [
      req.params.id,
    ]);
    if (author.rowCount > 0 && author.rows[0].user_id !== req.user.id) {
      await db.query(
        `insert into notifications (user_id, actor_id, type, video_id, text)
         values ($1, $2, 'like', $3, $4)`,
        [author.rows[0].user_id, req.user.id, req.params.id, `${req.user.name || 'Someone'} liked your reel`],
      );
    }

    return res.status(201).json({ liked: true });
  }),
);

router.post(
  '/:id/save',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const existing = await db.query(
      'select 1 from video_saves where video_id = $1 and user_id = $2 limit 1',
      [req.params.id, req.user.id],
    );

    if (existing.rowCount > 0) {
      await db.query('delete from video_saves where video_id = $1 and user_id = $2', [
        req.params.id,
        req.user.id,
      ]);
      return res.json({ saved: false });
    }

    await db.query('insert into video_saves (video_id, user_id) values ($1, $2)', [
      req.params.id,
      req.user.id,
    ]);
    return res.status(201).json({ saved: true });
  }),
);

router.post(
  '/:id/report',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const { reason = 'other', details = '' } = req.body;
    await db.query(
      'insert into video_reports (video_id, reporter_id, reason, details) values ($1, $2, $3, $4)',
      [req.params.id, req.user.id, reason, details],
    );
    return res.status(201).json({ reported: true });
  }),
);

router.delete(
  '/:id',
  authMiddleware,
  asyncHandler(async (req, res) => {
    const db = getPool();
    const result = await db.query(
      'delete from videos where id = $1 and user_id = $2 returning id',
      [req.params.id, req.user.id],
    );
    if (result.rowCount === 0) return res.status(404).json({ message: 'Video not found' });
    return res.json({ deleted: true });
  }),
);

export default router;
