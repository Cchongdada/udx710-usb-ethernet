#!/usr/bin/env python3
"""Install from a verified local release; never flash or reboot the device."""
import argparse
import base64
import hashlib
import ipaddress
import json
import pathlib
import re
import secrets
import shlex
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parent
D = '/mnt/userdata/codex-usb-test'
WWW = '/home/root/9527/www'
BACKUPS = '/mnt/userdata/link-cpe-backups'


class Terminal:
    def __init__(self, host):
        import websocket
        ipaddress.IPv4Address(host)
        self.ws = websocket.create_connection(
            f'ws://{host}:7681/ws', subprotocols=['tty'], timeout=8,
            origin=f'http://{host}:7681', http_proxy_host=None)
        self.ws.send(json.dumps({'AuthToken': ''}))
        self.run('stty -echo')

    def run(self, command, timeout=35):
        # Keep each tty line below the embedded shell's input limit.
        if len(command.encode()) > 1750:
            raise ValueError('Remote command exceeds tty input limit')
        marker = 'LINK_' + secrets.token_hex(8)
        self.ws.send_binary(b'0' + ('printf "\\n' + marker + '_BEGIN\\n"; ' + command + '; _link_rc=$?; printf "\\n' +
                            marker + ':%s\\n" "$_link_rc"\n').encode())
        data = b''
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            value = self.ws.recv()
            if isinstance(value, bytes) and value[:1] == b'0':
                data += value[1:]
                if len(data) > 2_000_000:
                    raise RuntimeError('Remote output limit exceeded')
                normalized = data.replace(b'\r', b'')
                match = re.search(rb'\n' + marker.encode() + rb':(\d+)\n', normalized)
                if match:
                    begin = re.search(rb'\n' + marker.encode() + rb'_BEGIN\n', normalized)
                    if not begin:
                        raise RuntimeError('Missing terminal start marker')
                    text = normalized[begin.end():match.start()].decode('utf-8', 'replace')
                    if int(match.group(1)):
                        raise RuntimeError(f'Remote command failed ({match.group(1).decode()}): {text[-1200:]}')
                    return text
        raise TimeoutError('Remote command timed out; no automatic retry of writes')

    def upload(self, target, data):
        q = shlex.quote(target)
        self.run(f'mkdir -p {shlex.quote(str(pathlib.PurePosixPath(target).parent))}; : > {q}.b64')
        encoded = base64.b64encode(data).decode()
        for offset in range(0, len(encoded), 1300):
            self.run(f"printf '%s' '{encoded[offset:offset+1300]}' >> {q}.b64")
        self.run(f'base64 -d {q}.b64 > {q} && rm -f {q}.b64')

    def close(self):
        try:
            self.ws.send_binary(b'0stty echo\n')
        finally:
            self.ws.close()


def preflight(t):
    p = json.loads((ROOT / 'profiles.json').read_text(encoding='utf-8'))
    checks = [('[ "$(id -u)" = 0 ]', 'root terminal'),
              (f'[ "$(uname -m)" = {shlex.quote(p["machine"])} ]', 'aarch64'),
              (f'[ "$(uname -r)" = {shlex.quote(p["release"])} ]', 'exact kernel release'),
              (f'grep -Fq {shlex.quote(p["kernel_build"])} /proc/version', 'kernel build'),
              ('[ -e /sys/class/udc/29100000.dwc3 ] && [ -d /sys/firmware/devicetree/base/extcon_usb0 ]', 'USB controller'),
              ('[ -x /home/root/9527/main ] && [ -r /home/root/9527/www/index.js ] && [ -r /home/root/9527/www/layui/layui.js ]', 'existing Kirito-compatible panel'),
              ('[ -x /home/root/busybox-aarch64 ] && /home/root/busybox-aarch64 httpd --help >/dev/null 2>&1', 'BusyBox httpd')]
    for command, label in checks:
        # BusyBox help commonly returns 0 or 1; check applet existence separately.
        if label == 'BusyBox httpd':
            command = '[ -x /home/root/busybox-aarch64 ] && /home/root/busybox-aarch64 --list | grep -qx httpd'
        t.run(command)
        print('OK:', label, flush=True)
    for command in ['sha256sum', 'base64', 'tar', 'ip', 'iptables', 'insmod', 'rmmod',
                    'udhcpd', 'dbus-send', 'connmanctl', 'curl', 'nohup', 'setsid']:
        t.run('command -v ' + command + ' >/dev/null')
    t.run(f'[ -c {p["boot_device"]} ] && [ "$(sha256sum {p["boot_device"]} | cut -d " " -f1)" = {p["boot_sha256"]} ]', timeout=60)
    print('OK: exact boot image fingerprint (read only)', flush=True)
    free = t.run("df -Pk /mnt/userdata | tail -1 | awk '{print $4}'").strip()
    if not free.isdigit() or int(free) < 131072:
        raise RuntimeError('At least 128 MiB free space is required in /mnt/userdata')
    for priority in (410, 411, 412):
        t.run(f'ip -6 rule | grep "^{priority}:" | grep -v "lookup 167" > /dev/null && false || [ "$(ip -6 rule | grep "^{priority}:" | grep -v "lookup 167" | wc -l)" = 0 ]')
    print('Preflight passed. No USB role or network settings changed.', flush=True)


