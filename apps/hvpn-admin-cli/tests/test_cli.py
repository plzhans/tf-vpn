import json
import os
import re
import zipfile

import boto3
import pytest

from typer.testing import CliRunner

from hvpn_admin.app import app
from conftest import BASE, CP, NODES, SERVER_PUB, deploy
from hvpn_admin.keys import public_key

runner = CliRunner()

FULL = ["--region", "ap-south-1", "--no-qr", "--no-push"]


def run(*args, ok=True, input=None):
    r = runner.invoke(app, list(args), input=input)
    assert (r.exit_code == 0) == ok, r.output
    return r


def peer_names(ssm):
    pages = ssm.get_paginator("get_parameters_by_path").paginate(Path=BASE + "/PEERS", Recursive=True)
    return sorted(p["Name"] for page in pages for p in page["Parameters"])


def test_add_list_remove(repo, ssm):
    r = run("peer", "add", "--username", "bob", "--region", "ap-south-1", "--no-qr", "--no-push")
    assert "Added bob (#1) / device-1 (#1)  host 2  region ap-south-1" in r.output and "Saved " in r.output
    run("peer", "add", "--username", "carol", "--region", "ap-northeast-1", "--no-qr", "--no-push")
    out = run("peer", "list").output
    assert re.search(r"^USER ID\s+USERNAME\s+DEVICE ID\s+DEVICE\s+HOST\s+REGIONS\s+PUBLIC KEY", out, re.M)
    assert re.search(r"^1\s+bob\s+1\s+device-1\s+2\s+ap-south-1\s", out, re.M)
    assert re.search(r"^2\s+carol\s+2\s+device-2\s+2\s+ap-northeast-1\s", out, re.M)
    assert "carol" not in run("peer", "list", "--region", "ap-south-1").output
    assert "carol" not in run("peer", "list", "--user-id", "1").output
    r = run("peer", "remove", "--device-id", "1", "--no-push")
    assert "Removed bob (#1) / device-1 (#1)  region ap-south-1" in r.output
    assert peer_names(ssm) == [BASE + "/PEERS/ap-northeast-1/2/2"]
    assert "Users without devices: bob (#1)" in run("peer", "list").output


def test_all_options_no_prompt(repo, ssm):
    r = run("peer", "add", "--username", "bob", *FULL, input="")
    assert "Username" not in r.output and "Added bob (#1)" in r.output


def test_interactive_defaults(repo, ssm):
    r = run("peer", "add", "--no-qr", "--no-push", input="bob\n\n")
    assert "Username" in r.output and "Device" not in r.output
    assert "Region (ap-northeast-1, ap-south-1) [ap-south-1]" in r.output
    assert "Added bob (#1) / device-1 (#1)  host 2  region ap-south-1" in r.output


def test_interactive_only_missing(repo, ssm):
    r = run("peer", "add", "--username", "bob", "--no-qr", "--no-push", input="ap-northeast-1\n")
    assert "Username" not in r.output
    assert "Added bob (#1) / device-1 (#1)  host 2  region ap-northeast-1" in r.output


def test_empty_username_asked_again(repo, ssm):
    r = run("peer", "add", *FULL, input="\nbob\n")
    assert r.output.count("Username") == 2 and "Added bob (#1)" in r.output


def test_region_not_enabled(repo, ssm):
    r = run("peer", "add", "--username", "bob", "--region", "eu-west-1", "--no-qr", "--no-push", ok=False)
    assert "region not enabled" in r.output
    assert peer_names(ssm) == []


def test_missing_config(repo, ssm):
    ssm.delete_parameter(Name=BASE + "/CONFIG/DEFAULT-REGION")
    r = run("peer", "add", "--username", "bob", "--no-qr", "--no-push", ok=False)
    assert "deploy first" in r.output


def test_dry_run_add(repo, ssm):
    r = run("peer", "add", "--username", "bob", "--region", "ap-south-1", "--out", "keys/", "--dry-run")
    assert "Dry run: would add a device to bob (new user)  host 2  region ap-south-1  endpoint aps1-001.hvpn.example.com:51820" in r.output
    assert "PrivateKey" not in r.output and "Apply" not in r.output
    assert peer_names(ssm) == [] and not (repo / "keys").exists()


def test_dry_run_add_still_checks(repo, ssm):
    run("peer", "add", "--username", "bob", *FULL)
    assert "bob (#1)" in run("peer", "add", "--username", "bob", *FULL, "--dry-run").output
    assert "region not enabled" in run("peer", "add", "--username", "bob", "--region", "eu-west-1", "--dry-run", ok=False).output


