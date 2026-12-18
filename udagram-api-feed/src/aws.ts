import { S3Client } from "@aws-sdk/client-s3";
import { fromIni } from "@aws-sdk/credential-providers";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { GetObjectCommand, PutObjectCommand } from "@aws-sdk/client-s3";
import { config } from './config/config';

// Configure AWS
// If AWS_PROFILE is set (local development), use that profile from ~/.aws/credentials.
// Otherwise (e.g. in the Kubernetes cluster) use the default AWS credential chain,
// so that no AWS keys need to be stored in the repository or in the container image.
const credentials = config.aws_profile ?
  fromIni({ profile: config.aws_profile }) :
  undefined;

// Create S3 client
export const s3Client = new S3Client({
  region: config.aws_region,
  credentials: credentials,
});

// Generates an AWS signed URL for retrieving objects
export async function getGetSignedUrl(key: string): Promise<string> {
  const command = new GetObjectCommand({
    Bucket: config.aws_media_bucket,
    Key: key
  });

  const signedUrl = await getSignedUrl(s3Client, command, {
    expiresIn: 60 * 5 // 5 minutes
  });

  return signedUrl;
}

// Generates an AWS signed URL for uploading objects
export async function getPutSignedUrl(key: string): Promise<string> {
  const command = new PutObjectCommand({
    Bucket: config.aws_media_bucket,
    Key: key
  });

  const signedUrl = await getSignedUrl(s3Client, command, {
    expiresIn: 60 * 5 // 5 minutes
  });

  return signedUrl;
}