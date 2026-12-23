import base64
import re
import shutil
import subprocess

import pytest

from hvpn_admin.keys import keypair, public_key, x25519

# WireGuard 공개키 형식 (32바이트 base64)
WG_KEY = re.compile(r"^[A-Za-z0-9+/]{42}[AEIMQUYcgkosw048]=$")


def test_rfc7748_vector():
    # RFC 7748 6.1 Alice
    priv = bytes.fromhex("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")
    assert x25519(priv, 9).hex() == "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a"


def test_rfc7748_vector_bob():
    priv = bytes.fromhex("5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb")
    assert x25519(priv, 9).hex() == "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f"


def test_shared_secret_matches():
    a_priv, a_pub = keypair()
    b_priv, b_pub = keypair()
    u = lambda pub: int.from_bytes(base64.b64decode(pub), "little")
    assert x25519(base64.b64decode(a_priv), u(b_pub)) == x25519(base64.b64decode(b_priv), u(a_pub))


def test_keypair_format():
    priv, pub = keypair()
    assert len(base64.b64decode(priv)) == 32
    assert WG_KEY.match(pub)
    assert public_key(priv) == pub


@pytest.mark.skipif(shutil.which("wg") is None, reason="wireguard-tools 없음")
def test_same_as_wg():
    for _ in range(5):
        priv, pub = keypair()
        out = subprocess.run(["wg", "pubkey"], input=priv, capture_output=True, text=True, check=True)
        assert out.stdout.strip() == pub
