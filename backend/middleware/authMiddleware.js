import jwt from 'jsonwebtoken';
import { getPool } from '../config/db.js';

async function syncSupabaseUser(user) {
  const db = getPool();
  const name = user.user_metadata?.name || '';
  const handle =
    user.user_metadata?.handle || `@${String(user.email || 'user').split('@')[0]}`;
  const bio = user.user_metadata?.bio || '';
  const avatarUrl = user.user_metadata?.avatar_url || '';

  await db.query(
    `insert into users (id, email, password_hash, name, handle, bio, avatar_url, auth_provider)
     values ($1, $2, '', $3, $4, $5, $6, 'supabase')
     on conflict (id) do update
     set email = excluded.email,
         name = excluded.name,
         handle = excluded.handle,
         bio = excluded.bio,
         avatar_url = excluded.avatar_url,
         auth_provider = excluded.auth_provider,
         updated_at = now()`,
    [user.id, user.email || '', name, handle, bio, avatarUrl],
  );
}

export async function authMiddleware(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;

  if (!token) {
    return res.status(401).json({ message: 'No token provided' });
  }

  try {
    req.user = jwt.verify(token, process.env.JWT_SECRET || 'dev-secret');
    return next();
  } catch (_) {
    try {
      const supabaseUrl = process.env.SUPABASE_URL;
      const supabaseKey =
        process.env.SUPABASE_ANON_KEY ||
        process.env.SUPABASE_SERVICE_ROLE_KEY ||
        '';

      if (!supabaseUrl || !supabaseKey) {
        return res.status(401).json({ message: 'Invalid token' });
      }

      const response = await fetch(`${supabaseUrl}/auth/v1/user`, {
        headers: {
          apikey: supabaseKey,
          Authorization: `Bearer ${token}`,
        },
      });

      if (!response.ok) {
        return res.status(401).json({ message: 'Invalid token' });
      }

      const user = await response.json();
      await syncSupabaseUser(user);

      req.user = {
        id: user.id,
        email: user.email,
        name: user.user_metadata?.name || '',
        handle: user.user_metadata?.handle || `@${String(user.email || 'user').split('@')[0]}`,
      };
      return next();
    } catch (_) {
      return res.status(401).json({ message: 'Invalid token' });
    }
  }
}

export async function optionalAuthMiddleware(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) return next();
  return authMiddleware(req, res, next);
}
