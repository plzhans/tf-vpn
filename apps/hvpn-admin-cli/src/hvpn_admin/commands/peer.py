import os
import random
from typing import Annotated, Optional

import typer
from botocore.exceptions import BotoCoreError, ClientError

from hvpn_admin import client, peers
from hvpn_admin.keys import public_key
from hvpn_admin.push import apply_now
from hvpn_admin.repo import find_root
from hvpn_admin.settings import RequiredError, Settings, peers_dir

app = typer.Typer(help="Users, devices and their WireGuard peers (SSM /<name prefix>/CP)", no_args_is_help=True)

NoPush = Annotated[bool, typer.Option("--no-push", help="Do not ask nodes to apply now (they pick it up within 5 minutes)")]


def fail(msg):
    typer.echo("error: " + msg, err=True)
    raise typer.Exit(1)


def ask(ctx, option, text, default=None):
    """빈 값을 받으려면 default="" (None 이면 typer 가 다시 묻는다)"""
    if ctx.obj.non_interactive:
        if default is None:
            fail("%s is required (--non-interactive)" % option)
        return default
    return typer.prompt(text, default=default, show_default=bool(default)).strip()


def confirm(ctx, text):
    if not ctx.obj.non_interactive:
        typer.confirm(text, abort=True)


def store(ctx):
    s: Settings = ctx.obj
    try:
        st = peers.PeerStore(s.client("ssm"), s.wireguard_path, s.cp_path)
        # 없는 name_prefix 면 "No devices" 대신 여기서 멈춘다
        st.config()
        return st
    except (RequiredError, peers.PeerError) as e:
        fail(str(e))
    except (ClientError, BotoCoreError) as e:
        fail("AWS: %s" % e)


def aws_call(fn, *args, **kwargs):
    try:
        return fn(*args, **kwargs)
    except (peers.PeerError, client.ConfigError) as e:
        fail(str(e))
    except (ClientError, BotoCoreError) as e:
        fail("AWS: %s" % e)


def node_ips(s, region):
    """WireGuard 가 떠 있는 노드 (등록은 꺼질 때 node_deregister 함수가 지운다)"""
    pages = s.client("ssm").get_paginator("get_parameters_by_path").paginate(Path=s.endpoints_path(region))
    return sorted(p["Value"] for pg in pages for p in pg["Parameters"])


def endpoint(ctx, st, region):
    """파라미터를 만들기 전에 부른다 (없으면 멈춘다). Endpoint = 그 리전에서 WireGuard 가 떠 있는 노드 하나의 공인 IP"""
    s: Settings = ctx.obj
    node = aws_call(st.node, region)
    server_key = aws_call(st.server_public_key)
    ips = aws_call(node_ips, s, region)
    if not ips:
        fail("no ready node in %s (%s): deploy the node, or wait for its WireGuard to come up" % (region, s.endpoints_path(region)))
    ip = random.choice(ips)
    typer.echo("note: Endpoint is node IP %s. After the node is replaced, run peer config --force" % ip, err=True)
    return node, server_key, "%s:%d" % (ip, node["port"])


def save(name, conf, out_dir, no_qr, zipped):
    paths = aws_call(client.write, out_dir, name, conf, not no_qr, zipped)
    if not no_qr:
        typer.echo(client.qr_terminal(conf))
    for p in paths:
        typer.echo("Saved %s" % p)


Out = Annotated[Optional[str], typer.Option("--out", help="Folder for the files (default: temp/peers/<name prefix> in the current folder)")]
NoQr = Annotated[bool, typer.Option("--no-qr", help="Only the .conf, no QR (PNG / terminal)")]
Zip = Annotated[bool, typer.Option("--zip", help="Put the files into one <id>-<device>.zip")]


def push(ctx, regions, skip):
    if skip:
        typer.echo("Nodes pick it up within 5 minutes")
        return
    results = apply_now(ctx.obj, regions)
    for r, result in results.items():
        typer.echo("Apply %s: %s" % (r, result))
    if any(v.startswith("failed") for v in results.values()):
        typer.echo("Nodes still pick it up within 5 minutes")


