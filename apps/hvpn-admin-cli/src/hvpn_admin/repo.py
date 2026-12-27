import os


def find_root(start):
    d = os.path.abspath(start)
    while True:
        if os.path.exists(os.path.join(d, "terraform", "accounts", "root.hcl")):
            return d
        parent = os.path.dirname(d)
        if parent == d:
            return None
        d = parent
