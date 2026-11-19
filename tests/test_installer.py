import importlib.util
import json
import pathlib
import tempfile
import unittest
from unittest.mock import patch

ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('installer', ROOT / 'install.py')
installer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(installer)


class InstallerTests(unittest.TestCase):
    def test_source_checkout_refuses_install_without_release_manifest(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(installer, 'ROOT', pathlib.Path(directory)):
            with self.assertRaisesRegex(RuntimeError, 'Release installation ZIP'):
                installer.payload()

    def test_manifest_rejects_traversal_before_reading(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / 'SHA256SUMS.json').write_text(json.dumps({'runtime/../../secret': '0' * 64}))
            with patch.object(installer, 'ROOT', root), self.assertRaisesRegex(RuntimeError, 'Invalid release'):
                installer.payload()

    def test_manifest_rejects_modified_payload(self):
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            (root / 'payload').mkdir()
            (root / 'payload/test').write_text('tampered')
            (root / 'SHA256SUMS.json').write_text(json.dumps({'payload/test': '0' * 64}))
            with patch.object(installer, 'ROOT', root), self.assertRaisesRegex(RuntimeError, 'Checksum mismatch'):
                installer.payload()

    def test_terminal_ignores_prompt_and_handles_crlf(self):
        class WS:
            def send_binary(self, value):
                self.value = value

            def recv(self):
                return b'0/home/root/ttyd # \r\r\nLINK_abc_BEGIN\r\r\n128000\r\r\nLINK_abc:0\r\r\n'
        t = installer.Terminal.__new__(installer.Terminal)
        t.ws = WS()
        with patch.object(installer.secrets, 'token_hex', return_value='abc'):
            self.assertEqual(t.run('echo 128000').strip(), '128000')

    def test_terminal_propagates_nonzero_exit(self):
        class WS:
            def send_binary(self, value):
                pass

            def recv(self):
                return b'0\nLINK_abc_BEGIN\nunsupported\nLINK_abc:1\n'
        t = installer.Terminal.__new__(installer.Terminal)
        t.ws = WS()
        with patch.object(installer.secrets, 'token_hex', return_value='abc'):
            with self.assertRaisesRegex(RuntimeError, 'unsupported'):
                t.run('false')

    def test_bad_preflight_stops_immediately(self):
        class T:
            calls = []

            def run(self, command, **kwargs):
                self.calls.append(command)
                raise RuntimeError('not root')
        t = T()
        with self.assertRaisesRegex(RuntimeError, 'not root'):
            installer.preflight(t)
        self.assertEqual(len(t.calls), 1)
        self.assertNotIn('insmod', t.calls[0])


if __name__ == '__main__':
    unittest.main()
