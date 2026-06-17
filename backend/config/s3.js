import { S3Client, PutObjectCommand, DeleteObjectCommand } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';

let client;

function getClient() {
  if (client) return client;
  const region = process.env.AWS_REGION;
  if (!region) {
    throw new Error('AWS_REGION is not configured');
  }

  client = new S3Client({
    region,
    credentials: process.env.AWS_ACCESS_KEY_ID && process.env.AWS_SECRET_ACCESS_KEY
      ? {
          accessKeyId: process.env.AWS_ACCESS_KEY_ID,
          secretAccessKey: process.env.AWS_SECRET_ACCESS_KEY,
        }
      : undefined,
  });

  return client;
}

export async function createPresignedUpload({
  bucket,
  key,
  contentType,
  expiresIn = 900,
}) {
  const command = new PutObjectCommand({
    Bucket: bucket,
    Key: key,
    ContentType: contentType,
  });

  const uploadUrl = await getSignedUrl(getClient(), command, { expiresIn });
  const publicUrl = process.env.CLOUDFRONT_URL
    ? `${process.env.CLOUDFRONT_URL.replace(/\/$/, '')}/${key}`
    : `https://${bucket}.s3.${process.env.AWS_REGION}.amazonaws.com/${key}`;

  return { uploadUrl, publicUrl };
}

export async function createPresignedDelete({
  bucket,
  key,
  expiresIn = 900,
}) {
  const command = new DeleteObjectCommand({
    Bucket: bucket,
    Key: key,
  });

  return getSignedUrl(getClient(), command, { expiresIn });
}

