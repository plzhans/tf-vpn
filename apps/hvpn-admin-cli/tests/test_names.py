import re
from pathlib import Path

from hvpn_admin.settings import Settings, short_code

ACCOUNTS = Path(__file__).resolve().parents[3] / "terraform" / "accounts"


def test_short_code_matches_regions_hcl():
    # 숏코드는 terraform 이 정한다 (accounts/regions.hcl). CLI 규칙이 어긋나면 Run Command 대상을 못 찾는다
    text = (ACCOUNTS / "regions.hcl").read_text()
    table = dict(re.findall(r'"([a-z0-9-]+)"\s*=\s*\{\s*short_code\s*=\s*"([a-z0-9]+)"', text))
    assert table
    for region, code in table.items():
        assert short_code(region) == code, region


def test_node_asg():
    s = Settings(prefix_option="hvpn", env_option="prd")
    assert s.node_asg("ap-south-1") == "HVPN-PRD-EC2-EGRESS-APS1-ASG"
    assert s.node_asg("ap-northeast-2") == "HVPN-PRD-EC2-EGRESS-APNE2-ASG"
