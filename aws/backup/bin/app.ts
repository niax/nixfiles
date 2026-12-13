import { App } from 'aws-cdk-lib';
import { BackupStack } from '../lib/backup-stack';

const app = new App();
new BackupStack(app, 'Backup', {
  env: { account: process.env.CDK_DEFAULT_ACCOUNT, region: 'us-east-2' },
});
