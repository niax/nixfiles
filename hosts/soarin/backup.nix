{
  config,
  lib,
  pkgs,
  ...
}:

# restic backups of soarin's storage pool to S3.
let
  sopsFile = ../../secrets/soarin.yaml;
  # Created by BackupStack in aws/backup/lib/backup-stack.ts (nix run .#backup).
  bucket = "soarin-backup-778925373815";

  # rclone (AWS SDK) honours credential_process; restic's own S3 backend doesn't.
  awsConfig = pkgs.writeText "restic-aws-config" ''
    [default]
    credential_process = ${config.niax.rolesanywhere.credentialProcess}
  '';

  s3Repo = {
    repository = "rclone:s3:${bucket}/soarin";
    passwordFile = config.sops.secrets.restic_s3_password.path;
    rcloneConfig = {
      type = "s3";
      provider = "AWS";
      env_auth = true;
      region = "us-east-2";
      # The role can't create buckets.
      no_check_bucket = true;
    };
  };
in
{
  sops.secrets.restic_s3_password = { inherit sopsFile; };

  niax.rolesanywhere.policyStatements = [
    {
      Effect = "Allow";
      Action = [ "s3:ListBucket" ];
      Resource = "arn:aws:s3:::${bucket}";
    }
    {
      # No DeleteObjectVersion: deletes only leave a delete marker, so the bucket's
      # 90-day noncurrent-version rule is what actually removes data.
      Effect = "Allow";
      Action = [
        "s3:GetObject"
        "s3:PutObject"
        "s3:DeleteObject"
      ];
      Resource = "arn:aws:s3:::${bucket}/*";
    }
  ];

  services.restic.backups = {
    s3 = s3Repo // {
      initialize = true;
      # Just niax's space (~/storage on soarin) for now.
      paths = [ "/srv/niax" ];
      timerConfig = {
        OnCalendar = "03:00";
        RandomizedDelaySec = "1h";
        Persistent = true;
      };
    };

    # Prune monthly rather than after every backup: Glacier IR bills 90 days minimum per
    # object and charges per GB read, so only drop wholly-unused packs and never repack.
    s3-prune = s3Repo // {
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 5"
        "--keep-monthly 12"
        "--max-unused unlimited"
      ];
      timerConfig = {
        OnCalendar = "monthly";
        Persistent = true;
      };
    };
  };

  systemd.services = {
    restic-backups-s3 = {
      environment.AWS_CONFIG_FILE = "${awsConfig}";
      # The AWS SDK runs credential_process via `sh -c`.
      path = [ pkgs.bash ];
      unitConfig.RequiresMountsFor = "/srv";
    };
    restic-backups-s3-prune = {
      environment = {
        AWS_CONFIG_FILE = "${awsConfig}";
        # Share the backup job's cache, so prune doesn't re-read trees from Glacier IR.
        RESTIC_CACHE_DIR = lib.mkForce "/var/cache/restic-backups-s3";
      };
      path = [ pkgs.bash ];
    };
  };
}
