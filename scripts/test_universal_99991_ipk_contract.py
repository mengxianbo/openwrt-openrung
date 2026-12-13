#!/usr/bin/env python3
"""Validate Universal 9.9.9.1 IPK payloads and exercise their postinst upgrade contract."""
from __future__ import annotations

import hashlib
import io
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path

ROOT = Path.cwd()
ARTIFACTS = ROOT / "artifacts"
EXPECTED = {
    "x86_64": "openrung-client_9.9.9.1-r1_openwrt-opkg_x86_64.ipk",
    "aarch64_generic": "openrung-client_aarch64_generic.ipk",
    "arm_cortex-a15_neon-vfpv4": "openrung-client_arm_cortex-a15_neon-vfpv4.ipk",
    "arm_xscale": "openrung-client_arm_xscale.ipk",
}
REQUIRED_DATA = {
    "./etc/config/openrung",
    "./etc/init.d/openrung",
    "./usr/libexec/openrung-client.bin",
    "./usr/bin/openrung-client",
}
FORBIDDEN = ("xiejianxian-logo.svg",)

def fail(message: str) -> None:
    raise SystemExit("FAIL: " + message)

def nested_tar(outer: tarfile.TarFile, name: str) -> tarfile.TarFile:
    member = outer.extractfile(name)
    if member is None:
        fail(f"missing {name}")
    return tarfile.open(fileobj=io.BytesIO(member.read()), mode="r:gz")

def parse_control(raw: bytes) -> dict[str, str]:
    result: dict[str, str] = {}
    for line in raw.decode().splitlines():
        if line and not line[0].isspace() and ":" in line:
            key, value = line.split(":", 1)
            result[key] = value.strip()
    return result

def make_chroot() -> Path:
    tmp = Path(tempfile.mkdtemp(prefix="openrung-postinst-chroot-"))
    for d in ("bin", "usr/bin", "etc/init.d", "etc/config", "var/log", "tmp"):
        (tmp / d).mkdir(parents=True, exist_ok=True)
    shell = Path("/bin/sh")
    shutil.copy2(shell, tmp / "bin/sh")
    deps = subprocess.check_output(["ldd", str(shell)], text=True, stderr=subprocess.STDOUT)
    for line in deps.splitlines():
        m = re.search(r"=>\s+(/[^ ]+)|^\s*(/[^ ]+)\s+\(", line)
        if not m:
            continue
        src = Path(m.group(1) or m.group(2))
        if src.exists():
            dst = tmp / str(src).lstrip("/")
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
    (tmp / "usr/bin/uci").write_text("""#!/bin/sh
[ "$1" = "-q" ] && shift
[ "$1" = "get" ] || exit 1
[ "$2" = "openrung.main.enabled" ] || exit 1
while IFS= read -r line; do
    case "$line" in
        *"option enabled "*)
            value=${line#*\\'}
            value=${value%%\\'*}
            printf '%s\\n' "$value"
            exit 0
            ;;
    esac
done < /etc/config/openrung
exit 1
""")
    (tmp / "usr/bin/uci").chmod(0o755)
    (tmp / "etc/init.d/openrung").write_text("""#!/bin/sh
printf '%s\\n' "$*" >> /var/log/openrung-actions
""")
    (tmp / "etc/init.d/openrung").chmod(0o755)
    return tmp

