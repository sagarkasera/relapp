# ReelFlow Flutter App

A complete Flutter MVP scaffold for a short-video app built around your roadmap.

## Included

- Email/Google-style login screen UI
- Vertical one-video-at-a-time reel feed
- Like, comment sheet, share action, follow/unfollow
- Upload flow for local file or camera capture
- Background music picker
- Discover screen with search and trending hashtags
- Notifications screen
- Basic creator profile and uploaded reels
- Backend-ready state/service shape for Node.js/Express or FastAPI, PostgreSQL, Redis, and AWS S3/Cloudflare R2

## Run

```powershell
cd C:\Users\LENOVO\Music\reel_app
flutter pub get
flutter run
```

## Backend

The `backend/` service now includes:
- JWT auth
- Supabase token bridge support
- feed, user, comment, follow, like, save, block, report, and notification endpoints
- presigned S3 upload support
- Postgres schema for AWS RDS

## Next Steps

- Point Flutter upload flow at `API_BASE_URL` if you want S3 uploads now.
- Build the backend container and deploy it behind an ALB.
- Run `backend/aws_rds_setup.sql` on your RDS instance.

## AWS Deployment

See [DEPLOYMENT_AWS.md](./DEPLOYMENT_AWS.md) for a production deployment path using S3, CloudFront, ECS/Fargate, and optional S3 media hosting.
