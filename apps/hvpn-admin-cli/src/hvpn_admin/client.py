"""개인키가 들어 있어 모든 파일은 600"""

import io
import ipaddress
import os
import re
import subprocess
import zipfile

import qrcode
from qrcode.image.pure import PyPNGImage

# NAT 뒤 기기가 연결을 잃지 않게 (WireGuard 권장값)
KEEPALIVE = 25


class ConfigError(Exception):
    pass


def address(tunnel_cidr, host):
    net = ipaddress.ip_network(tunnel_cidr)
    return "%s/32" % net[host]


def render(private_key, host, node, server_public_key, endpoint):
    """node = CONFIG/NODES/<리전> 값, endpoint = 노드 IP:port"""
    return (
        "[Interface]\n"
        "PrivateKey = %s\n"
        "Address = %s\n"
        "DNS = %s\n"
        "\n"
        "[Peer]\n"
        "PublicKey = %s\n"
        "Endpoint = %s\n"
        "AllowedIPs = %s\n"
        "PersistentKeepalive = %d\n"
    ) % (private_key, address(node["tunnel_cidr"], host), node["dns"], server_public_key, endpoint, node["allowed_ips"], KEEPALIVE)


def private_key_from(path):
    try:
        if path.endswith(".zip"):
            with zipfile.ZipFile(path) as z:
                confs = [n for n in z.namelist() if n.endswith(".conf")]
                if not confs:
                    raise ConfigError("no .conf in %s" % path)
                text = z.read(confs[0]).decode()
        else:
            with open(path) as f:
                text = f.read()
    except (OSError, zipfile.BadZipFile) as e:
        raise ConfigError("cannot read %s: %s" % (path, e))
    m = re.search(r"^\s*PrivateKey\s*=\s*(\S+)\s*$", text, re.M)
    if not m:
        raise ConfigError("no PrivateKey in %s" % path)
    return m.group(1)


def qr_png(text):
    q = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_L, box_size=4, border=2)
    q.add_data(text)
    q.make(fit=True)
    buf = io.BytesIO()
    q.make_image(image_factory=PyPNGImage).save(buf)
    return buf.getvalue()


def qr_terminal(text):
    q = qrcode.QRCode(error_correction=qrcode.constants.ERROR_CORRECT_L, border=1)
    q.add_data(text)
    q.make(fit=True)
    out = io.StringIO()
    q.print_ascii(out=out, invert=True)
    return out.getvalue()


def outputs(out_dir, name, qr, zipped):
    base = os.path.join(out_dir, name)
    if zipped:
        return [base + ".zip"]
    return [base + ".conf"] + ([base + ".png"] if qr else [])


def check_out(paths, root, force=False):
    """파라미터를 만들기 전에 부른다"""
    for p in paths:
        if os.path.exists(p) and not force:
            raise ConfigError("file exists, not overwriting: %s (--force to replace)" % p)
        # 개인키가 커밋되지 않게
        if root and os.path.abspath(p).startswith(os.path.abspath(root) + os.sep):
            ignored = subprocess.run(["git", "-C", root, "check-ignore", "-q", p]).returncode == 0
            if not ignored:
                raise ConfigError(
                    "path is not git-ignored, the private key could be committed: %s (use temp/, or a folder outside the repo)" % p
                )


def _write(path, data):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    if os.path.exists(path):
        os.remove(path)
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(data)


def write(out_dir, name, conf, qr, zipped):
    files = {name + ".conf": conf.encode()}
    if qr:
        files[name + ".png"] = qr_png(conf)
    if zipped:
        buf = io.BytesIO()
        with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
            for n, data in files.items():
                z.writestr(n, data)
        files = {name + ".zip": buf.getvalue()}
    paths = []
    for n, data in files.items():
        p = os.path.join(out_dir, n)
        _write(p, data)
        paths.append(p)
    return paths
