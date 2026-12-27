import json

import pytest

from hvpn_admin import peers
from conftest import BASE, CP


@pytest.fixture
def st(ssm):
    return peers.PeerStore(ssm, BASE, CP)


def value(ssm, name):
    return ssm.get_parameter(Name=name, WithDecryption=True)["Parameter"]["Value"]


def names(ssm):
    pages = ssm.get_paginator("get_parameters_by_path").paginate(Path=CP, Recursive=True)
    skip = ("/CONFIG/", "/SERVER/", "/SEQ/", "/ENDPOINTS/")
    return sorted(p["Name"] for page in pages for p in page["Parameters"] if not any(k in p["Name"] for k in skip))


def device_params(uid, did, region="ap-south-1", host=2):
    return sorted([
        CP + "/USERS/%d/DEVICES/%d" % (uid, did),
        BASE + "/HOSTS/%s/%d" % (region, host),
        BASE + "/CLIENTS/%d/%d/PRIVATE-KEY" % (uid, did),
        BASE + "/PEERS/%s/%d/%d" % (region, uid, did),
    ])


def user_params(uid, username):
    return [CP + "/USERS/%d" % uid, CP + "/USERS/BY-USERNAME/%s" % username]


def test_config(st):
    assert st.config() == (["ap-northeast-1", "ap-south-1"], "ap-south-1")


def test_config_missing(st, ssm):
    ssm.delete_parameter(Name=BASE + "/CONFIG/DEFAULT-REGION")
    with pytest.raises(peers.PeerError, match="deploy first"):
        st.config()


def test_config_no_nodes_means_no_regions(st, ssm, fake_keygen):
    for r in ("ap-northeast-1", "ap-south-1"):
        ssm.delete_parameter(Name=BASE + "/CONFIG/NODES/" + r)
    with pytest.raises(peers.PeerError, match="enabled: none"):
        st.add("alice", keygen=fake_keygen)


def test_add_issues_ids(st, ssm, fake_keygen):
    p = st.add("alice", keygen=fake_keygen)
    assert (p["user_id"], p["device_id"], p["device"], p["new_user"]) == (1, 1, "device-1", True)
    assert p["region"] == "ap-south-1" and p["host"] == 2 and p["private_key"] == "priv0"
    assert names(ssm) == sorted(device_params(1, 1) + user_params(1, "alice"))
    assert json.loads(value(ssm, CP + "/USERS/1")) == {"username": "alice"}
    assert value(ssm, CP + "/USERS/BY-USERNAME/alice") == "1"
    assert json.loads(value(ssm, CP + "/USERS/1/DEVICES/1")) == {"name": "device-1"}
    assert value(ssm, BASE + "/HOSTS/ap-south-1/2") == "1/1"
    assert json.loads(value(ssm, BASE + "/PEERS/ap-south-1/1/1")) == {"public_key": p["public_key"], "host": 2}


def tags(ssm, name):
    found = ssm.list_tags_for_resource(ResourceType="Parameter", ResourceId=name)["TagList"]
    return {t["Key"]: t["Value"] for t in found}