def test_dry_run_remove(repo, ssm):
    run("peer", "add", "--username", "bob", *FULL)
    r = run("peer", "remove", "--username", "bob", "--dry-run")
    assert "Dry run: would remove bob (#1) and all devices" in r.output
    lines = [l.split()[1] for l in r.output.splitlines() if l.strip().startswith("delete ")]
    assert lines == [BASE + n for n in ("/PEERS/ap-south-1/1/1", "/CLIENTS/1/1/PRIVATE-KEY", "/HOSTS/ap-south-1/2")] + [
        CP + n for n in ("/USERS/1/DEVICES/1", "/USERS/BY-USERNAME/bob", "/USERS/1")
    ]
    assert len(peer_names(ssm)) == 1


def test_prefix_env_default_non_interactive(repo, ssm, no_env):
    r = run("--non-interactive", "show")
    assert "users        /HVPN-PRD/CP/USERS" in r.output and "wireguard    /HVPN-PRD/CP/WIREGUARD" in r.output
    assert "name prefix  HVPN-PRD" in r.output and "main region  ap-south-1" in r.output


def test_prefix_env_asked(repo, ssm, no_env):
    r = run("show", input="me\ndev\n\n")
    assert "name prefix  ME-DEV" in r.output


def test_dotenv_of_current_folder(repo, ssm, no_env):
    deploy(ssm, "ME-DEV", regions=("ap-south-1",))
    (repo / ".env").write_text("# comment\nPREFIX=me\nexport ENV=\"dev\"\nAWS_MAIN_REGION=ap-south-1\n")
    run("peer", "add", "--username", "bob", *FULL)
    assert ssm.get_parameter(Name="/ME-DEV/CP/WIREGUARD/PEERS/ap-south-1/1/1")


def test_environment_beats_dotenv(repo, ssm, no_env, monkeypatch):
    (repo / ".env").write_text("PREFIX=me\nENV=dev\n")
    monkeypatch.setenv("ENV", "stg")
    assert "name prefix  ME-STG" in run("--non-interactive", "show").output


def test_option_beats_environment(repo, ssm, monkeypatch):
    monkeypatch.setenv("PREFIX", "me")
    monkeypatch.setenv("ENV", "dev")
    run("--prefix", "hvpn", "--env", "prd", "peer", "add", "--username", "bob", *FULL)
    assert ssm.get_parameter(Name=BASE + "/PEERS/ap-south-1/1/1")


def test_non_interactive_missing_required(repo, ssm):
    r = run("--non-interactive", "peer", "add", *FULL, ok=False)
    assert "--username is required" in r.output and peer_names(ssm) == []
    assert "--device-id is required" in run("--non-interactive", "peer", "config", ok=False).output


def test_non_interactive_confirms(repo, ssm):
    run("--non-interactive", "peer", "add", "--username", "bob", *FULL)
    run("--non-interactive", "peer", "remove", "--username", "bob", "--no-push")
    assert peer_names(ssm) == []


def test_wrong_prefix(repo, ssm):
    r = run("--non-interactive", "--prefix", "other", "peer", "list", ok=False)
    assert "/OTHER-PRD/CP/WIREGUARD/CONFIG not found" in r.output and "hvpn-admin show" in r.output


@pytest.fixture
def outdir(tmp_path_factory):
    """저장소 밖 폴더"""
    return tmp_path_factory.mktemp("out")


def conf_of(path):
    return dict(re.findall(r"^(\w+) = (.+)$", path.read_text(), re.M))


def test_add_writes_conf_and_qr(repo, ssm, outdir):
    out = outdir / "out"
    r = run("peer", "add", "--username", "bob", "--region", "ap-south-1", "--out", str(out), "--no-push")
    conf = out / "bob-device-1.conf"
    v = conf_of(conf)
    assert v["Address"] == "10.65.100.2/32" and v["DNS"] == "10.0.0.2"
    assert v["PublicKey"] == SERVER_PUB and v["Endpoint"] == "aps1-001.hvpn.example.com:51820"
    assert v["AllowedIPs"] == "0.0.0.0/0, ::/0"
    peer = json.loads(ssm.get_parameter(Name=BASE + "/PEERS/ap-south-1/1/1")["Parameter"]["Value"])
    assert public_key(v["PrivateKey"]) == peer["public_key"]
    assert v["PrivateKey"] not in r.output
    png = out / "bob-device-1.png"
    assert png.read_bytes()[:8] == b"\x89PNG\r\n\x1a\n"
    assert all(os.stat(p).st_mode & 0o777 == 0o600 for p in (conf, png))
    assert "\u2588" in r.output or "#" in r.output