def run_postinst_contract(script: bytes) -> None:
    root = make_chroot()
    try:
        post = root / "tmp/postinst-pkg"
        post.write_bytes(script)
        post.chmod(0o755)
        config = root / "etc/config/openrung"
        fixture = """config openrung 'main'
    option enabled '1'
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
        # Disabled configuration: enable init integration, but do not restart.
        config.write_text(fixture.replace("option enabled '1'", "option enabled '0'"))
        before = hashlib.sha256(config.read_bytes()).hexdigest()
        subprocess.run(["chroot", str(root), "/bin/sh", "/tmp/postinst-pkg"],
                       check=True, env={"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "IPKG_INSTROOT": ""})
        actions = (root / "var/log/openrung-actions").read_text().splitlines()
        if actions != ["enable"]:
            fail(f"disabled config should only enable init script, got {actions}")
        if hashlib.sha256(config.read_bytes()).hexdigest() != before:
            fail("postinst changed disabled user's UCI configuration")

        # Enabled configuration: restart is requested; every user option remains byte-identical.
        (root / "var/log/openrung-actions").write_text("")
        config.write_text(fixture)
        before = hashlib.sha256(config.read_bytes()).hexdigest()
        subprocess.run(["chroot", str(root), "/bin/sh", "/tmp/postinst-pkg"],
                       check=True, env={"PATH": "/usr/bin:/bin", "IPKG_INSTROOT": ""})
        actions = (root / "var/log/openrung-actions").read_text().splitlines()
        if actions != ["enable", "restart"]:
            fail(f"enabled config should enable and restart, got {actions}")
        if hashlib.sha256(config.read_bytes()).hexdigest() != before:
            fail("postinst changed user's UCI configuration")

        # Offline image-root invocation must not touch the target init system.
        (root / "var/log/openrung-actions").write_text("")
        subprocess.run(["chroot", str(root), "/bin/sh", "/tmp/postinst-pkg"],
                       check=True, env={"PATH": "/usr/bin:/bin", "IPKG_INSTROOT": "/offline-root"})
        if (root / "var/log/openrung-actions").read_text():
            fail("offline-root postinst unexpectedly touched init system")
    finally:
        shutil.rmtree(root)

def main() -> None:
    if os.geteuid() != 0:
        fail("run this chroot-based contract test as root")
    if not ARTIFACTS.is_dir():
        fail("artifacts/ directory not found")
    found: set[str] = set()
    script_reference: bytes | None = None
    manifest: list[str] = []
    for arch, filename in EXPECTED.items():
        path = ARTIFACTS / filename
        if not path.is_file():
            fail(f"missing expected IPK: {filename}")
        with tarfile.open(path, "r:gz") as outer:
            control_tar = nested_tar(outer, "./control.tar.gz")
            data_tar = nested_tar(outer, "./data.tar.gz")
            control_member = control_tar.extractfile("./control")
            if control_member is None:
                fail(f"{filename}: missing control metadata")
            meta = parse_control(control_member.read())
            if meta.get("Package") != "openrung-client":
                fail(f"{filename}: wrong package name {meta.get('Package')}")
            if meta.get("Version") != "9.9.9.1-r1":
                fail(f"{filename}: wrong package version {meta.get('Version')}")
            if meta.get("Architecture") != arch:
                fail(f"{filename}: wrong architecture {meta.get('Architecture')}")
            conffiles = control_tar.extractfile("./conffiles")
            if conffiles is None or conffiles.read().decode().splitlines() != ["/etc/config/openrung"]:
                fail(f"{filename}: /etc/config/openrung is not declared as the sole conffile")
            postinst = control_tar.extractfile("./postinst-pkg")
            if postinst is None:
                fail(f"{filename}: missing postinst-pkg")
            post_bytes = postinst.read()
            if script_reference is None:
                script_reference = post_bytes
            elif post_bytes != script_reference:
                fail(f"{filename}: postinst-pkg differs across architectures")
            members = {m.name for m in data_tar.getmembers() if m.isfile()}
            missing = REQUIRED_DATA - members
            if missing:
                fail(f"{filename}: missing payload files {sorted(missing)}")
            if any(any(token in name for token in FORBIDDEN) for name in members):
                fail(f"{filename}: forbidden legacy logo included")
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        manifest.append(f"{digest}  {filename}")
        luci_filename = {
            "x86_64": "luci-app-openrung_9.9.9.1-r1_openwrt-opkg_all.ipk",
            "aarch64_generic": "luci-app-openrung_all_aarch64_generic.ipk",
            "arm_cortex-a15_neon-vfpv4": "luci-app-openrung_all_arm_cortex-a15_neon-vfpv4.ipk",
            "arm_xscale": "luci-app-openrung_all_arm_xscale.ipk",
        }[arch]
        luci_path = ARTIFACTS / luci_filename
        if not luci_path.is_file():
            fail(f"missing expected LuCI IPK: {luci_filename}")
        with tarfile.open(luci_path, "r:gz") as luci_outer:
            luci_control = nested_tar(luci_outer, "./control.tar.gz")
            luci_member = luci_control.extractfile("./control")
            if luci_member is None:
                fail(f"{luci_filename}: missing control metadata")
            luci_meta = parse_control(luci_member.read())
            if luci_meta.get("Package") != "luci-app-openrung":
                fail(f"{luci_filename}: wrong package name")
            if luci_meta.get("Version") != "9.9.9.1-r1" or luci_meta.get("Architecture") != "all":
                fail(f"{luci_filename}: wrong LuCI version or architecture")
            luci_data = nested_tar(luci_outer, "./data.tar.gz")
            luci_members = {m.name for m in luci_data.getmembers() if m.isfile()}
            if any("xiejianxian-logo.svg" in name for name in luci_members):
                fail(f"{luci_filename}: forbidden legacy logo included")
        luci_digest = hashlib.sha256(luci_path.read_bytes()).hexdigest()
        manifest.append(f"{luci_digest}  {luci_filename}")
        found.add(arch)
        print(f"PASS IPK {arch}: client={digest} luci={luci_digest}")
    if found != set(EXPECTED):
        fail("not all expected architectures were inspected")
    if script_reference is None:
        fail("no postinst script found")
    run_postinst_contract(script_reference)
    print("PASS postinst contract: disabled/enabled/offline-root behavior and byte-for-byte UCI preservation")
    out = ARTIFACTS / "IPK-SHA256SUMS-verified"
    out.write_text("\n".join(manifest) + "\n")
    print(f"WROTE {out}")

if __name__ == "__main__":
    main()
