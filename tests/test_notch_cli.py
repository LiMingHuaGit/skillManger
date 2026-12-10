import importlib.util
import json
from pathlib import Path
import socket
import sys
import tempfile
import threading
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('notch_cli', ROOT / 'skillManger/AgentResources/skill-manager-notes.py')
cli = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cli)


class NotchCLITests(unittest.TestCase):
    def test_text_stdin_file_and_relative_shelf_paths(self):
        args = cli.parser().parse_args(['append', 'active', '--text', '中文', '--no-newline'])
        self.assertEqual(cli.request_from(args), {'action': 'append', 'target': 'active', 'text': '中文', 'noNewline': True})
        with tempfile.TemporaryDirectory() as directory:
            file = Path(directory) / 'note.md'
            file.write_text('# 标题\n正文', encoding='utf-8')
            args = cli.parser().parse_args(['add', '--file', str(file), '--select'])
            self.assertEqual(cli.request_from(args)['text'], '# 标题\n正文')
            self.assertTrue(cli.request_from(args)['select'])
        args = cli.parser().parse_args(['update', 'active', '--stdin'])
        import io
        with patch.object(sys, 'stdin', io.StringIO('replacement')):
            self.assertEqual(cli.request_from(args)['text'], 'replacement')
        args = cli.parser().parse_args(['shelf', 'add', 'README.md'])
        self.assertTrue(cli.request_from(args)['paths'][0].startswith('/'))

    def test_fragmented_response_and_utf8_round_trip(self):
        client, server = socket.socketpair()
        seen = []
        def respond():
            with server:
                data = b''
                while not data.endswith(b'\n'):
                    data += server.recv(1024)
                seen.append(json.loads(data))
                for part in (b'{"ok":', b'true,"note":{"text":"', '中文'.encode(), b'"}}\n'):
                    server.sendall(part)
        thread = threading.Thread(target=respond)
        thread.start()
        with patch.object(cli, 'connect', return_value=client):
            result = cli.send({'action': 'add', 'text': '中文'})
        thread.join()
        self.assertEqual(result['note']['text'], '中文')
        self.assertEqual(seen, [{'action': 'add', 'text': '中文'}])

    def test_no_retry_after_truncated_mutation_response(self):
        client, server = socket.socketpair()
        def respond():
            with server:
                server.recv(4096)
        thread = threading.Thread(target=respond)
        thread.start()
        with patch.object(cli, 'connect', return_value=client) as connect:
            with self.assertRaisesRegex(RuntimeError, 'complete response'):
                cli.send({'action': 'add', 'text': 'once'})
            self.assertEqual(connect.call_count, 1)
        thread.join()

    def test_oversized_request_never_connects(self):
        with patch.object(cli, 'connect') as connect:
            with self.assertRaisesRegex(ValueError, '1 MiB'):
                cli.send({'action': 'add', 'text': 'a' * 1048576})
            connect.assert_not_called()


if __name__ == '__main__':
    unittest.main()