def test_add_default_folder(repo, ssm, monkeypatch):
    run("peer", "add", "--username", "bob", *FULL)
    assert os.path.exists(os.path.join(os.environ["HVPN_PEERS_DIR"], "HVPN-PRD", "bob-device-1.conf"))


def test_add_default_folder_is_temp_of_current_folder(repo, ssm, monkeypatch):
    monkeypatch.delenv("HVPN_PEERS_DIR")
    (repo / ".gitignore").write_text("temp/\n")
    run("peer", "add", "--username", "bob", *FULL)
    assert (repo / "temp" / "peers" / "HVPN-PRD" / "bob-device-1.conf").exists()


def test_no_qr(repo, ssm, outdir):
    r = run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    assert sorted(os.listdir(outdir)) == ["bob-device-1.conf"]
    assert "\u2588" not in r.output


def test_zip(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", "--region", "ap-south-1", "--zip", "--out", str(outdir), "--no-push")
    assert sorted(os.listdir(outdir)) == ["bob-device-1.zip"]
    assert os.stat(outdir / "bob-device-1.zip").st_mode & 0o777 == 0o600
    assert sorted(zipfile.ZipFile(outdir / "bob-device-1.zip").namelist()) == ["bob-device-1.conf", "bob-device-1.png"]


def test_zip_no_qr(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--zip", "--out", str(outdir))
    assert zipfile.ZipFile(outdir / "bob-device-1.zip").namelist() == ["bob-device-1.conf"]


def test_existing_file_keeps_device(repo, ssm, outdir):
    (outdir / "bob-device-1.conf").write_text("x")
    r = run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir), ok=False)
    assert "file exists" in r.output and "peer config --device-id 1 --force" in r.output
    assert peer_names(ssm) == [BASE + "/PEERS/ap-south-1/1/1"]
    assert (outdir / "bob-device-1.conf").read_text() == "x"
    run("peer", "config", "--device-id", "1", "--no-qr", "--out", str(outdir), "--force")
    assert "PrivateKey" in (outdir / "bob-device-1.conf").read_text()


def test_out_tracked_path_refused_and_nothing_written(repo, ssm):
    r = run("peer", "add", "--username", "bob", *FULL, "--out", "tracked", ok=False)
    assert "not git-ignored" in r.output
    assert peer_names(ssm) == []


def test_out_ignored_path_in_repo(repo, ssm):
    run("peer", "add", "--username", "bob", *FULL, "--out", "keys")
    assert (repo / "keys" / "bob-device-1.conf").exists()


def test_server_key_unset_stops_before_writing(repo, ssm):
    ssm.put_parameter(Name=BASE + "/SERVER/PUBLIC-KEY", Value="UNSET", Type="String", Overwrite=True)
    r = run("peer", "add", "--username", "bob", *FULL, ok=False)
    assert "server public key not set" in r.output and peer_names(ssm) == []


def test_node_config_missing_stops_before_writing(repo, ssm):
    ssm.delete_parameter(Name=BASE + "/CONFIG/NODES/ap-south-1")
    r = run("peer", "add", "--username", "bob", *FULL, ok=False)
    assert "CONFIG/NODES/ap-south-1 not found" in r.output and peer_names(ssm) == []


def no_domain(ssm):
    node = dict(NODES["ap-south-1"], endpoint="")
    ssm.put_parameter(Name=BASE + "/CONFIG/NODES/ap-south-1", Value=json.dumps(node), Type="String", Overwrite=True)


def test_no_domain_uses_node_eip(repo, ssm, outdir):
    no_domain(ssm)
    ec2 = boto3.client("ec2", region_name="ap-south-1")
    a = ec2.allocate_address(Domain="vpc")
    ec2.create_tags(Resources=[a["AllocationId"]], Tags=[{"Key": "Name", "Value": "HVPN-PRD-EIP-EGRESS-APS1-001"}])
    r = run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    assert "changes on every deploy" in r.output
    assert conf_of(outdir / "bob-device-1.conf")["Endpoint"] == "%s:51820" % a["PublicIp"]


