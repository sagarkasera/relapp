import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import helmet from 'helmet';
import rateLimit from 'express-rate-limit';

import authRoutes from './routes/auth.js';
import videoRoutes from './routes/videos.js';
import userRoutes from './routes/users.js';
import commentRoutes from './routes/comments.js';
import notificationRoutes from './routes/notifications.js';
import { testDatabase } from './config/db.js';

dotenv.config();

const app = express();
const port = process.env.PORT || 5000;
const corsOrigins = (process.env.CORS_ORIGIN || '')
  .split(',')
  .map((origin) => origin.trim())
  .filter(Boolean);

app.set('trust proxy', 1);
app.disable('x-powered-by');

app.use(helmet());
app.use(
  rateLimit({
    windowMs: 60 * 1000,
    max: Number(process.env.RATE_LIMIT_MAX || 300),
    standardHeaders: true,
    legacyHeaders: false,
  }),
);

app.use(
  cors({
    origin: corsOrigins.length > 0 ? corsOrigins : true,
    credentials: true,
  }),
);
app.use(express.json({ limit: '25mb' }));
app.use(express.urlencoded({ extended: true }));

app.get('/health', (_, res) => {
  res.json({ ok: true, service: 'reel-app-backend' });
});

app.get('/ready', async (req, res, next) => {
  try {
    if (process.env.DATABASE_URL) {
      await testDatabase();
    }
    res.json({
      ok: true,
      service: 'reel-app-backend',
      environment: process.env.NODE_ENV || 'development',
    });
  } catch (error) {
    next(error);
  }
});

app.use('/api/auth', authRoutes);
app.use('/api/videos', videoRoutes);
app.use('/api/users', userRoutes);
app.use('/api/comments', commentRoutes);
app.use('/api/notifications', notificationRoutes);
app.use('/uploads', express.static('uploads'));

app.use((req, res, next) => {
  res.status(404).json({ message: 'Route not found', path: req.originalUrl });
});

app.use((err, req, res, next) => {
  console.error(err);
  res.status(err.statusCode || 500).json({
    message: err.message || 'Internal server error',
  });
});

async function start() {
  try {
    if (process.env.DATABASE_URL) {
      await testDatabase();
      console.log('Database connection ok');
    }
  } catch (error) {
    console.error('Database connection failed:', error.message);
    process.exitCode = 1;
    throw error;
  }

  app.listen(port, () => {
    console.log(`Backend running on http://localhost:${port}`);
  });
}

start();
