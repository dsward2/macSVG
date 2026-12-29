"""Tests for macsvg-relay.py:  python3 relay/test_relay.py"""

import asyncio
import hashlib
import hmac
import importlib.util
import json
import os
import socket
import stat
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
PROGRAM = os.path.join(os.path.dirname(os.path.abspath(__file__)), "macsvg-relay.py")
spec = importlib.util.spec_from_file_location("relay", PROGRAM)
relay = importlib.util.module_from_spec(spec)
spec.loader.exec_module(relay)

KEY = "ABCD-EFGH-JKLM-NPQR-STUV"
SECRET = "s" * 32


def free_ports(count):
    """The first of some free ports side by side"""
    for start in range(20000 + os.getpid() * 40 % 20000, 60000, count + 1):
        sockets = []
        try:
            for port in range(start, start + count):
                one = socket.socket()
                sockets.append(one)
                one.bind(("127.0.0.1", port))
            return start
        except OSError:
            pass
        finally:
            for one in sockets:
                one.close()


class Owner:
    """What macSVG does on the Mac that shares"""

    def __init__(self, port, key=KEY):
        self.port, self.key = port, key

    async def open(self, request):
        self.reader, self.writer = await asyncio.open_connection("127.0.0.1", self.port)
        name, version, nonce = (await self.reader.readline()).decode().split()
        assert (name, version) == ("macSVG-relay", "1")
        body = json.dumps(request)
        proof = hmac.new(relay.clean_key(self.key).encode(), (nonce + "\n" + body).encode(), hashlib.sha256).hexdigest()
        self.writer.write((proof + " " + body + "\n").encode())
        return await self.line()

    async def share(self, port=None, secret=SECRET):
        return await self.open({"do": "share", "port": port, "secret": secret})

    async def line(self):
        return json.loads(await asyncio.wait_for(self.reader.readline(), 5) or "null")

    def send(self, message):
        self.writer.write((json.dumps(message) + "\n").encode())