def test_no_domain_no_node(repo, ssm):
    no_domain(ssm)
    r = run("peer", "add", "--username", "bob", *FULL, ok=False)
    assert "no VPN_NODE_DOMAIN and no node" in r.output and peer_names(ssm) == []


def test_config_regenerates(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--zip", "--out", str(outdir / "a"))
    node = dict(NODES["ap-south-1"], endpoint="new.hvpn.example.com")
    ssm.put_parameter(Name=BASE + "/CONFIG/NODES/ap-south-1", Value=json.dumps(node), Type="String", Overwrite=True)
    run("peer", "config", "--device-id", "1", "--from", str(outdir / "a" / "bob-device-1.zip"), "--no-qr", "--out", str(outdir / "b"))
    v = conf_of(outdir / "b" / "bob-device-1.conf")
    assert v["Endpoint"] == "new.hvpn.example.com:51820" and v["Address"] == "10.65.100.2/32"
    run("peer", "config", "--device-id", "1", "--no-qr", "--out", str(outdir / "b"), ok=False)
    run("peer", "config", "--device-id", "1", "--no-qr", "--out", str(outdir / "b"), "--force")
    assert conf_of(outdir / "b" / "bob-device-1.conf")["PrivateKey"] == v["PrivateKey"]


def test_config_from_ssm(repo, ssm, outdir):
    r = run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir / "a"))
    assert "hvpn-admin peer config --device-id 1" in r.output
    first = conf_of(outdir / "a" / "bob-device-1.conf")
    os.remove(outdir / "a" / "bob-device-1.conf")
    run("peer", "config", "--device-id", "1", "--no-qr", "--out", str(outdir / "a"))
    assert conf_of(outdir / "a" / "bob-device-1.conf") == first


def test_config_print(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir / "a"))
    r = run("peer", "config", "--device-id", "1", "--print", "--no-qr", "--out", str(outdir / "b"))
    assert "PrivateKey = %s" % conf_of(outdir / "a" / "bob-device-1.conf")["PrivateKey"] in r.output
    assert not (outdir / "b").exists()


def test_config_stored_key_mismatch(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir / "a"))
    run("peer", "add", "--username", "eve", *FULL, "--out", str(outdir / "a"))
    eve = ssm.get_parameter(Name=BASE + "/CLIENTS/2/2/PRIVATE-KEY", WithDecryption=True)["Parameter"]["Value"]
    ssm.put_parameter(Name=BASE + "/CLIENTS/1/1/PRIVATE-KEY", Value=eve, Type="SecureString", Overwrite=True)
    r = run("peer", "config", "--device-id", "1", "--out", str(outdir / "b"), ok=False)
    assert "the stored key is not the key of bob (#1) / device-1 (#1)" in r.output


def test_config_wrong_key(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir / "a"))
    run("peer", "add", "--username", "eve", *FULL, "--out", str(outdir / "a"))
    r = run("peer", "config", "--device-id", "1", "--from", str(outdir / "a" / "eve-device-2.conf"), "--out", str(outdir / "b"), ok=False)
    assert "is not the key of bob (#1)" in r.output


def test_remove_user_asks(repo, ssm):
    run("peer", "add", "--username", "bob", *FULL)
    r = runner.invoke(app, ["peer", "remove", "--username", "bob", "--no-push"], input="n\n")
    assert r.exit_code != 0
    assert len(peer_names(ssm)) == 1
    run("peer", "remove", "--username", "bob", "-y", "--no-push")
    assert peer_names(ssm) == []


def test_push_reports_region(repo, ssm):
    # moto 에 노드가 없어도 성공 (노드가 5분마다 읽는다)
    r = run("peer", "add", "--username", "bob", "--region", "ap-northeast-1", "--no-qr")
    assert "Apply ap-northeast-1:" in r.output


def test_list_shows_stale_and_gc(repo, ssm):
    ssm.put_parameter(Name=BASE + "/HOSTS/ap-south-1/7", Value="9/9", Type="String")
    ssm.put_parameter(Name=BASE + "/CLIENTS/9/9/PRIVATE-KEY", Value="k", Type="SecureString")
    assert "2 stale parameter(s)" in run("peer", "list").output
    r = run("peer", "gc", "-y")
    assert r.output.index("/CLIENTS/9/9") < r.output.index("/HOSTS/ap-south-1/7")
    assert "Nothing to clean" in run("peer", "gc").output


