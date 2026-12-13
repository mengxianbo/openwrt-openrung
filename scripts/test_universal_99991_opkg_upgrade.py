#!/usr/bin/env python3
"""Run a real opkg install/upgrade in a disposable official OpenWrt 24.10.8 rootfs."""
from __future__ import annotations

import argparse
import copy
import hashlib
import io
import re
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path

def fail(message: str) -> None:
    raise SystemExit("FAIL: " + message)

def repack_tar_gz(raw: bytes, mutate_control: bool = False) -> bytes:
    source = tarfile.open(fileobj=io.BytesIO(raw), mode="r:gz")
    output = io.BytesIO()
    with tarfile.open(fileobj=output, mode="w:gz") as target:
        for member in source.getmembers():
            stream = source.extractfile(member) if member.isfile() else None
            data = stream.read() if stream else b""
            if mutate_control and member.name in ("./control", "control"):
                text = data.decode()
                if not re.search(r"(?m)^Version:\s*9\.9\.9\.1-r1\s*$", text):
                    fail("new IPK control does not contain version 9.9.9.1-r1")
                data = re.sub(r"(?m)^Version:\s*9\.9\.9\.1-r1\s*$",
                              "Version: 9.9.9.0-r1", text).encode()
            info = copy.copy(member)
            if info.isfile():
                info.size = len(data)
                target.addfile(info, io.BytesIO(data))
            else:
                target.addfile(info)
    source.close()
    return output.getvalue()

def make_old_version(new_ipk: Path, old_ipk: Path) -> None:
    outer = tarfile.open(new_ipk, "r:gz")
    items: list[tuple[tarfile.TarInfo, bytes]] = []
    for member in outer.getmembers():
        stream = outer.extractfile(member) if member.isfile() else None
        data = stream.read() if stream else b""
        if member.name == "./control.tar.gz":
            data = repack_tar_gz(data, mutate_control=True)
        items.append((copy.copy(member), data))
    outer.close()
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w:gz") as rebuilt:
        for info, data in items:
            if info.isfile():
                info.size = len(data)
                rebuilt.addfile(info, io.BytesIO(data))
            else:
                rebuilt.addfile(info)
    old_ipk.write_bytes(buf.getvalue())

def chroot(root: Path, command: str) -> None:
    subprocess.run(["chroot", str(root), "/bin/sh", "-c", command],
                   check=True, env={"PATH": "/usr/sbin:/usr/bin:/sbin:/bin"})

