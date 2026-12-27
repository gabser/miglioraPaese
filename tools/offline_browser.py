"""Deny non-loopback traffic, including browser background services."""
ARGS = [
    "--disable-background-networking", "--disable-sync", "--disable-component-update",
    "--disable-domain-reliability", "--disable-quic", "--no-first-run",
    "--proxy-server=http://127.0.0.1:1", "--proxy-bypass-list=127.0.0.1",
    "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
]
