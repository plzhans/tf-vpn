import re
from pathlib import Path

from hvpn_admin.settings import Settings, short_code

COM_HCL = Path(__file__).resolve().parents[3] / "terraform" / "com.hcl"


def test_short_code_matches_com_hcl():
    # 숏코드는 terraform 이 정한다. CLI 규칙이 표와 어긋나면 Run Command 대상을 못 찾는다
    table = dict(re.findall(r'"([a-z]+-[a-z]+-\d)"\s*=\s*\{\s*short_code\s*=\s*"([a-z0-9]+)"', COM_HCL.read_text()))
    assert table
    for region, code in table.items():
        assert short_code(region) == code, region


def test_node_name():
    s = Settings(prefix_option="hvpn", env_option="prd")
    assert s.node_name("ap-south-1") == "HVPN-PRD-EC2-EGRESS-APS1-001"
    assert s.node_name("ap-northeast-2") == "HVPN-PRD-EC2-EGRESS-APNE2-001"
