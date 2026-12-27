import json
import re
from dataclasses import dataclass, field

from botocore.exceptions import ClientError

from hvpn_admin.keys import keypair

NAME = re.compile(r"^[A-Za-z0-9_.-]+$")
# .0 네트워크, .1 서버, .255 브로드캐스트
HOSTS = range(2, 255)
TAGS = [{"Key": "ManagedBy", "Value": "Application"}, {"Key": "CreatedBy", "Value": "hvpn-admin-cli"}]


def device_label(did):
    """사람이 붙인 이름은 모호해 형식만. 나중에 바꿀 자리로 값에 둔다"""
    return "device-%d" % did


class PeerError(Exception):
    pass


@dataclass
class Peer:
    region: str
    user_id: int
    device_id: int
    public_key: str
    host: int
    name: str


@dataclass
class Device:
    user_id: int
    id: int
    name: str
    username: str
    peers: list = field(default_factory=list)


@dataclass
class Directory:
    users: dict
    by_username: dict
    devices: dict


class PeerStore:
    """SSM 파라미터 (경로는 ssm-parameter/conf.hcl 과 같다). 경로에는 번호만, 문자열은 값과 BY-* 색인에만 둔다

    사용자 (users = /<name prefix>/CP). WireGuard 를 모른다
      SEQ/USERS, SEQ/DEVICES                     번호 발급 (파라미터 버전 = 다음 번호, 지운 번호를 다시 쓰지 않는다)
      USERS/<user id>                            {"username"}
      USERS/BY-USERNAME/<username>               "<user id>"
      USERS/<user id>/DEVICES/<device id>        {"name": "device-<device id>"}
    WireGuard (base = users/WIREGUARD). id 로 사용자 / 기기를 가리킨다
      HOSTS/<리전>/<host>                        "<user id>/<device id>"  번호 예약
      CLIENTS/<user id>/<device id>/PRIVATE-KEY  기기 개인키 (SecureString). 노드는 못 읽는다
      PEERS/<리전>/<user id>/<device id>         {"public_key", "host"}  노드가 읽는다

    만드는 순서는 위에서 아래, 지우는 순서는 그 반대 (PEERS 를 먼저 지워 노드가 먼저 끊는다).
    색인 / 예약은 덮어쓰기 없이 만들어서, 동시에 실행해도 먼저 만든 쪽만 갖는다
    """

    def __init__(self, ssm, base, users):
        self.ssm = ssm
        self.base = base
        self.users = users

    def _scan(self, kind, base=None):
        pages = self.ssm.get_paginator("get_parameters_by_path").paginate(
            Path="%s/%s" % (base or self.base, kind), Recursive=True
        )
        for page in pages:
            yield from page["Parameters"]

    def _put(self, name, value, type="String"):
        try:
            self.ssm.put_parameter(Name=name, Value=value, Type=type, Overwrite=False, Tags=TAGS)
            return True
        except ClientError as e:
            if e.response["Error"]["Code"] == "ParameterAlreadyExists":
                return False
            raise

    def _delete(self, names):
        names = list(names)
        # delete_parameters 는 한 번에 10개까지
        for i in range(0, len(names), 10):
            self.ssm.delete_parameters(Names=names[i : i + 10])

    def _next(self, kind):
        # 버전 = 번호. 덮어쓸 때마다 SSM 이 원자적으로 올린다
        name = "%s/SEQ/%s" % (self.users, kind)
        n = self.ssm.put_parameter(Name=name, Value=kind, Type="String", Overwrite=True)["Version"]
        # Overwrite 와 Tags 는 같이 못 쓴다
        if n == 1:
            self.ssm.add_tags_to_resource(ResourceType="Parameter", ResourceId=name, Tags=TAGS)
        return n

    def _user_name(self, uid):
        return "%s/USERS/%d" % (self.users, uid)

    def _username_name(self, username):
        return "%s/USERS/BY-USERNAME/%s" % (self.users, username)

    def _device_name(self, uid, did):
        return "%s/USERS/%d/DEVICES/%d" % (self.users, uid, did)

    def _host_name(self, region, host):
        return "%s/HOSTS/%s/%d" % (self.base, region, host)

    def _key_name(self, uid, did):
        return "%s/CLIENTS/%d/%d/PRIVATE-KEY" % (self.base, uid, did)

    def _peer_name(self, region, uid, did):
        return "%s/PEERS/%s/%d/%d" % (self.base, region, uid, did)

    def directory(self):
        users, by_username, devices = {}, {}, {}
        for p in self._scan("USERS", self.users):
            parts = p["Name"][len(self.users) + len("/USERS/") :].split("/")
            try:
                if parts[0] == "BY-USERNAME" and len(parts) == 2:
                    by_username[parts[1]] = int(p["Value"])
                elif len(parts) == 1:
                    users[int(parts[0])] = json.loads(p["Value"])["username"]
                elif len(parts) == 3 and parts[1] == "DEVICES":
                    devices[(int(parts[0]), int(parts[2]))] = json.loads(p["Value"])["name"]
            except (ValueError, KeyError, TypeError):
                continue
        return Directory(users, by_username, devices)

    def peers(self):
        out = []
        for p in self._scan("PEERS"):
            region, uid, did = p["Name"].rsplit("/", 3)[1:]
            try:
                v = json.loads(p["Value"])
                out.append(Peer(region, int(uid), int(did), v["public_key"], int(v["host"]), p["Name"]))
            except (ValueError, KeyError, TypeError):
                # 노드도 이런 값은 건너뛴다
                continue
        return out

    def reservations(self):
        out = {}
        for p in self._scan("HOSTS"):
            region, host = p["Name"].rsplit("/", 2)[1:]
            if host.isdigit():
                out[(region, int(host))] = p["Value"]
        return out

    def keys(self):
        out = set()
        for p in self._scan("CLIENTS"):
            parts = p["Name"].rsplit("/", 3)
            if parts[3] == "PRIVATE-KEY" and parts[1].isdigit() and parts[2].isdigit():
                out.add((int(parts[1]), int(parts[2])))
        return out

    def private_key(self, uid, did):
        try:
            return self.ssm.get_parameter(Name=self._key_name(uid, did), WithDecryption=True)["Parameter"]["Value"]
        except ClientError as e:
            if e.response["Error"]["Code"] == "ParameterNotFound":
                raise PeerError("no stored private key for user #%d device #%d: use --from <earlier .conf>" % (uid, did))
            raise

    def config(self):
        """노드를 켠 리전 = CONFIG/NODES/<리전> 이 있는 리전 (리전 stack 이 노드와 같이 만든다)"""
        name = "%s/CONFIG/DEFAULT-REGION" % self.base
        try:
            default = self.ssm.get_parameter(Name=name)["Parameter"]["Value"]
        except ClientError as e:
            if e.response["Error"]["Code"] == "ParameterNotFound":
                raise PeerError("%s not found: deploy first, or check PREFIX / ENV / AWS_MAIN_REGION (hvpn-admin show)" % name)
            raise
        regions = sorted(p["Name"].rsplit("/", 1)[1] for p in self._scan("CONFIG/NODES"))
        return regions, default

    def node(self, region):
        """terraform ssm-parameter 유닛이 쓴 {port, tunnel_cidr, dns, allowed_ips}"""
        name = "%s/CONFIG/NODES/%s" % (self.base, region)
        try:
            return json.loads(self.ssm.get_parameter(Name=name)["Parameter"]["Value"])
        except ClientError as e:
            if e.response["Error"]["Code"] == "ParameterNotFound":
                raise PeerError("%s not found: enable the node in that region (vpn stack egress) and apply" % name)
            raise

    def server_public_key(self):
        """ssm-parameter apply 뒤 훅이 채운다. 그 전엔 UNSET"""
        name = "%s/SERVER/PUBLIC-KEY" % self.base
        try:
            value = self.ssm.get_parameter(Name=name)["Parameter"]["Value"]
        except ClientError as e:
            if e.response["Error"]["Code"] == "ParameterNotFound":
                raise PeerError("%s not found: apply ssm-parameter first" % name)
            raise
        if value == "UNSET":
            raise PeerError("server public key not set: run scripts/server-public-key.sh (ssm-parameter apply runs it)")
        return value

    def plan(self, username, region=None, host=None):
        if not NAME.match(username):
            raise PeerError("username may only contain letters, digits, _ . -: %s" % username)
        enabled, default = self.config()
        region = region or default
        if region not in enabled:
            raise PeerError("region not enabled: %s (enabled: %s)" % (region, ", ".join(enabled) or "none"))
        d = self.directory()
        uid = d.by_username.get(username)

        peers = self.peers()
        used = {p.host for p in peers if p.region == region}
        used |= {h for r, h in self.reservations() if r == region}
        if host is not None:
            if host not in HOSTS:
                raise PeerError("host must be 2-254: %d" % host)
            if host in used:
                raise PeerError("host %d is already in use" % host)
            candidates = [host]
        else:
            candidates = [h for h in HOSTS if h not in used]
            if not candidates:
                raise PeerError("no free host left (2-254) in %s" % region)
        return {
            "username": username,
            "region": region,
            "user_id": uid,
            "host": candidates[0],
            "candidates": candidates,
        }

    def _create_user(self, username, created):
        uid = self._next("USERS")
        if not self._put(self._user_name(uid), json.dumps({"username": username})):
            raise PeerError("user id #%d already exists (SEQ/USERS behind?)" % uid)
        created.append(self._user_name(uid))
        if self._put(self._username_name(username), str(uid)):
            created.append(self._username_name(username))
            return uid
        # 동시 실행이 username 을 먼저 가졌다: 그쪽 번호를 쓴다
        self._delete([created.pop()])
        return int(self.ssm.get_parameter(Name=self._username_name(username))["Parameter"]["Value"])

    def add(self, username, region=None, host=None, keygen=keypair):
        p = self.plan(username, region, host)
        region = p["region"]
        created = []
        try:
            uid = p["user_id"]
            new_user = uid is None
            if new_user:
                uid = self._create_user(username, created)

            did = self._next("DEVICES")
            if not self._put(self._device_name(uid, did), json.dumps({"name": device_label(did)})):
                raise PeerError("device id #%d already exists (SEQ/DEVICES behind?)" % did)
            created.append(self._device_name(uid, did))

            # 목록을 읽은 뒤 다른 실행이 번호를 가져갔으면 다음 번호
            owner = "%d/%d" % (uid, did)
            for h in p["candidates"]:
                if self._put(self._host_name(region, h), owner):
                    created.append(self._host_name(region, h))
                    break
                if host is not None:
                    raise PeerError("host %d is already in use" % host)
            else:
                raise PeerError("no free host left (2-254) in %s" % region)

            priv, pub = keygen()
            if not self._put(self._key_name(uid, did), priv, "SecureString"):
                raise PeerError("private key already exists for user #%d device #%d (see peer gc)" % (uid, did))
            created.append(self._key_name(uid, did))
            if not self._put(self._peer_name(region, uid, did), json.dumps({"public_key": pub, "host": h})):
                raise PeerError("peer already exists for user #%d device #%d" % (uid, did))
        except Exception:
            self._delete(reversed(created))
            raise
        return {
            "username": username,
            "user_id": uid,
            "new_user": new_user,
            "device": device_label(did),
            "device_id": did,
            "region": region,
            "host": h,
            "public_key": pub,
            "private_key": priv,
        }

    def user_id(self, username=None, uid=None, d=None):
        d = d or self.directory()
        if uid is not None:
            if uid not in d.users:
                raise PeerError("no such user: #%d" % uid)
            return uid
        if username not in d.by_username:
            raise PeerError("no such user: %s" % username)
        return d.by_username[username]

    def targets(self, username=None, uid=None, did=None):
        """device id 는 전체에서 유일해 did 만으로 찾는다"""
        d = self.directory()
        if did is not None:
            owners = [u for (u, x) in d.devices if x == did]
            if not owners:
                raise PeerError("no such device: #%d" % did)
            if (username, uid) != (None, None) and self.user_id(username, uid, d) != owners[0]:
                raise PeerError("device #%d is not a device of %s" % (did, username or "#%d" % uid))
            uid = owners[0]
        else:
            uid = self.user_id(username, uid, d)
        username = d.users.get(uid, username)
        peers = self.peers()
        out = []
        for (u, x), name in sorted(d.devices.items()):
            if u == uid and did in (None, x):
                out.append(Device(uid, x, name, username, [p for p in peers if (p.user_id, p.device_id) == (uid, x)]))
        return uid, out

    def _device_params(self, dev, reserved):
        """만든 순서의 역순"""
        owner = "%d/%d" % (dev.user_id, dev.id)
        return (
            [p.name for p in dev.peers]
            + [self._key_name(dev.user_id, dev.id)]
            + [self._host_name(r, h) for (r, h), v in sorted(reserved.items()) if v == owner]
            + [self._device_name(dev.user_id, dev.id)]
        )

    def removal(self, username=None, uid=None, did=None):
        uid, devices = self.targets(username, uid, did)
        reserved = self.reservations()
        names = []
        for dev in devices:
            names += self._device_params(dev, reserved)
        if did is None:
            d = self.directory()
            uname = d.users.get(uid, username)
            names += [self._username_name(uname), self._user_name(uid)]
        return devices, names

    def remove(self, username=None, uid=None, did=None):
        devices, names = self.removal(username, uid, did)
        self._delete(names)
        return devices

    def rotate(self, dev, keygen=keypair):
        """PEERS 는 마지막: 노드가 저장 안 된 키를 받지 않게"""
        if not dev.peers:
            raise PeerError("device #%d has no peer (interrupted add?): remove it, or peer gc" % dev.id)
        key = self._key_name(dev.user_id, dev.id)
        try:
            old = self.ssm.get_parameter(Name=key, WithDecryption=True)["Parameter"]["Value"]
        except ClientError as e:
            if e.response["Error"]["Code"] != "ParameterNotFound":
                raise
            old = None
        priv, pub = keygen()
        write = {"Tags": TAGS} if old is None else {"Overwrite": True}
        self.ssm.put_parameter(Name=key, Value=priv, Type="SecureString", **write)
        try:
            for p in dev.peers:
                self.ssm.put_parameter(Name=p.name, Value=json.dumps({"public_key": pub, "host": p.host}), Type="String", Overwrite=True)
        except Exception:
            if old is None:
                self._delete([key])
            else:
                self.ssm.put_parameter(Name=key, Value=old, Type="SecureString", Overwrite=True)
            raise
        return {"private_key": priv, "public_key": pub}

    def reset(self):
        """remove 와 같은 순서 (PEERS 먼저, 사용자 마지막)"""
        names = [p["Name"] for kind in ("PEERS", "CLIENTS", "HOSTS") for p in self._scan(kind)]
        records = [p["Name"] for p in self._scan("USERS", self.users)]
        names += [n for n in records if "/DEVICES/" in n]
        names += [n for n in records if "/BY-USERNAME/" in n]
        names += [n for n in records if "/DEVICES/" not in n and "/BY-USERNAME/" not in n]
        return names

    def stale(self):
        """지울 순서대로.
        기기 없는 사용자는 정상 (마지막 기기를 지워도 남는다)"""
        d = self.directory()
        peers = self.peers()
        live = {(p.user_id, p.device_id) for p in peers}
        out = []
        for uid, did in sorted(self.keys() - live):
            out.append((self._key_name(uid, did), "key of user #%d device #%d without a peer" % (uid, did)))
        on_peer = {(p.region, p.host, "%d/%d" % (p.user_id, p.device_id)) for p in peers}
        for (r, h), owner in sorted(self.reservations().items()):
            if (r, h, owner) not in on_peer:
                out.append((self._host_name(r, h), "%s host %d (%s) without a peer" % (r, h, owner)))
        for (uid, did), name in sorted(d.devices.items()):
            if (uid, did) not in live or uid not in d.users:
                out.append((self._device_name(uid, did), "device #%d (%s) of user #%d without a peer" % (did, name, uid)))
        for username, uid in sorted(d.by_username.items()):
            if d.users.get(uid) != username:
                out.append((self._username_name(username), "username %s without a user" % username))
        for uid, username in sorted(d.users.items()):
            if d.by_username.get(username) != uid:
                out.append((self._user_name(uid), "user #%d (%s) without its username" % (uid, username)))
        return out

    def gc(self):
        stale = self.stale()
        self._delete(n for n, _ in stale)
        return stale


def group(peers, d):
    rows = {}
    for p in peers:
        row = rows.setdefault(
            (p.user_id, p.device_id),
            {
                "user_id": p.user_id,
                "username": d.users.get(p.user_id, "?"),
                "device_id": p.device_id,
                "device": d.devices.get((p.user_id, p.device_id), "?"),
                "host": p.host,
                "regions": [],
                "public_key": p.public_key,
            },
        )
        row["regions"].append(p.region)
    for row in rows.values():
        row["regions"].sort()
    return sorted(rows.values(), key=lambda r: (r["user_id"], r["device_id"]))
