# AWS Deployment Guide

This repo currently uses:
- Flutter app for the client
- Supabase for the existing Flutter auth/session flow
- Node/Express backend for production APIs and AWS media uploads
- PostgreSQL on AWS RDS for the backend data store
- S3 + CloudFront for reel media delivery

## Recommended AWS Layout

- `Flutter web` on S3 + CloudFront
- `backend/` on ECS Fargate or EC2 behind an Application Load Balancer
- `RDS PostgreSQL` for backend auth/content data
- `S3` for uploaded media
- `CloudWatch` for logs and alarms
- `Route 53` + `ACM` for domain and HTTPS

## Current Production Mode

The app is already deployable if you keep the existing Flutter/Supabase login flow.
For that mode:

1. Set `SUPABASE_URL` and `SUPABASE_ANON_KEY` at build time for Flutter.
2. Set `API_BASE_URL` at build time if you want Flutter uploads to go through the AWS backend.
3. Set backend env vars for Supabase token bridging, RDS, and S3.
4. Set `CORS_ORIGIN` in the backend to your web/app domains.
5. Build and ship the Flutter client.

## Backend Deploy

1. Create an image from `backend/Dockerfile`.
2. Push it to ECR.
3. Run it on ECS Fargate or EC2.
4. Set these env vars:
   - `PORT`
   - `NODE_ENV`
   - `JWT_SECRET`
   - `CORS_ORIGIN`
   - `DATABASE_URL`
   - `AWS_REGION`
   - `AWS_ACCESS_KEY_ID`
   - `AWS_SECRET_ACCESS_KEY`
   - `AWS_S3_BUCKET`
   - `CLOUDFRONT_URL`
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
5. Point your ALB health check to `/health`.
6. Run [backend/aws_rds_setup.sql](./backend/aws_rds_setup.sql) against RDS once.

## Flutter Web Deploy

1. Build the web app:

```powershell
flutter build web --release --dart-define=SUPABASE_URL=YOUR_URL --dart-define=SUPABASE_ANON_KEY=YOUR_KEY --dart-define=API_BASE_URL=https://api.yourdomain.com
```

2. Upload `build/web` to S3.
3. Put CloudFront in front of the bucket.
4. Route your custom domain through Route 53.

## Mobile Deploy

- Android: build APK or App Bundle as usual.
- iOS: use TestFlight / App Store Connect.

## Full AWS Media Hosting

The backend already exposes presigned S3 upload APIs.
The Flutter upload flow can use that path when `API_BASE_URL` is set.
That gives you:
- presigned `S3` uploads for reels
- CDN URLs from `CloudFront`
- backend-issued signed upload URLs
- a migration path away from Supabase storage when you are ready
