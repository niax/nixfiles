import { CfnOutput, Duration, Stack, type StackProps } from 'aws-cdk-lib';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as rolesanywhere from 'aws-cdk-lib/aws-rolesanywhere';
import type { Construct } from 'constructs';

export interface HostConfig {
  /** Policies attached to the host's role. */
  readonly managedPolicyArns: string[];
  /** Inline IAM policy statements, in their JSON form. */
  readonly policyStatements: Record<string, unknown>[];
  /** Max session length, in seconds. */
  readonly sessionDurationSeconds: number;
}

export interface RolesAnywhereStackProps extends StackProps {
  /** PEM of the offline root CA. */
  readonly rootCert: string;
  /** Hosts keyed by the CN in their certificate. */
  readonly hosts: Record<string, HostConfig>;
}

/** CloudFormation output keys are alphanumeric only; modules/nixos/rolesanywhere.nix mirrors this. */
const outputKey = (name: string) => name.replace(/[^A-Za-z0-9]/g, '');

export class RolesAnywhereStack extends Stack {
  constructor(scope: Construct, id: string, props: RolesAnywhereStackProps) {
    super(scope, id, props);

    const trustAnchor = new rolesanywhere.CfnTrustAnchor(this, 'TrustAnchor', {
      name: 'homelab-root',
      enabled: true,
      source: {
        sourceType: 'CERTIFICATE_BUNDLE',
        sourceData: { x509CertificateData: props.rootCert },
      },
    });
    new CfnOutput(this, 'TrustAnchorArn', { value: trustAnchor.attrTrustAnchorArn });

    const seenKeys = new Map<string, string>();
    for (const [cn, host] of Object.entries(props.hosts)) {
      const key = outputKey(cn);
      if (seenKeys.has(key)) {
        throw new Error(`hosts ${seenKeys.get(key)} and ${cn} both map to output key ${key}`);
      }
      seenKeys.set(key, cn);

      // Only certificates issued under this trust anchor with CN=<host> may assume the role.
      const conditions = {
        StringEquals: { 'aws:PrincipalTag/x509Subject/CN': cn },
        ArnEquals: { 'aws:SourceArn': trustAnchor.attrTrustAnchorArn },
      };
      const principal = new iam.ServicePrincipal('rolesanywhere.amazonaws.com');

      const role = new iam.Role(this, `${cn}Role`, {
        roleName: `rolesanywhere-${cn}`,
        assumedBy: principal.withConditions(conditions).withSessionTags(),
        // Keep the role's limit at least as long as the profile's sessions (IAM minimum is 1h).
        maxSessionDuration: Duration.seconds(Math.max(3600, host.sessionDurationSeconds)),
        managedPolicies: host.managedPolicyArns.map((arn, i) =>
          iam.ManagedPolicy.fromManagedPolicyArn(this, `${cn}Policy${i}`, arn)),
      });
      for (const statement of host.policyStatements) {
        role.addToPolicy(iam.PolicyStatement.fromJson(statement));
      }
      role.assumeRolePolicy!.addStatements(new iam.PolicyStatement({
        actions: ['sts:SetSourceIdentity'],
        principals: [principal],
        conditions,
      }));

      const profile = new rolesanywhere.CfnProfile(this, `${cn}Profile`, {
        name: cn,
        enabled: true,
        roleArns: [role.roleArn],
        durationSeconds: host.sessionDurationSeconds,
      });

      new CfnOutput(this, `${key}RoleArn`, { value: role.roleArn });
      new CfnOutput(this, `${key}ProfileArn`, { value: profile.attrProfileArn });
    }
  }
}
