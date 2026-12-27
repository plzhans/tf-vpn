import os
from dataclasses import dataclass, field
from pathlib import Path
from typing import Optional

import boto3


# terraform/accounts/regions.hcl short_code 규칙: ap-northeast-2 → apne2
_DIRECTIONS = {
    "north": "n", "south": "s", "east": "e", "west": "w", "central": "c",
    "northeast": "ne", "southeast": "se", "northwest": "nw", "southwest": "sw",
}


def short_code(region):
    geo, direction, number = region.split("-")
    return geo + _DIRECTIONS[direction] + number


def peers_dir():
    """temp/ 는 git 제외라 개인키가 커밋되지 않는다"""
    return Path(os.environ.get("HVPN_PEERS_DIR") or "temp/peers").expanduser()


def load_dotenv(path=".env"):
    p = Path(path)
    if not p.is_file():
        return None
    for line in p.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.removeprefix("export ").split("=", 1)
        key, value = key.strip(), value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
            value = value[1:-1]
        os.environ.setdefault(key, value)
    return p.resolve()


class RequiredError(Exception):
    pass


def pick(cli, env_key, question, default=None, non_interactive=False):
    if cli:
        return cli
    if os.environ.get(env_key):
        return os.environ[env_key]
    if non_interactive:
        if default is None:
            raise RequiredError("%s is required (option or environment variable %s)" % (question, env_key))
        return default
    # 늦게 불러야 테스트 / --help 가 typer 없이도 된다
    import typer

    return typer.prompt(question, default=default).strip()


@dataclass
class Settings:
    """값은 처음 쓸 때 정한다 (--help 는 묻지 않게)"""

    profile: Optional[str] = None
    prefix_option: Optional[str] = None
    env_option: Optional[str] = None
    main_region_option: Optional[str] = None
    non_interactive: bool = False
    _session: Optional[boto3.Session] = field(default=None, repr=False)
    _values: dict = field(default_factory=dict, repr=False)

    def _value(self, name, cli, env_key, question, default):
        if name not in self._values:
            self._values[name] = pick(cli, env_key, question, default, self.non_interactive)
        return self._values[name]

    @property
    def prefix(self):
        return self._value("prefix", self.prefix_option, "PREFIX", "Prefix", "HVPN").upper()

    @property
    def env(self):
        return self._value("env", self.env_option, "ENV", "Environment", "PRD").upper()

    @property
    def aws_main_region(self):
        return self._value("main_region", self.main_region_option, "AWS_MAIN_REGION", "Main region", "ap-south-1")

    @property
    def name_prefix(self):
        # env.hcl name_prefix 와 같은 규칙
        return "%s-%s" % (self.prefix, self.env)

    @property
    def cp_path(self):
        # ssm-parameter/conf.hcl cp_path 와 같은 규칙
        return "/%s/CP" % self.name_prefix

    @property
    def wireguard_path(self):
        # ssm-parameter/conf.hcl path 와 같은 규칙
        return "%s/WIREGUARD" % self.cp_path

    def endpoints_path(self, region):
        # 노드가 wg-quick@wg0 이 떠 있는 동안 <이 경로>/<인스턴스 ID> = 공인 IP 를 쓴다 (catalog/stacks/vpn-node endpoint_path)
        return "%s/ENDPOINTS/%s" % (self.wireguard_path, region)

    def node_asg(self, region):
        # vpn-node 모듈의 ASG 이름. 노드 인스턴스에 aws:autoscaling:groupName 으로 붙는다 (Name 은 노드마다 인스턴스 ID 가 붙어 다르다)
        return "%s-EC2-EGRESS-%s-ASG" % (self.name_prefix, short_code(region).upper())

    def session(self):
        if self._session is None:
            self._session = boto3.Session(profile_name=self.profile)
        return self._session

    def client(self, service, region=None):
        return self.session().client(service, region_name=region or self.aws_main_region)
