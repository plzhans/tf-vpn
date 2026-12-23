import itertools
import subprocess

import boto3
import pytest
from moto import mock_aws

import json

from hvpn_admin.keys import keypair

CP = "/HVPN-PRD/CP"
BASE = CP + "/WIREGUARD"
SERVER_PRIV, SERVER_PUB = keypair()
# terraform (ssm-parameter ssm_vpn_node.hcl) 이 기록하는 노드 접속 정보
NODES = {
    "ap-south-1": {"endpoint": "aps1-001.hvpn.example.com", "port": 51820, "tunnel_cidr": "10.65.100.0/24", "dns": "10.0.0.2", "allowed_ips": "0.0.0.0/0, ::/0"},
    "ap-northeast-1": {"endpoint": "apne1-001.hvpn.example.com", "port": 51820, "tunnel_cidr": "10.66.100.0/24", "dns": "10.66.0.2", "allowed_ips": "0.0.0.0/0, ::/0"},
}


def deploy(ssm, prefix, regions=("ap-northeast-1", "ap-south-1"), server_pub=SERVER_PUB):
    base = "/%s/CP/WIREGUARD" % prefix
    ssm.put_parameter(Name=base + "/CONFIG/REGIONS", Value=",".join(regions), Type="StringList")
    ssm.put_parameter(Name=base + "/CONFIG/DEFAULT-REGION", Value="ap-south-1", Type="String")
    ssm.put_parameter(Name=base + "/SERVER/PUBLIC-KEY", Value=server_pub, Type="String")
    for r in regions:
        ssm.put_parameter(Name=base + "/CONFIG/NODES/" + r, Value=json.dumps(NODES[r]), Type="String")


@pytest.fixture(autouse=True)
def aws(monkeypatch, tmp_path_factory):
    # 실제 계정에 닿지 않게
    for k in ("AWS_PROFILE", "AWS_DEFAULT_PROFILE", "PREFIX", "ENV", "AWS_MAIN_REGION"):
        monkeypatch.delenv(k, raising=False)
    hvpn = tmp_path_factory.mktemp("hvpn")
    monkeypatch.setenv("HVPN_PEERS_DIR", str(hvpn / "peers"))
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    # 없으면 묻는다. 묻는 경로를 보는 테스트는 no_env
    monkeypatch.setenv("PREFIX", "HVPN")
    monkeypatch.setenv("ENV", "PRD")
    monkeypatch.setenv("AWS_MAIN_REGION", "ap-south-1")
    monkeypatch.setenv("AWS_REGION", "ap-south-1")
    monkeypatch.setenv("AWS_DEFAULT_REGION", "ap-south-1")
    with mock_aws():
        yield


@pytest.fixture
def no_env(monkeypatch):
    for k in ("PREFIX", "ENV", "AWS_MAIN_REGION"):
        monkeypatch.delenv(k, raising=False)


@pytest.fixture
def ssm():
    c = boto3.client("ssm", region_name="ap-south-1")
    deploy(c, "HVPN-PRD")
    return c


@pytest.fixture
def fake_keygen():
    n = itertools.count()
    return lambda: ("priv%d" % (i := next(n)), "%043d=" % i)


@pytest.fixture
def repo(tmp_path, monkeypatch):
    (tmp_path / "terraform").mkdir()
    (tmp_path / "terraform" / "com.hcl").write_text(
        'locals {\n  aws_regions = {\n'
        '    "ap-south-1"     = { short_code = "aps1", number = 0 }\n'
        '    "ap-northeast-1" = { short_code = "apne1", number = 1 }\n'
        "  }\n}\n"
    )
    (tmp_path / ".gitignore").write_text("keys/\n")
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)
    monkeypatch.chdir(tmp_path)
    return tmp_path
