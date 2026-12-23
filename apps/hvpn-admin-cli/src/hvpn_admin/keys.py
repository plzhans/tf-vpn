import base64
import os

# X25519 (RFC 7748). wg 가 없어도 키를 만들 수 있게 표준 라이브러리만 쓴다
P = 2**255 - 19


def x25519(k: bytes, u: int) -> bytes:
    k = bytearray(k)
    k[0] &= 248
    k[31] &= 127
    k[31] |= 64
    k = int.from_bytes(k, "little")
    x1, x2, z2, x3, z3, swap = u, 1, 0, u, 1, 0
    for t in reversed(range(255)):
        bit = (k >> t) & 1
        swap ^= bit
        if swap:
            x2, x3, z2, z3 = x3, x2, z3, z2
        swap = bit
        a, b = (x2 + z2) % P, (x2 - z2) % P
        aa, bb = a * a % P, b * b % P
        e = (aa - bb) % P
        c, d = (x3 + z3) % P, (x3 - z3) % P
        da, cb = d * a % P, c * b % P
        x3, z3 = (da + cb) ** 2 % P, x1 * (da - cb) ** 2 % P
        x2, z2 = aa * bb % P, e * (aa + 121665 * e) % P
    if swap:
        x2, z2 = x3, z3
    return (x2 * pow(z2, P - 2, P) % P).to_bytes(32, "little")


def public_key(private_key: str) -> str:
    return base64.b64encode(x25519(base64.b64decode(private_key), 9)).decode()


def keypair() -> tuple[str, str]:
    priv = base64.b64encode(os.urandom(32)).decode()
    return priv, public_key(priv)