def main() -> None:
    if __import__("os").geteuid() != 0:
        fail("run as root")
    parser = argparse.ArgumentParser()
    parser.add_argument("--rootfs", required=True, type=Path)
    parser.add_argument("--ipk", required=True, type=Path)
    args = parser.parse_args()
    root = args.rootfs.resolve()
    new_ipk = args.ipk.resolve()
    if not (root / "bin/sh").exists() or not (root / "bin/opkg").exists() and not (root / "usr/bin/opkg").exists():
        fail("the supplied rootfs does not contain OpenWrt shell and opkg")
    if not (root / "lib/functions.sh").is_file():
        fail("OpenWrt /lib/functions.sh is missing; package postinst cannot be exercised")
    if not new_ipk.is_file():
        fail("new 9.9.9.1 IPK not found")
    tmp = root / "tmp"
    tmp.mkdir(parents=True, exist_ok=True)
    # Minimal OpenWrt runtime directories required by opkg inside the disposable rootfs.
    for directory in ("var/lock", "var/run", "tmp", "dev"):
        (root / directory).mkdir(parents=True, exist_ok=True)
    old_ipk = tmp / "openrung-client-9.9.9.0-r1.ipk"
    target_new = tmp / "openrung-client-9.9.9.1-r1.ipk"
    make_old_version(new_ipk, old_ipk)
    shutil.copy2(new_ipk, target_new)

    # Isolate init integration: opkg and the package scripts run inside this throwaway rootfs,
    # while rc.common records enable calls without starting procd or a real service.
    rc_common = root / "etc/rc.common"
    rc_common.write_text("""#!/bin/sh
printf '%s\\n' "$*" >> /tmp/openrung-rc-common.log
exit 0
""")
    rc_common.chmod(0o755)
    if not (root / "dev/null").exists():
        (root / "dev").mkdir(exist_ok=True)
        subprocess.run(["mknod", "-m", "666", str(root / "dev/null"), "c", "1", "3"], check=True)

    print("Installing isolated baseline package version 9.9.9.0-r1")
    chroot(root, "opkg install /tmp/openrung-client-9.9.9.0-r1.ipk")
    config = root / "etc/config/openrung"
    if not config.is_file():
        fail("baseline install did not create /etc/config/openrung")

    # Mark the service disabled so the package's postinst enables init registration
    # without trying to start a daemon in a chroot.
    fixture = """config openrung 'main'
    option enabled '0'
    option mode 'proxy'
    option dns_primary '9.9.9.9'
    option dns_secondary '149.112.112.112'
    option broker_domain 'custom.example.net'
    option proxy_port '44025'
    option passwall_guard '1'
    option passwall_service 'passwall'
    option log_file '/tmp/openrung.log'
    option deployment_mode 'bypass'
"""
    config.write_text(fixture)
    before = hashlib.sha256(config.read_bytes()).hexdigest()
    action_log = tmp / "openrung-rc-common.log"
    action_log.write_text("")

    print("Upgrading isolated OpenWrt rootfs to 9.9.9.1-r1")
    chroot(root, "opkg install /tmp/openrung-client-9.9.9.1-r1.ipk")
    after = hashlib.sha256(config.read_bytes()).hexdigest()
    if before != after:
        fail("opkg upgrade modified the user's /etc/config/openrung")
    status = (root / "usr/lib/opkg/status").read_text(errors="replace")
    blocks = re.split(r"\n\s*\n", status)
    installed = [b for b in blocks if re.search(r"(?m)^Package: openrung-client$", b)]
    if len(installed) != 1 or not re.search(r"(?m)^Version: 9\.9\.9\.1-r1$", installed[0]):
        fail("opkg status does not show openrung-client 9.9.9.1-r1 after upgrade")
    actions = action_log.read_text().splitlines()
    if len(actions) != 1 or "enable" not in actions[0] or "restart" in actions[0]:
        fail(f"disabled user configuration should only invoke init enable on upgrade, got {actions}")
    print("PASS real opkg install -> upgrade: 9.9.9.0-r1 to 9.9.9.1-r1")
    print("PASS UCI preservation: /etc/config/openrung SHA256 unchanged across upgrade")

    # Reinstall the exact same package version, as the public installer must refresh
    # corrected assets even when 9.9.9.1-r1 is already installed.
    with tarfile.open(new_ipk, "r:gz") as package:
        data_member = package.extractfile("./data.tar.gz")
        if data_member is None:
            fail("new IPK is missing data.tar.gz")
        with tarfile.open(fileobj=io.BytesIO(data_member.read()), mode="r:gz") as data_tar:
            binary_member = data_tar.extractfile("./usr/libexec/openrung-client.bin")
            if binary_member is None:
                fail("new IPK is missing the client executable")
            expected_binary_hash = hashlib.sha256(binary_member.read()).hexdigest()
    binary_path = root / "usr/libexec/openrung-client.bin"
    binary_path.write_bytes(b"same-version-reinstall-sentinel")
    action_log.write_text("")
    chroot(root, "opkg install --force-reinstall /tmp/openrung-client-9.9.9.1-r1.ipk")
    actual_binary_hash = hashlib.sha256(binary_path.read_bytes()).hexdigest()
    if actual_binary_hash != expected_binary_hash:
        fail("opkg --force-reinstall did not replace the installed client binary")
    if hashlib.sha256(config.read_bytes()).hexdigest() != before:
        fail("same-version reinstall modified the user's UCI configuration")
    actions = action_log.read_text().splitlines()
    if len(actions) != 1 or "enable" not in actions[0] or "restart" in actions[0]:
        fail(f"same-version reinstall should only invoke init enable for disabled config, got {actions}")
    print("PASS same-version reinstall: installed 9.9.9.1-r1 binary refreshed")
    print("PASS same-version reinstall: user UCI configuration preserved")
    print("PASS postinst: init enable hook executed; service start intentionally suppressed in chroot")
    print("CONFIG_SHA256=" + after)

if __name__ == "__main__":
    main()