DryRun = Annotated[bool, typer.Option("--dry-run", help="Check and show what would change, write nothing")]
Username = Annotated[Optional[str], typer.Option("--username", help="Username (unique string)")]
UserId = Annotated[Optional[int], typer.Option("--user-id", help="User id (number), instead of --username")]
DeviceId = Annotated[Optional[int], typer.Option("--device-id", help="Device id (number)")]


def who(username, uid, did=None):
    s = "%s (#%d)" % (username, uid)
    if did is not None:
        s += " / %s (#%d)" % (peers.device_label(did), did)
    return s


def file_name(username, did):
    return "%s-%s" % (username, peers.device_label(did))


@app.command()
def add(
    ctx: typer.Context,
    username: Username = None,
    region: Annotated[Optional[str], typer.Option(help="VPN region (empty: the default region)")] = None,
    host: Annotated[Optional[int], typer.Option(help="Last octet of the tunnel address (default: first free)")] = None,
    out: Out = None,
    no_qr: NoQr = False,
    zipped: Zip = False,
    dry_run: DryRun = False,
    no_push: NoPush = False,
):
    """Add a device: user id / device id issued, key pair + WireGuard config (.conf, QR). Missing --username / --region are asked."""
    st = store(ctx)
    username = username or ask(ctx, "--username", "Username")
    if region is None:
        enabled, default = aws_call(st.config)
        region = ask(ctx, "--region", "Region (%s)" % ", ".join(enabled), default)

    # 번호는 다시 안 쓰니 발급 전에 멈출 수 있는 건 여기서
    p = aws_call(st.plan, username, region, host)
    out_dir = os.path.abspath(out or peers_dir() / ctx.obj.name_prefix)
    probe = client.outputs(out_dir, file_name(username, 0), not no_qr, zipped)
    aws_call(client.check_out, probe, find_root(os.getcwd()), True)
    node, server_key, ep = endpoint(ctx, st, p["region"])
    user = "%s (#%d)" % (username, p["user_id"]) if p["user_id"] else "%s (new user)" % username

    if dry_run:
        typer.echo("Dry run: would add a device to %s  host %d  region %s  endpoint %s" % (user, p["host"], p["region"], ep))
        typer.echo("  files %s/%s-device-<id>.*" % (out_dir, username))
        return

    peer = aws_call(st.add, username, region, host)
    typer.echo("Added %s  host %d  region %s" % (who(username, peer["user_id"], peer["device_id"]), peer["host"], peer["region"]))
    push(ctx, [peer["region"]], no_push)
    # 파일 이름의 device id 는 발급 뒤에 안다
    # 실패해도 기기는 남긴다 (개인키는 SSM)
    name = file_name(username, peer["device_id"])
    try:
        client.check_out(client.outputs(out_dir, name, not no_qr, zipped), None)
    except client.ConfigError as e:
        fail("%s. The device is added: hvpn-admin peer config --device-id %d --force (or --out)" % (e, peer["device_id"]))
    conf = client.render(peer["private_key"], peer["host"], node, server_key, ep)
    save(name, conf, out_dir, no_qr, zipped)
    typer.echo("Lost the files? hvpn-admin peer config --device-id %d" % peer["device_id"])


@app.command()
def config(
    ctx: typer.Context,
    device_id: DeviceId = None,
    key_from: Annotated[Optional[str], typer.Option("--from", help="Take the private key from an earlier .conf (or .zip), not SSM")] = None,
    out: Out = None,
    no_qr: NoQr = False,
    zipped: Zip = False,
    force: Annotated[bool, typer.Option("--force", help="Replace existing files")] = False,
    show: Annotated[bool, typer.Option("--print", help="Print the .conf (with the private key) instead of writing files")] = False,
):
    """Get the device's config again (lost files, or the endpoint changed). The private key comes from SSM (or --from). Missing --device-id is asked."""
    st = store(ctx)
    did = device_id if device_id is not None else ask_int(ctx, "--device-id", "Device id")
    _, devices = aws_call(st.targets, did=did)
    dev = devices[0]
    if not dev.peers:
        fail("device #%d has no peer (interrupted add?): remove it, or peer gc" % did)
    peer = dev.peers[0]
    if key_from:
        priv = aws_call(client.private_key_from, key_from)
    else:
        priv = aws_call(st.private_key, dev.user_id, did)
    if public_key(priv) != peer.public_key:
        fail("%s is not the key of %s" % (key_from or "the stored key", who(dev.username, dev.user_id, did)))
    name = file_name(dev.username, did)
    out_dir = os.path.abspath(out or peers_dir() / ctx.obj.name_prefix)
    if not show:
        aws_call(client.check_out, client.outputs(out_dir, name, not no_qr, zipped), find_root(os.getcwd()), force)
    node, server_key, ep = endpoint(ctx, st, peer.region)
    conf = client.render(priv, peer.host, node, server_key, ep)
    if show:
        typer.echo(conf, nl=False)
        if not no_qr:
            typer.echo(client.qr_terminal(conf))
        return
    save(name, conf, out_dir, no_qr, zipped)


