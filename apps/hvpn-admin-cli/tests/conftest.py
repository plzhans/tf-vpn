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
# terraform (prd/ssm-parameter CONFIG/NODES) 이 기록하는 노드 접속 정보
NODES = {
    "ap-south-1": {"port": 51820, "tunnel_cidr": "10.65.100.0/24", "dns": "10.0.0.2", "allowed_ips": "0.0.0.0/0, ::/0"},
    "ap-northeast-1": {"port": 51820, "tunnel_cidr": "10.66.100.0/24", "dns": "10.66.0.2", "allowed_ips": "0.0.0.0/0, ::/0"},
}


_instances = itertools.count(1)


def launch_node(prefix, region):
    """WireGuard 가 뜬 노드처럼 wg-sync 가 쓰는 등록 (ENDPOINTS/<리전>/<인스턴스 ID> = 공인 IP). 공인 IP 를 돌려준다"""
    n = next(_instances)
    ip = "203.0.113.%d" % n
    boto3.client("ssm", region_name="ap-south-1").put_parameter(
        Name="/%s/CP/WIREGUARD/ENDPOINTS/%s/i-%017x" % (prefix, region, n), Value=ip, Type="String"
    )
    return ip


def stop_nodes(prefix, region):
    """노드가 꺼질 때 node_deregister 함수가 하는 일"""
    ssm = boto3.client("ssm", region_name="ap-south-1")
    names = [p["Name"] for p in ssm.get_parameters_by_path(Path="/%s/CP/WIREGUARD/ENDPOINTS/%s" % (prefix, region))["Parameters"]]
    if names:
        ssm.delete_parameters(Names=names)


def deploy(ssm, prefix, regions=("ap-northeast-1", "ap-south-1"), server_pub=SERVER_PUB, nodes=True):
    base = "/%s/CP/WIREGUARD" % prefix
    ssm.put_parameter(Name=base + "/CONFIG/DEFAULT-REGION", Value="ap-south-1", Type="String")
    ssm.put_parameter(Name=base + "/SERVER/PUBLIC-KEY", Value=server_pub, Type="String")
    ips = {}
    for r in regions:
        ssm.put_parameter(Name=base + "/CONFIG/NODES/" + r, Value=json.dumps(NODES[r]), Type="String")
        if nodes:
            ips[r] = launch_node(prefix, r)
    return ips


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
def node_ips():
    return {}


@pytest.fixture
def ssm(node_ips):
    c = boto3.client("ssm", region_name="ap-south-1")
    node_ips.update(deploy(c, "HVPN-PRD"))
    return c


@pytest.fixture
def fake_keygen():
    n = itertools.count()
    return lambda: ("priv%d" % (i := next(n)), "%043d=" % i)


@pytest.fixture
def repo(tmp_path, monkeypatch):
    (tmp_path / "terraform" / "accounts").mkdir(parents=True)
    (tmp_path / "terraform" / "accounts" / "root.hcl").write_text("")
    (tmp_path / ".gitignore").write_text("keys/\n")
    subprocess.run(["git", "init", "-q", str(tmp_path)], check=True)
    monkeypatch.chdir(tmp_path)
    return tmp_path