class RelayTests(unittest.TestCase):
    def run_relay(self, test, documents=3):
        async def run():
            port = free_ports(documents + 1)
            self.relay = relay.Relay(KEY, port, documents, "127.0.0.1")
            server = await self.relay.start()
            try:
                await asyncio.wait_for(test(port), 50)
            finally:
                server.close()
                for document in list(self.relay.documents.values()):
                    self.relay.forget(document)
        asyncio.run(run())

    async def join(self, owner, port):
        """Someone who joins, and the connection that the owner makes for them"""
        guest = await asyncio.open_connection("127.0.0.1", port)
        told = await owner.line()
        self.assertEqual(told["address"], "127.0.0.1")
        way = Owner(owner.port)
        self.assertEqual(await way.open({"do": "take", "guest": told["guest"]}), {"taken": 1})
        return guest, way

    async def is_closed(self, reader):
        try:
            return await asyncio.wait_for(reader.read(), 8) == b""
        except OSError:
            return True

    def test_data_in_both_directions(self):
        async def test(port):
            owner = Owner(port)
            number = (await owner.share())["port"]
            self.assertIn(number, range(port + 1, port + 4))
            for _ in range(3):
                (reader, writer), way = await self.join(owner, number)
                data = os.urandom(3 << 20)
                async def send(writer):
                    writer.write(data)
                    await writer.drain()
                got = await asyncio.gather(way.reader.readexactly(len(data)), reader.readexactly(len(data)), send(writer), send(way.writer))
                self.assertTrue(got[0] == data and got[1] == data)
                # The end arrives after the last data
                way.writer.write(b"goodbye")
                way.writer.close()
                self.assertEqual(await asyncio.wait_for(reader.read(), 8), b"goodbye")
                writer.close()
        self.run_relay(test)

    def test_bytes_before_the_owner_is_there(self):
        async def test(port):
            owner = Owner(port)
            number = (await owner.share())["port"]
            reader, writer = await asyncio.open_connection("127.0.0.1", number)
            writer.write(b"early")
            told = await owner.line()
            await asyncio.sleep(0.2)
            way = Owner(port)
            await way.open({"do": "take", "guest": told["guest"]})
            self.assertEqual(await way.reader.readexactly(5), b"early")
            # Nobody else can take the same person
            self.assertEqual(await Owner(port).open({"do": "take", "guest": told["guest"]}), {"error": "gone"})
            self.assertEqual(await Owner(port).open({"do": "take", "guest": ["x"]}), {"error": "gone"})
        self.run_relay(test)

    def test_wrong_keys(self):
        async def test(port):
            self.assertIn("port", await Owner(port, "abcdefghjklmnpqrstuv").share())
            for _ in range(relay.LARGEST_NUMBER_OF_WRONG_KEYS):
                self.assertEqual(await Owner(port, "WRONG").share(), {"error": "key"})
            reader, _ = await asyncio.open_connection("127.0.0.1", port)
            self.assertTrue(await self.is_closed(reader), "blocked")
        self.run_relay(test)

    def test_proof_of_another_connection(self):
        async def test(port):
            reader, writer = await asyncio.open_connection("127.0.0.1", port)
            await reader.readline()
            body = '{"do":"share"}'
            proof = hmac.new(relay.clean_key(KEY).encode(), ("0" * 32 + "\n" + body).encode(), hashlib.sha256).hexdigest()
            writer.write((proof + " " + body + "\n").encode())
            self.assertEqual(json.loads(await reader.readline()), {"error": "key"})
        self.run_relay(test)

    def test_nonsense(self):
        async def test(port):
            for data in [b"\n", b"GET / HTTP/1.1\r\n\r\n", b"\x16\x03\x01" + bytes(300), b"x" * 200000, b"\xff\xfe \xff\n"]:
                reader, writer = await asyncio.open_connection("127.0.0.1", port)
                await reader.readline()
                writer.write(data)
                writer.write_eof()
                try:
                    await asyncio.wait_for(reader.read(), 8)
                except OSError:
                    pass
            self.relay.wrong_keys = {}
            for request in [[], 5, {}, {"do": "x"}, {"do": "share"}, {"do": "share", "secret": "short"}, {"do": "share", "secret": 7}]:
                self.assertIn(await Owner(port).open(request), [None, {"error": "version"}], request)
            for number in ["7", -1, 1 << 70, True, 80]:
                self.assertIn("port", await Owner(port).share(number, "%032d" % 1), number)
                await asyncio.sleep(0.05)
        self.run_relay(test, documents=8)

    def test_same_port_after_a_loss(self):
        async def test(port):
            owner = Owner(port)
            number = (await owner.share())["port"]
            (reader, _), way = await self.join(owner, number)
            owner.writer.close()
            await asyncio.sleep(0.2)
            # Those who have joined stay, and new ones are refused
            way.writer.write(b"still here")
            self.assertEqual(await reader.readexactly(10), b"still here")
            new, _ = await asyncio.open_connection("127.0.0.1", number)
            self.assertTrue(await self.is_closed(new))
            # Someone else does not get it
            other = await Owner(port).share(number, "o" * 32)
            self.assertNotEqual(other["port"], number)
            again = Owner(port)
            self.assertEqual(await again.share(number), {"port": number})
            await self.join(again, number)
            # The relay may not have noticed the loss yet
            third = Owner(port)
            self.assertEqual(await third.share(number), {"port": number})
            self.assertTrue(await self.is_closed(again.reader))
            await self.join(third, number)
        self.run_relay(test)

    def test_all_ports_in_use(self):
        async def test(port):
            owners = [Owner(port) for _ in range(3)]
            numbers = [(await o.share(None, str(i) * 32))["port"] for i, o in enumerate(owners)]
            self.assertEqual(len(set(numbers)), 3)
            self.assertEqual(await Owner(port).share(None, "n" * 32), {"error": "full"})
            (reader, _), way = await self.join(owners[1], numbers[1])
            # One who has ended makes room at once, and one who is lost only if there is no other way
            owners[1].send({"do": "end"})
            await asyncio.sleep(0.2)
            self.assertEqual(await Owner(port).share(None, "n" * 32), {"port": numbers[1]})
            way.writer.write(b"goodbye")
            way.writer.close()
            self.assertEqual(await asyncio.wait_for(reader.read(), 8), b"goodbye")
        self.run_relay(test)

    def test_lost_one_makes_room(self):
        async def test(port):
            owner = Owner(port)
            await owner.share()
            owner.writer.close()
            await asyncio.sleep(0.2)
            self.assertIn("port", await Owner(port).share(None, "n" * 32))
        self.run_relay(test, documents=1)

    def test_port_of_another_program(self):
        async def test(port):
            with socket.socket() as one, socket.socket() as other:
                for number, program in [(1, one), (2, other)]:
                    program.bind(("127.0.0.1", port + number))
                    program.listen()
                owner = Owner(port)
                self.assertEqual(await owner.share(port + 1), {"port": port + 3})
                owner.send({"do": "signal"})
                self.assertEqual(await owner.line(), {"signal": 1})
                self.assertEqual(await Owner(port).share(None, "n" * 32), {"error": "full"})
                self.assertFalse(owner.writer.is_closing())
        self.run_relay(test, documents=3)

    def test_signals_and_limits(self):
        async def test(port):
            owner = Owner(port)
            number = (await owner.share())["port"]
            owner.send({"do": "signal"})
            self.assertEqual(await owner.line(), {"signal": 1})
            for _ in range(relay.LARGEST_NUMBER_FROM_ONE_ADDRESS):
                await asyncio.open_connection("127.0.0.1", number)
                self.assertIn("guest", await owner.line())
            more, _ = await asyncio.open_connection("127.0.0.1", number)
            self.assertTrue(await self.is_closed(more))
        self.run_relay(test)

    def test_nobody_takes_the_person(self):
        async def test(port):
            relay.TIME_TO_TAKE = 0.3
            try:
                owner = Owner(port)
                number = (await owner.share())["port"]
                reader, _ = await asyncio.open_connection("127.0.0.1", number)
                self.assertTrue(await self.is_closed(reader))
                self.assertEqual([len(d.guests) for d in self.relay.documents.values()], [0])
            finally:
                relay.TIME_TO_TAKE = 10
        self.run_relay(test)

    def test_silent_owner(self):
        async def test(port):
            relay.TIME_SILENT = 0.3
            try:
                owner = Owner(port)
                await owner.share()
                self.assertTrue(await self.is_closed(owner.reader))
                self.assertIsNone(next(iter(self.relay.documents.values())).owner)
            finally:
                relay.TIME_SILENT = 40
        self.run_relay(test)

    def test_slow_receiver_holds_up_the_sender(self):
        async def test(port):
            owner = Owner(port)
            number = (await owner.share())["port"]
            (_, writer), way = await self.join(owner, number)
            sent = 0
            try:
                while sent < 200 << 20:
                    writer.write(bytes(1 << 20))
                    await asyncio.wait_for(writer.drain(), 1)
                    sent += 1 << 20
            except asyncio.TimeoutError:
                pass
            self.assertLess(sent, 50 << 20, "The relay does not keep it all")
        self.run_relay(test)

    def test_addresses(self):
        class Writer:
            def __init__(self, address): self.address = address
            def get_extra_info(self, name): return (self.address, 1, 0, 0)
        self.assertEqual(relay.address_of(Writer("::ffff:192.0.2.7")), "192.0.2.7")
        self.assertEqual(relay.address_of(Writer("fe80::1%en0")), "fe80::1")
        self.assertEqual(relay.group_of("2001:db8:1:2:3::4"), relay.group_of("2001:db8:1:2:9::9"))
        self.assertNotEqual(relay.group_of("192.0.2.7"), relay.group_of("192.0.2.8"))

    def test_program(self):
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "key.txt")
            port = free_ports(3)
            command = [sys.executable, "-u", PROGRAM, "--host", "127.0.0.1", "--port", str(port), "--documents", "2", "--key-file", path]
            keys = []
            for _ in range(2):
                process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
                try:
                    lines = [process.stdout.readline() for _ in range(6)]
                    keys.append(next(line.split()[-1] for line in lines if "Access key:" in line))
                    self.assertIn("port", asyncio.run(Owner(port, keys[-1]).share()))
                finally:
                    process.terminate()
                    process.communicate()
            self.assertEqual(keys[0], keys[1], "The key stays")
            if os.name == "posix":
                self.assertEqual(stat.S_IMODE(os.stat(path).st_mode), 0o600)
            with open(path, "w") as file:
                file.write("short")
            self.assertNotEqual(subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE).returncode, 0)


if __name__ == "__main__":
    unittest.main(warnings="ignore")