def ask_int(ctx, option, text):
    if ctx.obj.non_interactive:
        fail("%s is required (--non-interactive)" % option)
    return typer.prompt(text, type=int)


@app.command()
def remove(
    ctx: typer.Context,
    username: Username = None,
    user_id: UserId = None,
    device_id: DeviceId = None,
    yes: Annotated[bool, typer.Option("--yes", "-y", help="Skip confirmation when removing a whole user")] = False,
    dry_run: DryRun = False,
    no_push: NoPush = False,
):
    """Remove a device (--device-id), or a user with all devices (--username / --user-id only)."""
    st = store(ctx)
    if device_id is None and username is None and user_id is None:
        username = ask(ctx, "--username", "Username")
    devices, names = aws_call(st.removal, username, user_id, device_id)
    whole = device_id is None
    uid = devices[0].user_id if devices else aws_call(st.user_id, username, user_id)
    uname = devices[0].username if devices else username or "#%d" % uid
    if dry_run:
        typer.echo("Dry run: would remove %s" % (who(uname, uid) + " and all devices" if whole else who(uname, uid, device_id)))
        for n in names:
            typer.echo("  delete %s" % n)
        return
    if whole and not yes:
        ids = ", ".join("#%d" % d.id for d in devices) or "none"
        confirm(ctx, "Remove user %s and all devices (%s)?" % (who(uname, uid), ids))
    aws_call(st._delete, names)
    for d in devices:
        typer.echo("Removed %s  region %s" % (who(d.username, d.user_id, d.id), ",".join(p.region for p in d.peers) or "-"))
    if whole:
        typer.echo("Removed user %s" % who(uname, uid))
    # 설정 파일 (--out) 은 저장소 밖에 있을 수 있어 건드리지 않는다
    push(ctx, {p.region for d in devices for p in d.peers}, no_push)


@app.command("list")
def list_(
    ctx: typer.Context,
    username: Annotated[Optional[str], typer.Option("--username", help="Only this user")] = None,
    user_id: Annotated[Optional[int], typer.Option("--user-id", help="Only this user (number)")] = None,
    region: Annotated[Optional[str], typer.Option(help="Only devices allowed in this region")] = None,
):
    """List devices (user id / username / device id)."""
    st = store(ctx)
    d = aws_call(st.directory)
    all_peers = aws_call(st.peers)
    rows = [
        r for r in peers.group(all_peers, d)
        if username in (None, r["username"]) and user_id in (None, r["user_id"]) and region in (None, *r["regions"])
    ]
    if not rows:
        typer.echo("No devices")
    else:
        table = [("USER ID", "USERNAME", "DEVICE ID", "DEVICE", "HOST", "REGIONS", "PUBLIC KEY")] + [
            (str(r["user_id"]), r["username"], str(r["device_id"]), r["device"], str(r["host"]), ",".join(r["regions"]), r["public_key"])
            for r in rows
        ]
        widths = [max(len(row[i]) for row in table) for i in range(6)]
        for row in table:
            typer.echo("  ".join(c.ljust(w) for c, w in zip(row, widths)) + "  " + row[6])

    with_device = {r["user_id"] for r in peers.group(all_peers, d)}
    empty = [(u, n) for u, n in sorted(d.users.items()) if u not in with_device and username in (None, n) and user_id in (None, u)]
    if empty:
        typer.echo()
        typer.echo("Users without devices: " + ", ".join("%s (#%d)" % (n, u) for u, n in empty))

    stale = aws_call(st.stale)
    if stale:
        typer.echo()
        typer.echo("%d stale parameter(s) (interrupted add / remove). Clean: hvpn-admin peer gc" % len(stale))


