import { Router } from 'express';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcryptjs';
import { authMiddleware } from '../middleware/authMiddleware.js';
import { getPool } from '../config/db.js';
import { asyncHandler } from '../utils/asyncHandler.js';

const router = Router();

function signToken(user) {
  return jwt.sign(
    { id: user.id, email: user.email, name: user.name, handle: user.handle },
    process.env.JWT_SECRET || 'dev-secret',
    { expiresIn: '7d' },
  );
}

router.post(
  '/signup',
  asyncHandler(async (req, res) => {
    const { name, email, password, handle } = req.body;
    if (!name || !email || !password) {
      return res.status(400).json({ message: 'name, email, password required' });
    }

    const normalizedEmail = String(email).trim().toLowerCase();
    const normalizedHandle =
      String(handle || `@${normalizedEmail.split('@')[0]}`).trim().toLowerCase();
    const passwordHash = await bcrypt.hash(String(password), 12);
    const db = getPool();

    const existing = await db.query(
      'select id from users where email = $1 or handle = $2 limit 1',
      [normalizedEmail, normalizedHandle],
    );
    if (existing.rowCount > 0) {
      return res.status(409).json({ message: 'Account already exists' });
    }

    const result = await db.query(
      `insert into users (name, email, password_hash, handle, auth_provider)
       values ($1, $2, $3, $4, 'local')
       returning id, email, name, handle, bio, avatar_url, created_at`,
      [String(name).trim(), normalizedEmail, passwordHash, normalizedHandle],
    );

    const user = result.rows[0];
    return res.status(201).json({
      message: 'User registered',
      token: signToken(user),
      user,
    });
  }),
);

router.post(
  '/login',
  asyncHandler(async (req, res) => {
    const { email, password } = req.body;
    if (!email || !password) {
      return res.status(400).json({ message: 'email and password required' });
    }

    const db = getPool();
    const result = await db.query(
      'select id, email, name, handle, bio, avatar_url, password_hash from users where email = $1 limit 1',
      [String(email).trim().toLowerCase()],
    );

    if (result.rowCount === 0) {
      return res.status(401).json({ message: 'Invalid login credentials' });
    }

    const user = result.rows[0];
    const matched = await bcrypt.compare(String(password), user.password_hash);
    if (!matched) {
      return res.status(401).json({ message: 'Invalid login credentials' });
    }

    delete user.password_hash;

    return res.json({
      message: 'Login successful',
      token: signToken(user),
      user,
    });
  }),
);

router.get(
  '/me',
  authMiddleware,
  asyncHandler(async (req, res) => {
    if (!req.user?.id) return res.status(401).json({ message: 'Unauthorized' });
    const db = getPool();
    const result = await db.query(
      'select id, email, name, handle, bio, avatar_url, created_at from users where id = $1 limit 1',
      [req.user.id],
    );
    if (result.rowCount === 0) return res.status(404).json({ message: 'User not found' });
    return res.json({ user: result.rows[0] });
  }),
);

export default router;
