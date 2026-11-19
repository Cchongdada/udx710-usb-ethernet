"""Exercise actual shell transactions inside a disposable BusyBox chroot."""
import hashlib
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


@unittest.skipUnless(hasattr(os, 'geteuid') and os.geteuid() == 0 and shutil.which('busybox'),
                     'requires Linux root and static busybox; CI uses a disposable chroot')
class DeployTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='link-cpe-test-')
        self.root = pathlib.Path(self.temp.name)
        (self.root / 'bin').mkdir()
        self.write('dev/null', b'')
        shutil.copy2(shutil.which('busybox'), self.root / 'bin/busybox')
        for name in ('sh', 'mkdir', 'chmod', 'cp', 'mv', 'rm', 'grep', 'touch', 'sync', 'sha256sum'):
            (self.root / 'bin' / name).symlink_to('busybox')
        self.write('home/root/9527/www/index.html', 'old home')
        self.write('home/root/9527/www/index.js', '// original local author script')
        self.stage = '/mnt/userdata/.link-cpe-stage-test'
        self.backup = '/mnt/userdata/link-cpe-backups/test'
        self.dest = ['home/root/9527/www/index.html', 'mnt/userdata/codex-usb-test/capture.sh',
                     'etc/rc5.d/S99zz-codex-cpe']
        checks = []
        for name in self.dest:
            data = b'new files\n'
            self.write(self.stage + '/files/' + name, data)
            checks.append(hashlib.sha256(data).hexdigest() + '  files/' + name)
        self.write(self.stage + '/checksums', '\n'.join(checks) + '\n')
        self.write(self.stage + '/destinations', '\n'.join(self.dest) + '\n')
        for name in ('activate.sh', 'restore.sh'):
            self.write(self.stage + '/' + name, (ROOT / 'scripts' / name).read_bytes())

    def tearDown(self):
        self.temp.cleanup()

    def write(self, name, data):
        p = self.root / name.lstrip('/')
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data.encode() if isinstance(data, str) else data)

    def read(self, name):
        return (self.root / name.lstrip('/')).read_text()

    def run_script(self, name, backup=None):
        return subprocess.run([shutil.which('chroot') or '/usr/sbin/chroot', str(self.root), '/bin/sh', name],
                              env={'PATH': '/bin', 'LINK_STAGE': self.stage,
                                   'LINK_BACKUP': backup or self.backup},
                              capture_output=True, text=True)

    def test_install_and_restore_preserve_original_files(self):
        r = self.run_script(self.stage + '/activate.sh')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read('home/root/9527/www/index.html'), 'new files\n')
        self.assertEqual(self.read('home/root/9527/www/legacy.js'), '// original local author script')
        self.assertTrue((self.root / 'mnt/userdata/codex-usb-test/enabled').exists())
        r = self.run_script(self.backup + '/restore.sh')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.read('home/root/9527/www/index.html'), 'old home')
        self.assertFalse((self.root / 'etc/rc5.d/S99zz-codex-cpe').exists())
        self.assertFalse((self.root / 'mnt/userdata/codex-usb-test/enabled').exists())

    def test_corrupt_transfer_rolls_back_without_new_hooks(self):
        self.write(self.stage + '/files/' + self.dest[0], 'corrupted transfer')
        r = self.run_script(self.stage + '/activate.sh')
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.read('home/root/9527/www/index.html'), 'old home')
        self.assertFalse((self.root / 'etc/rc5.d/S99zz-codex-cpe').exists())

    def test_existing_usb_mode_and_dns_are_not_reset(self):
        self.write('mnt/userdata/codex-usb-test/capture.sh', 'old runtime')
        self.write('mnt/userdata/codex-usb-test/dns-mode', 'ali\n')
        r = self.run_script(self.stage + '/activate.sh')
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertFalse((self.root / 'mnt/userdata/codex-usb-test/enabled').exists())
        self.assertEqual(self.read('mnt/userdata/codex-usb-test/dns-mode'), 'ali\n')

    def test_symlink_destination_refused(self):
        target = self.root / self.dest[0]
        target.unlink()
        target.symlink_to('/outside')
        r = self.run_script(self.stage + '/activate.sh')
        self.assertNotEqual(r.returncode, 0)


if __name__ == '__main__':
    unittest.main()