@app.command()
def gc(
    ctx: typer.Context,
    yes: Annotated[bool, typer.Option("--yes", "-y", help="Skip confirmation")] = False,
):
    """Delete parameters left by an interrupted add / remove (in removal order)."""
    st = store(ctx)
    stale = aws_call(st.stale)
    if not stale:
        typer.echo("Nothing to clean")
        return
    for n, why in stale:
        typer.echo("  %s  (%s)" % (n, why))
    if not yes:
        confirm(ctx, "Delete these? (make sure no add is running)")
    aws_call(st.gc)
    typer.echo("Deleted %d parameter(s)" % len(stale))



Yes = Annotated[bool, typer.Option("--yes", "-y", help="Skip confirmation")]

reset_app = typer.Typer(help="Remove every user. Server keys / CONFIG / id counters stay", no_args_is_help=True)
app.add_typer(reset_app, name="reset")


@reset_app.command("users")
def reset_users(ctx: typer.Context, yes: Yes = False, dry_run: DryRun = False, no_push: NoPush = False):
    """Remove every user with all devices (and their WireGuard peers / keys)."""
    st = store(ctx)
    d = aws_call(st.directory)
    names = aws_call(st.reset)
    what = "%d user(s) and %d device(s)" % (len(d.users), len(d.devices))
    if not names:
        typer.echo("Nothing to reset")
        return
    if dry_run:
        typer.echo("Dry run: would remove %s" % what)
        for n in names:
            typer.echo("  delete %s" % n)
        return
    if not yes:
        confirm(ctx, "Remove %s of %s?" % (what, ctx.obj.name_prefix))
    aws_call(st._delete, names)
    typer.echo("Removed %s (%d parameter(s))" % (what, len(names)))
    regions = {n.split("/PEERS/", 1)[1].split("/", 1)[0] for n in names if "/PEERS/" in n}
    push(ctx, regions, no_push)


@app.command()
def rotate(
    ctx: typer.Context,
    device_id: DeviceId = None,
    username: Username = None,
    user_id: UserId = None,
    all_: Annotated[bool, typer.Option("--all", help="Every device of every user")] = False,
    out: Out = None,
    no_qr: NoQr = False,
    zipped: Zip = False,
    yes: Yes = False,
    dry_run: DryRun = False,
    no_push: NoPush = False,
):
    """New key pair for a device (--device-id), all devices of a user (--username / --user-id), or every device (--all). Ids and addresses stay; the old configs stop working."""
    picked = [device_id is not None, username is not None or user_id is not None, all_]
    if sum(picked) != 1:
        fail("give one of --device-id, --username / --user-id, --all")
    st = store(ctx)
    if all_:
        d = aws_call(st.directory)
        devices = []
        for uid in sorted(d.users):
            devices += aws_call(st.targets, uid=uid)[1]
    else:
        devices = aws_call(st.targets, username, user_id, device_id)[1]
    if not devices:
        typer.echo("No devices")
        return
    out_dir = os.path.abspath(out or peers_dir() / ctx.obj.name_prefix)
    for dev in devices:
        typer.echo("  %s" % who(dev.username, dev.user_id, dev.id))
    if dry_run:
        typer.echo("Dry run: would make new keys for %d device(s)" % len(devices))
        return
    if not yes:
        confirm(ctx, "Make new keys for %d device(s)? Their current configs stop working" % len(devices))

    # 예전 파일은 못 쓰는 키라 덮어쓴다
    root = find_root(os.getcwd())
    regions = set()
    for dev in devices:
        if not dev.peers:
            typer.echo("skip %s: no peer (interrupted add?)" % who(dev.username, dev.user_id, dev.id), err=True)
            continue
        name = file_name(dev.username, dev.id)
        aws_call(client.check_out, client.outputs(out_dir, name, not no_qr, zipped), root, True)
        peer = dev.peers[0]
        node, server_key, ep = endpoint(ctx, st, peer.region)
        keys = aws_call(st.rotate, dev)
        typer.echo("Rotated %s" % who(dev.username, dev.user_id, dev.id))
        conf = client.render(keys["private_key"], peer.host, node, server_key, ep)
        save(name, conf, out_dir, no_qr, zipped)
        regions |= {p.region for p in dev.peers}
    push(ctx, regions, no_push)