def test_no_credentials_message(repo, monkeypatch):
    monkeypatch.delenv("AWS_ACCESS_KEY_ID")
    monkeypatch.delenv("AWS_SECRET_ACCESS_KEY")
    monkeypatch.setenv("AWS_SHARED_CREDENTIALS_FILE", str(repo / "none"))
    monkeypatch.setenv("AWS_CONFIG_FILE", str(repo / "none"))
    r = run("peer", "list", ok=False)
    assert "AWS:" in r.output


def test_help_without_credentials():
    assert "peer" in run("--help").output
    assert "gc" in run("peer", "--help").output


def all_names(ssm):
    pages = ssm.get_paginator("get_parameters_by_path").paginate(Path=CP, Recursive=True)
    return sorted(p["Name"] for page in pages for p in page["Parameters"])


def test_rotate_device(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    old1 = conf_of(outdir / "bob-device-1.conf")
    old2 = conf_of(outdir / "bob-device-2.conf")
    assert runner.invoke(app, ["peer", "rotate", "--device-id", "1", "--no-push", "--out", str(outdir)], input="n\n").exit_code != 0
    assert conf_of(outdir / "bob-device-1.conf") == old1
    r = run("peer", "rotate", "--device-id", "1", "-y", "--no-qr", "--no-push", "--out", str(outdir))
    assert "Rotated bob (#1) / device-1 (#1)" in r.output
    new1 = conf_of(outdir / "bob-device-1.conf")
    assert new1["PrivateKey"] != old1["PrivateKey"] and new1["Address"] == old1["Address"]
    peer = json.loads(ssm.get_parameter(Name=BASE + "/PEERS/ap-south-1/1/1")["Parameter"]["Value"])
    assert peer == {"public_key": public_key(new1["PrivateKey"]), "host": 2}
    assert conf_of(outdir / "bob-device-2.conf") == old2
    os.remove(outdir / "bob-device-1.conf")
    run("peer", "config", "--device-id", "1", "--no-qr", "--out", str(outdir))
    assert conf_of(outdir / "bob-device-1.conf") == new1


def test_rotate_user_and_all(repo, ssm, outdir):
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    run("peer", "add", "--username", "bob", *FULL, "--out", str(outdir))
    run("peer", "add", "--username", "carol", *FULL, "--out", str(outdir))
    keys = lambda: {n: conf_of(outdir / n)["PrivateKey"] for n in ("bob-device-1.conf", "bob-device-2.conf", "carol-device-3.conf")}
    k0 = keys()
    r = run("peer", "rotate", "--username", "bob", "-y", "--no-qr", "--no-push", "--out", str(outdir))
    assert r.output.count("Rotated bob") == 2
    k1 = keys()
    assert k1["bob-device-1.conf"] != k0["bob-device-1.conf"] and k1["bob-device-2.conf"] != k0["bob-device-2.conf"]
    assert k1["carol-device-3.conf"] == k0["carol-device-3.conf"]
    assert "would make new keys for 3 device(s)" in run("peer", "rotate", "--all", "--dry-run").output
    run("peer", "rotate", "--all", "-y", "--no-qr", "--no-push", "--out", str(outdir))
    assert all(keys()[n] != k1[n] for n in k1)


def test_rotate_needs_one_scope(repo, ssm):
    assert "give one of" in run("peer", "rotate", ok=False).output
    assert "give one of" in run("peer", "rotate", "--all", "--device-id", "1", ok=False).output



def test_reset_users(repo, ssm):
    run("peer", "add", "--username", "bob", *FULL)
    run("peer", "add", "--username", "carol", *FULL)
    ssm.put_parameter(Name=BASE + "/HOSTS/ap-south-1/9", Value="9/9", Type="String")
    r = run("peer", "reset", "users", "--dry-run")
    assert "would remove 2 user(s) and 2 device(s)" in r.output
    lines = [l.split()[1] for l in r.output.splitlines() if l.strip().startswith("delete ")]
    assert lines[0].startswith(BASE + "/PEERS/") and lines[-1] == CP + "/USERS/2"
    run("peer", "reset", "users", "-y", "--no-push")
    left = [n for n in all_names(ssm) if "/CONFIG/" not in n and "/SERVER/" not in n]
    assert left == [CP + "/SEQ/DEVICES", CP + "/SEQ/USERS"]
    assert "Nothing to reset" in run("peer", "reset", "users", "-y").output
    assert "Added bob (#3)" in run("peer", "add", "--username", "bob", *FULL).output