def test_created_parameters_tagged(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.add("alice", keygen=fake_keygen)
    for name in names(ssm) + [CP + "/SEQ/USERS", CP + "/SEQ/DEVICES"]:
        assert tags(ssm, name) == {"ManagedBy": "Application", "CreatedBy": "hvpn-admin-cli"}, name


def test_rotate_keeps_tags_and_tags_missing_key(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    key = BASE + "/CLIENTS/1/1/PRIVATE-KEY"
    for missing in (False, True):
        if missing:
            ssm.delete_parameter(Name=key)
        st.rotate(st.targets("alice")[1][0], keygen=fake_keygen)
        assert tags(ssm, key) == {"ManagedBy": "Application", "CreatedBy": "hvpn-admin-cli"}


def test_second_device_same_user(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    p = st.add("alice", region="ap-northeast-1", keygen=fake_keygen)
    assert (p["user_id"], p["device_id"], p["new_user"]) == (1, 2, False)
    assert st.add("bob", keygen=fake_keygen)["user_id"] == 2


def test_private_key_only_in_clients(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    key = BASE + "/CLIENTS/1/1/PRIVATE-KEY"
    p = ssm.get_parameter(Name=key, WithDecryption=True)["Parameter"]
    assert p["Type"] == "SecureString" and p["Value"] == "priv0"
    assert st.private_key(1, 1) == "priv0"
    for n in names(ssm):
        if n != key:
            assert "priv" not in value(ssm, n)


def test_private_key_missing(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    ssm.delete_parameter(Name=BASE + "/CLIENTS/1/1/PRIVATE-KEY")
    with pytest.raises(peers.PeerError, match="--from"):
        st.private_key(1, 1)


def test_ids_not_reused(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.remove("alice")
    p = st.add("alice", keygen=fake_keygen)
    assert (p["user_id"], p["device_id"]) == (2, 2)


def test_hosts_per_region(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    assert st.add("bob", region="ap-northeast-1", keygen=fake_keygen)["host"] == 2
    assert st.add("carol", keygen=fake_keygen)["host"] == 3


def test_region_not_enabled(st, fake_keygen):
    with pytest.raises(peers.PeerError, match="region not enabled: eu-west-1"):
        st.add("alice", region="eu-west-1", keygen=fake_keygen)


def test_plan_writes_nothing(st, ssm, fake_keygen):
    p = st.plan("alice")
    assert (p["host"], p["region"], p["user_id"]) == (2, "ap-south-1", None)
    assert names(ssm) == []
    st.add("alice", keygen=fake_keygen)
    assert st.plan("alice")["user_id"] == 1


def test_concurrent_reservation_skips_taken_host(st, ssm, fake_keygen):
    # 목록을 읽은 뒤 다른 실행이 2 를 예약한 상황
    st.reservations = lambda: {}
    ssm.put_parameter(Name=BASE + "/HOSTS/ap-south-1/2", Value="9/9", Type="String")
    assert st.add("alice", keygen=fake_keygen)["host"] == 3
    assert value(ssm, BASE + "/HOSTS/ap-south-1/2") == "9/9"


def test_concurrent_username_joins_existing(st, ssm, fake_keygen):
    # 목록을 읽은 뒤 다른 실행이 같은 username 을 만든 상황
    other = st.add("alice", keygen=fake_keygen)
    real = st.directory
    st.directory = lambda: peers.Directory({}, {}, real().devices)
    p = st.add("alice", keygen=fake_keygen)
    st.directory = real
    assert p["user_id"] == other["user_id"]
    assert CP + "/USERS/2" not in names(ssm)


def test_failure_rolls_back_in_reverse(st, ssm, fake_keygen):
    ssm.put_parameter(Name=BASE + "/PEERS/ap-south-1/1/1", Value='{"public_key":"x","host":9}', Type="String")
    with pytest.raises(peers.PeerError, match="peer already exists"):
        st.add("alice", keygen=fake_keygen)
    assert names(ssm) == [BASE + "/PEERS/ap-south-1/1/1"]


def test_failure_keeps_existing_user(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    ssm.put_parameter(Name=BASE + "/PEERS/ap-south-1/1/2", Value='{"public_key":"x","host":9}', Type="String")
    with pytest.raises(peers.PeerError):
        st.add("alice", keygen=fake_keygen)
    assert CP + "/USERS/1" in names(ssm) and CP + "/USERS/1/DEVICES/2" not in names(ssm)


def test_explicit_host(st, fake_keygen):
    assert st.add("alice", host=10, keygen=fake_keygen)["host"] == 10
    with pytest.raises(peers.PeerError, match="already in use"):
        st.add("bob", host=10, keygen=fake_keygen)
    with pytest.raises(peers.PeerError, match="2-254"):
        st.add("bob", host=255, keygen=fake_keygen)


def test_invalid_username(st, fake_keygen):
    with pytest.raises(peers.PeerError, match="username may only"):
        st.add("a b", keygen=fake_keygen)


def test_remove_device_keeps_user(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.add("alice", keygen=fake_keygen)
    removed = st.remove(did=1)
    assert [(d.user_id, d.id, d.name) for d in removed] == [(1, 1, "device-1")]
    assert names(ssm) == sorted(device_params(1, 2, host=3) + user_params(1, "alice"))
    st.remove(did=2)
    assert names(ssm) == sorted(user_params(1, "alice"))
    assert st.add("alice", keygen=fake_keygen)["user_id"] == 1


def test_remove_order(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.add("alice", region="ap-northeast-1", keygen=fake_keygen)
    _, order = st.removal("alice")
    assert order == [
        BASE + "/PEERS/ap-south-1/1/1",
        BASE + "/CLIENTS/1/1/PRIVATE-KEY",
        BASE + "/HOSTS/ap-south-1/2",
        CP + "/USERS/1/DEVICES/1",
        BASE + "/PEERS/ap-northeast-1/1/2",
        BASE + "/CLIENTS/1/2/PRIVATE-KEY",
        BASE + "/HOSTS/ap-northeast-1/2",
        CP + "/USERS/1/DEVICES/2",
        CP + "/USERS/BY-USERNAME/alice",
        CP + "/USERS/1",
    ]
    st.remove(uid=1)
    assert names(ssm) == []


def test_remove_device_of_other_user(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.add("bob", keygen=fake_keygen)
    with pytest.raises(peers.PeerError, match="not a device of alice"):
        st.remove("alice", did=2)


def test_remove_keeps_others_reservation(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    ssm.put_parameter(Name=BASE + "/HOSTS/ap-south-1/2", Value="9/9", Type="String", Overwrite=True)
    st.remove("alice")
    assert value(ssm, BASE + "/HOSTS/ap-south-1/2") == "9/9"


def test_remove_missing(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    with pytest.raises(peers.PeerError, match="no such user"):
        st.remove("bob")
    with pytest.raises(peers.PeerError, match="no such device"):
        st.remove(did=9)


def test_stale_and_gc(st, ssm, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    keep = names(ssm)
    for n, v, t in [
        ("/HOSTS/ap-south-1/9", "1/7", "String"),
        ("/CLIENTS/1/7/PRIVATE-KEY", "k", "SecureString"),
        ("/USERS/1/DEVICES/7", '{"name":"device-7"}', "String"),
        ("/USERS/5", '{"username":"ghost"}', "String"),
        ("/USERS/BY-USERNAME/nobody", "6", "String"),
    ]:
        ssm.put_parameter(Name=(CP if n.startswith("/USERS") else BASE) + n, Value=v, Type=t)
    stale = [n for n, _ in st.stale()]
    assert stale == [(CP if n.startswith("/USERS") else BASE) + n for n in (
        "/CLIENTS/1/7/PRIVATE-KEY",
        "/HOSTS/ap-south-1/9",
        "/USERS/1/DEVICES/7",
        "/USERS/BY-USERNAME/nobody",
        "/USERS/5",
    )]
    st.gc()
    assert st.stale() == [] and names(ssm) == keep


def test_user_without_devices_not_stale(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.remove(did=1)
    assert st.stale() == []


def test_invalid_value_skipped(st, ssm):
    ssm.put_parameter(Name=BASE + "/PEERS/ap-south-1/x/y", Value="not json", Type="String")
    assert st.peers() == []


def test_list_rows(st, fake_keygen):
    st.add("alice", keygen=fake_keygen)
    st.add("alice", region="ap-northeast-1", keygen=fake_keygen)
    rows = peers.group(st.peers(), st.directory())
    assert [(r["user_id"], r["username"], r["device_id"], r["device"], r["regions"]) for r in rows] == [
        (1, "alice", 1, "device-1", ["ap-south-1"]),
        (1, "alice", 2, "device-2", ["ap-northeast-1"]),
    ]


def test_many_peers_paginated(st, fake_keygen):
    # get_parameters_by_path 는 페이지당 10개
    for i in range(12):
        st.add("u%d" % i, keygen=fake_keygen)
    assert len(st.peers()) == 12
    assert st.add("last", keygen=fake_keygen)["host"] == 14
