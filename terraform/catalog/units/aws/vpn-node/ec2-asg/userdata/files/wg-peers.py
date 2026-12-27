import collections, ipaddress, json, sys
net = ipaddress.ip_network(sys.argv[1])
peers = []
for name, value in sorted(json.load(open(sys.argv[2])) or []):
    short = "/".join(name.rsplit("/", 2)[-2:])
    try:
        c = json.loads(value)
        peers.append((short, int(c["host"]), c["public_key"].strip()))
    except Exception as e:
        print("skip %s: invalid value (%s)" % (short, e), file=sys.stderr)
# 겹친 host 는 모두 건너뛴다 (기존 기기 주소를 가로채지 않게)
count = collections.Counter(host for _, host, _ in peers)
for short, host, key in peers:
    if host < 2 or host >= net.num_addresses - 1:
        print("skip %s: host %d out of range" % (short, host), file=sys.stderr)
        continue
    if count[host] > 1:
        print("skip %s: host %d duplicated" % (short, host), file=sys.stderr)
        continue
    print("\n[Peer]\n# %s\nPublicKey = %s\nAllowedIPs = %s/32" % (short, key, net.network_address + host))
