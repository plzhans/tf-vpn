from botocore.exceptions import BotoCoreError, ClientError


def apply_now(settings, regions):
    """실패는 raise 하지 않는다: 노드가 5분마다 직접 읽는다"""
    out = {}
    for r in sorted(set(regions)):
        try:
            resp = settings.client("ssm", r).send_command(
                Targets=[{"Key": "tag:aws:autoscaling:groupName", "Values": [settings.node_asg(r)]}],
                DocumentName="AWS-RunShellScript",
                Parameters={"commands": ["systemctl start wg-sync.service"]},
                Comment="hvpn-admin: apply peers",
                TimeoutSeconds=60,
            )
            out[r] = resp["Command"]["CommandId"]
        except (ClientError, BotoCoreError) as e:
            out[r] = "failed: %s" % e
    return out
