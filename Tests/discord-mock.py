#!/usr/bin/env python3
"""Local fake IPC endpoint only. Never publishes fabricated test activity to Discord."""
import json, os, pathlib, socket, struct, subprocess, sys, tempfile, threading, time

binary = sys.argv[1]
canary = 'PRIVATE_PROFILE_MUST_NOT_BE_LOGGED'
def read_exact(conn, n):
    result = b''
    while len(result) < n:
        data = conn.recv(n - len(result))
        if not data:
            raise EOFError('client disconnected')
        result += data
    return result
def receive(conn):
    op, size = struct.unpack('<II', read_exact(conn, 8))
    assert size <= 65536
    return op, read_exact(conn, size)
def send(conn, op, data, fragment=False):
    if not isinstance(data, bytes):
        data = json.dumps(data).encode()
    frame = struct.pack('<II', op, len(data)) + data
    if fragment:
        for i in range(0, len(frame), 3):
            conn.sendall(frame[i:i+3])
    else:
        conn.sendall(frame)
def server(conn, scenario):
    conn.settimeout(5)
    op, raw = receive(conn)
    assert op == 0 and json.loads(raw) == {'v': 1, 'client_id': '432980957394370572'}
    if scenario == 'oversize':
        conn.sendall(struct.pack('<II', 1, 65537)); return
    if scenario == 'truncated':
        conn.sendall(b'\x01\x00\x00'); return
    if scenario == 'stall':
        time.sleep(2.4); return
    if scenario == 'badjson':
        send(conn, 1, []); return
    if scenario == 'close':
        send(conn, 2, {'message': canary}); return
    send(conn, 3, b'ping', fragment=True)
    assert receive(conn) == (4, b'ping')
    send(conn, 1, {'cmd': 'DISPATCH', 'evt': 'READY', 'data': {'user': {'id': canary}}}, fragment=True)
    op, raw = receive(conn); command = json.loads(raw)
    assert op == 1 and command['cmd'] == 'SET_ACTIVITY'
    args = command['args']; activity = args['activity']
    assert args['pid'] > 0
    assert activity == {'type': 0, 'details': 'Fortnite', 'state': 'In Lobby',
                        'timestamps': {'start': 1700000000},
                        'assets': {'large_image': 'https://raw.githubusercontent.com/JustPatrox/FnMacInstaller/3cc923394d7d33fc627e838d95d4fe0fb4191bb1/Assets/FortniteRPC.png', 'large_text': 'Fortnite'}, 'instance': False}
    if scenario == 'reject':
        send(conn, 1, {'cmd': 'SET_ACTIVITY', 'evt': 'ERROR', 'nonce': command['nonce'], 'data': {'code': 4000, 'message': canary}}); return
    send(conn, 1, {'cmd': 'SET_ACTIVITY', 'nonce': 'unrelated', 'data': {'secret': canary}})
    send(conn, 3, b'activity-ping')
    assert receive(conn) == (4, b'activity-ping')
    send(conn, 1, {'cmd': 'SET_ACTIVITY', 'nonce': command['nonce'], 'data': activity}, fragment=True)
    if scenario == 'festival':
        for song, art, start in [('First by Artist A', 'a', 1700000001), ('Next by Artist B', 'b', 1700000105)]:
            op, raw = receive(conn)
            command = json.loads(raw)
            assert op == 1 and command['cmd'] == 'SET_ACTIVITY' and command['args']['pid'] == args['pid']
            card = command['args']['activity']
            assert card['details'] == 'Playing Festival' and card['state'] == song
            assert card['assets'] == {'large_image': 'https://cdn2.unrealengine.com/' + art + '.jpg', 'large_text': song}
            assert card['timestamps'] == {'start': start}
            send(conn, 1, {'cmd': 'SET_ACTIVITY', 'nonce': command['nonce'], 'data': card})
    op, raw = receive(conn); command = json.loads(raw)
    assert command['args']['activity'] is None and command['args']['pid'] == args['pid']
    send(conn, 1, {'cmd': 'SET_ACTIVITY', 'nonce': command['nonce'], 'data': None})

with tempfile.TemporaryDirectory(prefix='fnrpc-', dir='/tmp') as directory:
    for scenario, expected in [('success', 0), ('festival', 0), ('reject', 2), ('oversize', 1), ('truncated', 1), ('stall', 1), ('badjson', 1), ('close', 1)]:
        path = str(pathlib.Path(directory) / scenario)
        listener = socket.socket(socket.AF_UNIX); listener.bind(path); listener.listen(1)
        errors = []
        def run():
            try:
                conn, _ = listener.accept()
                with conn:
                    server(conn, scenario)
            except Exception as error:
                errors.append(error)
        thread = threading.Thread(target=run, daemon=True); thread.start()
        result = subprocess.run([binary, '--client', path] + (['--festival'] if scenario == 'festival' else []), capture_output=True, text=True, timeout=6)
        thread.join(6); listener.close()
        assert not thread.is_alive() and not errors, (scenario, errors)
        assert result.returncode == expected, (scenario, result.stdout, result.stderr)
        assert canary not in result.stdout + result.stderr
        if scenario == 'success':
            assert result.stdout == 'RPC_ACTIVITY_ACK\nRPC_CLEARED_ACK\n'
        if scenario == 'reject':
            assert result.stdout == 'RPC_REJECTED=4000\n'
        print('DISCORD_TRANSPORT_' + scenario.upper() + '=PASS')
    missing = str(pathlib.Path(directory) / 'missing')
    result = subprocess.run([binary, '--client', missing], capture_output=True, text=True, timeout=3)
    assert result.returncode == 1 and result.stdout == 'RPC_ERROR\n'
    regular = pathlib.Path(directory) / 'regular'; regular.write_text('not a socket')
    link = pathlib.Path(directory) / 'link'; link.symlink_to(regular)
    for path in [str(regular), str(link), directory + '/' + 'x'*150]:
        result = subprocess.run([binary, '--client', path], capture_output=True, text=True, timeout=3)
        assert result.returncode == 1
    print('DISCORD_ENDPOINT_VALIDATION=PASS')
print('DISCORD_TRANSPORT_TESTS=PASS')
