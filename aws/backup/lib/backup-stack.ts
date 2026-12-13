import { Duration, RemovalPolicy, Stack, type StackProps } from 'aws-cdk-lib';
import * as s3 from 'aws-cdk-lib/aws-s3';
import type { Construct } from 'constructs';

/** Offsite restic repository for soarin; hosts/soarin/backup.nix hardcodes the same name. */
export class BackupStack extends Stack {
  constructor(scope: Construct, id: string, props?: StackProps) {
    super(scope, id, props);

    new s3.Bucket(this, 'SoarinBackup', {
      bucketName: `soarin-backup-${this.account}`,
      versioned: true,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      enforceSSL: true,
      removalPolicy: RemovalPolicy.RETAIN,
      lifecycleRules: [
        {
          // Deleted/overwritten objects stay recoverable this long; current objects are never touched.
          noncurrentVersionExpiration: Duration.days(90),
          expiredObjectDeleteMarker: true,
          abortIncompleteMultipartUploadAfter: Duration.days(7),
        },
        {
          // restic packs only (repository path from hosts/soarin/backup.nix); its index,
          // snapshots and locks stay in Standard.
          prefix: 'soarin/data/',
          transitions: [
            {
              storageClass: s3.StorageClass.GLACIER_INSTANT_RETRIEVAL,
              transitionAfter: Duration.days(1),
            },
          ],
        },
      ],
    });
  }
}