def payload():
    manifest_path = ROOT / 'SHA256SUMS.json'
    if not manifest_path.is_file():
        raise RuntimeError('Use the Release installation ZIP, not GitHub Source code ZIP. It includes the verified runtime.')
    expected = json.loads(manifest_path.read_text(encoding='utf-8'))
    files = {}
    for relative, digest in expected.items():
        path = pathlib.PurePosixPath(relative)
        if path.is_absolute() or '..' in path.parts or path.parts[0] not in ('payload', 'runtime', 'scripts'):
            raise RuntimeError('Invalid release manifest path')
        data = (ROOT / relative).read_bytes()
        if hashlib.sha256(data).hexdigest() != digest:
            raise RuntimeError('Checksum mismatch: ' + relative)
        if path.parts[0] in ('payload', 'runtime'):
            remote = '/'.join(path.parts[1:])
            if not (remote.startswith('mnt/userdata/codex-usb-test/') or
                    remote.startswith('home/root/9527/www/') or
                    remote in ('etc/rc5.d/S99zy-codex-cpe-panel', 'etc/rc5.d/S99zz-codex-cpe')):
                raise RuntimeError('Disallowed destination')
            if remote in files:
                raise RuntimeError('Duplicate destination')
            files[remote] = data
    required = ('abi_selftest.ko', 'mii.ko', 'udx710_host_probe.ko',
                'r8152-rtl8153-noreset.ko', 'r8152-rtl8156-dual.ko', 'dnsmasq',
                'miniupnpd', 'usb-select-vendor', 'kmsg-recorder', 'cpe-dns', 'pd-probe')
    for name in required:
        if f'mnt/userdata/codex-usb-test/{name}' not in files:
            raise RuntimeError('Missing runtime: ' + name)
    return files


def install(t):
    files = payload()
    original = base64.b64decode(t.run('base64 ' + WWW + '/index.js')).decode('utf-8')
    # Update only the local status renderer; do not redistribute original code.
    original = re.sub(r'if\(data\.ambr\.qci\)\{.*?\}else\{.*?\}',
                      "document.getElementById('networkStatus').textContent=window.cpeHealthLabel||'读取连接状态';", original)
    files['home/root/9527/www/legacy.js'] = original.encode('utf-8')
    identity = time.strftime('%Y%m%d-%H%M%S', time.gmtime()) + '-' + secrets.token_hex(4)
    stage = '/mnt/userdata/.link-cpe-stage-' + identity
    backup = BACKUPS + '/' + identity
    t.run(f'mkdir -m 700 {stage}')
    print('Uploading verified files; this can take several minutes.', flush=True)
    for i, (relative, data) in enumerate(sorted(files.items()), 1):
        t.upload(stage + '/files/' + relative, data)
        print(f'[{i}/{len(files)}] {pathlib.PurePosixPath(relative).name}', flush=True)
    checksums = ''.join(hashlib.sha256(data).hexdigest() + '  files/' + name + '\n'
                        for name, data in sorted(files.items()))
    t.upload(stage + '/checksums', checksums.encode())
    t.upload(stage + '/destinations', ('\n'.join(sorted(files)) + '\n').encode())
    for name in ('activate.sh', 'restore.sh'):
        t.upload(stage + '/' + name, (ROOT / 'scripts' / name).read_bytes())
    t.run(f'cd {stage} && sha256sum -c checksums >/dev/null')
    t.run(f'LINK_STAGE={stage} LINK_BACKUP={backup} sh {stage}/activate.sh', timeout=90)
    print('Installed. Backup:', backup, flush=True)
    print('No reboot or Host switch was performed. Follow README wiring/startup steps.')


def restore(t):
    saved = t.run(f'cat {D}/archive-backup').strip()
    if not re.fullmatch(re.escape(BACKUPS) + r'/[0-9]{8}-[0-9]{6}-[0-9a-f]{8}', saved):
        raise RuntimeError('No valid archive-install backup pointer; nothing restored')
    t.run(f'LINK_BACKUP={saved} sh {saved}/restore.sh', timeout=90)
    print('Previous files restored. Reboot manually to unload current runtime.')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--host', default='192.168.66.1', choices=['192.168.66.1', '192.168.67.1'])
    action = p.add_mutually_exclusive_group()
    action.add_argument('--install', action='store_true')
    action.add_argument('--restore', action='store_true')
    p.add_argument('--check', action='store_true', help='read-only compatibility check (default)')
    args = p.parse_args()
    if args.check and (args.install or args.restore):
        p.error('--check cannot be combined with a write action')
    if args.install:
        payload()  # Verify local package before opening a device connection.
    t = Terminal(args.host)
    try:
        if args.restore:
            restore(t)
        else:
            preflight(t)
            if args.install:
                install(t)
    finally:
        t.close()


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('STOPPED:', error, file=sys.stderr)
        sys.exit(1)
