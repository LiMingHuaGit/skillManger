#!/usr/bin/env python3
"""Skill Manager notch CLI. Python 3 standard library only; the app owns storage."""
import argparse
import json
import os
from pathlib import Path
import socket
import stat
import subprocess
import sys
import time


def parser():
    root = argparse.ArgumentParser(description=__doc__)
    root.add_argument('--json', action='store_true', help='Print machine-readable JSON')
    root.add_argument('--no-launch', action='store_true', help='Fail if the app is not running')
    commands = root.add_subparsers(dest='action', required=True)
    commands.add_parser('list')
    commands.add_parser('get').add_argument('target', nargs='?', default='active', help='UUID, 1-based index, or active')
    commands.add_parser('search').add_argument('query')
    for name in ('add', 'append', 'update'):
        command = commands.add_parser(name)
        if name != 'add':
            command.add_argument('target', nargs='?', default='active')
        source = command.add_mutually_exclusive_group(required=True)
        source.add_argument('--text')
        source.add_argument('--file', type=Path, help='Read UTF-8 text from a file')
        source.add_argument('--stdin', action='store_true')
        if name == 'add':
            command.add_argument('--select', action='store_true')
        if name == 'append':
            command.add_argument('--no-newline', action='store_true')
    commands.add_parser('delete').add_argument('target')
    commands.add_parser('panel').add_argument('operation', choices=('open', 'close', 'toggle'))
    shelf = commands.add_parser('shelf').add_subparsers(dest='operation', required=True)
    shelf.add_parser('list')
    shelf.add_parser('add').add_argument('paths', nargs='+', type=Path)
    shelf.add_parser('remove').add_argument('target', help='Shelf UUID (never deletes the original file)')
    shelf.add_parser('clear')
    return root


def request_from(args):
    request = {key: value for key, value in vars(args).items()
               if key not in ('json', 'no_launch', 'file', 'stdin', 'paths') and value is not None}
    if getattr(args, 'file', None) is not None:
        request['text'] = args.file.read_text(encoding='utf-8')
    elif getattr(args, 'stdin', False):
        request['text'] = sys.stdin.read()
    if getattr(args, 'paths', None):
        request['paths'] = [str(path.expanduser().resolve()) for path in args.paths]
    if 'no_newline' in request:
        request['noNewline'] = request.pop('no_newline')
    return request


def connect():
    directory = Path('/tmp') / ('skill-manager-' + str(os.getuid()))
    info = directory.lstat()
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise RuntimeError('IPC directory is not private or owned by this user')
    path = directory / 'notch.sock'
    info = path.lstat()
    if not stat.S_ISSOCK(info.st_mode) or info.st_uid != os.getuid():
        raise RuntimeError('Invalid IPC socket')
    client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    client.settimeout(10)
    try:
        client.connect(str(path))
    except BaseException:
        client.close()
        raise
    return client


def send(request, no_launch=False):
    payload = json.dumps(request, ensure_ascii=False).encode('utf-8') + b'\n'
    if len(payload) > 1048576:
        raise ValueError('Request exceeds 1 MiB')
    try:
        client = connect()
    except (FileNotFoundError, ConnectionRefusedError):
        if no_launch:
            raise RuntimeError('Skill Manager is not running')
        # A symlink installed from the app follows the app when it is updated in place.
        script = Path(__file__).resolve()
        bundle = next((p for p in script.parents if p.suffix == '.app'), None)
        launch = ['open', '-g', str(bundle)] if bundle else ['open', '-g', '-b', 'com.example.skillManger']
        subprocess.run(launch, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        deadline = time.monotonic() + 10
        while True:
            try:
                client = connect()
                break
            except (FileNotFoundError, ConnectionRefusedError):
                if time.monotonic() >= deadline:
                    raise RuntimeError('App started but command service did not become ready')
                time.sleep(0.1)
    # Never retry after sending a mutation: a lost response does not mean it failed.
    with client:
        client.sendall(payload)
        client.shutdown(socket.SHUT_WR)
        response = bytearray()
        while not response.endswith(b'\n'):
            chunk = client.recv(65536)
            if not chunk:
                raise RuntimeError('Connection closed before a complete response; inspect state before retrying')
            response.extend(chunk)
            if len(response) > 16 * 1024 * 1024:
                raise RuntimeError('Response exceeds 16 MiB')
    return json.loads(response)


def main():
    # Allow these global flags before or after a subcommand.
    argv = sys.argv[1:]
    flags, remaining = [], []
    is_value = False
    for arg in argv:
        if not is_value and arg in ('--json', '--no-launch'):
            flags.append(arg)
            continue
        remaining.append(arg)
        is_value = not is_value and arg in ('--text', '--file')
    argv = flags + remaining
    args = parser().parse_args(argv)
    try:
        response = send(request_from(args), args.no_launch)
        if not response.get('ok'):
            raise RuntimeError(response.get('error', 'Command failed'))
        if args.json:
            print(json.dumps(response, ensure_ascii=False, indent=2))
        elif 'note' in response:
            print(response['note']['text'])
        elif 'notes' in response:
            for note in response['notes']:
                print(f"{note['index']}\t{note['id']}\t{note['title']}")
        else:
            print(json.dumps(response, ensure_ascii=False, indent=2))
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        if args.json:
            print(json.dumps({'ok': False, 'error': str(error)}, ensure_ascii=False))
        else:
            print(f'Error: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
