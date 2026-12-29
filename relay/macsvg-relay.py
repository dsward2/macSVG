#!/usr/bin/env python3
"""Relay for shared macSVG documents

People can join a shared document over the internet through this program if the router of the one who shares cannot
open a port. Run it on a computer that everyone can reach, such as a small rented server. It needs Python 3.8 or
later, and nothing else.

    python3 macsvg-relay.py

At the first start, it makes an access key, and prints it. In macSVG, choose File > Share Document, turn on "Allow
people on the internet", choose "Use a relay", and type the address of this computer and the key. The people who join
need neither: the invitation link has everything.

Its firewall must let these TCP ports through: 8475 for those who share, and 8476 to 8495 for those who join, one for
each document that is shared at the same time. --port and --documents change that.

The relay only passes on encrypted data. It cannot read the documents, and does not have the invitation codes. It does
see the internet addresses of the people, and when and how much they send. It writes nothing to disk but the key.
"""

import argparse
import asyncio
import hashlib
import hmac
import ipaddress
import json
import os
import re
import secrets
import socket
import sys
import time

VERSION = 1
KEY_CHARACTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
SHORTEST_KEY = 16

TIME_TO_SIGN_IN = 10        # seconds, for each new connection of someone who shares
TIME_TO_TAKE = 10           # until the Mac that shares has to take someone who wants to join
TIME_SILENT = 40            # the Mac that shares sends a signal every 10 seconds
TIME_STUCK = 90             # until the other side has to accept more data
TIME_IDLE = 3600            # nothing is sent while someone waits for the answer of the one who shares
TIME_KEPT = 24 * 3600       # how long a port is kept for a Mac that has lost its connection
TIME_BLOCKED = 600          # for an address with too many wrong keys
LARGEST_LINE = 2048
LARGEST_NUMBER_OF_WRONG_KEYS = 10
LARGEST_NUMBER_OF_GUESTS = 30            # of one document, also those who are not let in yet
LARGEST_NUMBER_FROM_ONE_ADDRESS = 12     # of one document
LARGEST_NUMBER_SIGNING_IN = 100


def clean_key(text):
    """Small letters, spaces and dashes do not matter."""
    return re.sub(r"[^A-Z0-9]", "", text.upper())


def address_of(writer):
    """The address of the other side. An IPv4 address looks the same if it came in through IPv6."""
    peer = writer.get_extra_info("peername")
    try:
        address = ipaddress.ip_address(peer[0].split("%")[0])
    except (TypeError, ValueError, IndexError):
        return ""
    return str(getattr(address, "ipv4_mapped", None) or address)


def group_of(address):
    """One IPv6 network counts as one address, because each computer in it has a great many."""
    try:
        if ipaddress.ip_address(address).version == 6:
            return str(ipaddress.ip_network(address + "/64", strict=False))
    except ValueError:
        pass
    return address


def set_up(writer):
    """Finds out that the other side is gone, and sends small messages at once."""
    connection = writer.get_extra_info("socket")
    try:
        connection.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
    except (OSError, AttributeError):
        pass


def close(writer):
    try:
        writer.close()
    except Exception:       # it can be closed already, or the program is ending
        pass


def tell(writer, message):
    """Does not wait. Before Python 3.10, only one task may wait for a writer."""
    writer.write(json.dumps(message).encode() + b"\n")


async def send_line(writer, message):
    tell(writer, message)
    await asyncio.wait_for(writer.drain(), TIME_TO_SIGN_IN)


class Guest:
    """Someone who has connected to the port of a document"""

    def __init__(self, reader, writer):
        self.reader = reader
        self.writer = writer
        self.address = address_of(writer)
        self.was_taken = asyncio.Event()
        self.is_done = asyncio.Event()


class Document:
    """A port for people who want to join. It belongs to the one who knows the secret."""

    def __init__(self, port, secret):
        self.port = port
        self.secret = secret
        self.server = None
        self.owner = None           # the writer of the one who shares, or None if the connection is lost
        self.lost_since = time.monotonic()
        self.guests = {}


class Relay:
    def __init__(self, key, port, documents, host=None, is_verbose=False):
        self.key = clean_key(key).encode()
        self.port = port
        self.ports = range(port + 1, port + 1 + documents)
        self.host = host
        self.is_verbose = is_verbose
        self.documents = {}
        self.wrong_keys = {}        # address: (number, time of the last one)
        self.signing_in = 0

    def log(self, text):
        if self.is_verbose:
            print(time.strftime("%H:%M:%S"), text, flush=True)

    async def start(self):
        return await asyncio.start_server(self.sign_in, self.host, self.port, limit=1 << 16)

    # Those who share

    def is_blocked(self, group):
        number, last = self.wrong_keys.get(group, (0, 0))
        return number >= LARGEST_NUMBER_OF_WRONG_KEYS and time.monotonic() - last < TIME_BLOCKED

    def did_fail(self, group):
        now = time.monotonic()
        self.wrong_keys = {a: w for a, w in self.wrong_keys.items() if now - w[1] < TIME_BLOCKED}
        if len(self.wrong_keys) >= 10000:       # someone with very many addresses must not fill the memory
            self.wrong_keys.pop(min(self.wrong_keys, key=lambda a: self.wrong_keys[a][1]))
        self.wrong_keys[group] = (self.wrong_keys.get(group, (0, 0))[0] + 1, now)

    async def sign_in(self, reader, writer):
        """Every connection of someone who shares starts here. The key itself is never sent."""
        set_up(writer)
        group = group_of(address_of(writer))
        if self.is_blocked(group) or self.signing_in >= LARGEST_NUMBER_SIGNING_IN:
            return close(writer)
        self.signing_in += 1
        try:
            request = await self.read_request(reader, writer, group)
        except (OSError, ValueError, asyncio.TimeoutError, asyncio.IncompleteReadError):
            request = None
        finally:
            self.signing_in -= 1
        try:
            if request is None:
                return
            if request.get("do") == "share":
                await self.share(request, reader, writer)
            elif request.get("do") == "take":
                await self.take(request, reader, writer)
            else:
                await send_line(writer, {"error": "version"})
        except (OSError, ValueError, asyncio.TimeoutError, asyncio.IncompleteReadError):
            pass
        finally:
            close(writer)

    async def read_request(self, reader, writer, group):
        nonce = secrets.token_hex(16)
        writer.write("macSVG-relay {} {}\n".format(VERSION, nonce).encode())
        line = await asyncio.wait_for(reader.readline(), TIME_TO_SIGN_IN)
        if not line.endswith(b"\n") or len(line) > LARGEST_LINE:
            return None
        proof, _, body = line.rstrip(b"\r\n").partition(b" ")
        expected = hmac.new(self.key, nonce.encode() + b"\n" + body, hashlib.sha256).hexdigest().encode()
        if not hmac.compare_digest(proof, expected):
            self.did_fail(group)
            self.log("wrong key")
            await send_line(writer, {"error": "key"})
            return None
        request = json.loads(body.decode())
        return request if isinstance(request, dict) else None

    def find_port(self, port, secret, busy):
        """The same port as before, or a free one, but none that is busy. None if all are in use."""
        now = time.monotonic()
        for document in list(self.documents.values()):
            if document.owner is None and now - document.lost_since > TIME_KEPT:
                self.forget(document)
        for document in self.documents.values():
            if hmac.compare_digest(document.secret, secret):
                return document
        choices = [p for p in self.ports if p not in self.documents and p not in busy]
        if not choices:
            away = [d for d in self.documents.values() if d.owner is None]
            if not away:
                return None
            oldest = min(away, key=lambda d: d.lost_since)
            self.forget(oldest)
            choices = [oldest.port]
        # After a new start of the relay, the ports in the invitations stay right if possible
        number = port if port in choices else secrets.choice(choices)
        document = self.documents[number] = Document(number, secret)
        return document

    async def open_port(self, port, secret):
        busy = set()        # another program has these
        while True:
            document = self.find_port(port, secret, busy)
            if document is None:
                return None
            if document.server is None:
                try:
                    document.server = await asyncio.start_server(
                        lambda r, w, d=document: self.guest_came(d, r, w), self.host, document.port, limit=1 << 16)
                except OSError:
                    self.forget(document)
                    busy.add(document.port)
                    continue
                if self.documents.get(document.port) is not document:
                    document.server.close()     # forgotten meanwhile
                    return None
            return document

    def forget(self, document):
        if self.documents.get(document.port) is document:
            del self.documents[document.port]
        if document.server:
            document.server.close()
        # The others still get what the one who shares has sent last. Their connections end with that one's.
        for guest in list(document.guests.values()):
            if not guest.was_taken.is_set():
                close(guest.writer)

    async def share(self, request, reader, writer):
        port, secret = request.get("port"), request.get("secret")
        if not isinstance(secret, str) or len(secret) < 32:
            return await send_line(writer, {"error": "version"})
        document = await self.open_port(port if isinstance(port, int) else None, secret.encode())
        if document is None:
            return await send_line(writer, {"error": "full"})
        old, document.owner = document.owner, writer
        if old:
            close(old)
        self.log("port {} is shared".format(document.port))
        is_over = False
        try:
            await send_line(writer, {"port": document.port})
            while True:
                line = await asyncio.wait_for(reader.readline(), TIME_SILENT)
                if not line.endswith(b"\n"):
                    break
                message = json.loads(line.decode())
                if not isinstance(message, dict) or message.get("do") == "end":
                    is_over = True
                    break
                tell(writer, {"signal": 1})
        finally:
            if document.owner is writer:
                document.owner = None
                document.lost_since = time.monotonic()
                if is_over:
                    self.forget(document)
                self.log("port {} {}".format(document.port, "is free" if is_over else "is kept"))

    # Those who join

    async def guest_came(self, document, reader, writer):
        set_up(writer)
        guest = Guest(reader, writer)
        group = group_of(guest.address)
        same = sum(1 for g in document.guests.values() if group_of(g.address) == group)
        if document.owner is None or len(document.guests) >= LARGEST_NUMBER_OF_GUESTS or same >= LARGEST_NUMBER_FROM_ONE_ADDRESS:
            return close(writer)
        name = secrets.token_hex(16)
        document.guests[name] = guest
        try:
            tell(document.owner, {"guest": name, "address": guest.address})
            await asyncio.wait_for(guest.was_taken.wait(), TIME_TO_TAKE)
            await guest.is_done.wait()
        except (OSError, asyncio.TimeoutError):
            pass
        finally:
            document.guests.pop(name, None)
            close(writer)

    async def take(self, request, reader, writer):
        """The Mac that shares makes a connection of its own for each person."""
        name = request.get("guest")
        guest = next((d.guests[name] for d in self.documents.values() if name in d.guests), None) if isinstance(name, str) else None
        if guest is None or guest.was_taken.is_set():
            return await send_line(writer, {"error": "gone"})
        guest.was_taken.set()
        try:
            await send_line(writer, {"taken": 1})
            await self.connect((guest.reader, guest.writer), (reader, writer))
        finally:
            guest.is_done.set()

    async def connect(self, one, other):
        ways = [asyncio.ensure_future(self.copy(one[0], other[1])), asyncio.ensure_future(self.copy(other[0], one[1]))]
        try:
            await asyncio.wait(ways, return_when=asyncio.FIRST_COMPLETED)
            # What is on its way in the other direction can still arrive
            await asyncio.wait(ways, timeout=5)
        finally:
            for way in ways:
                way.cancel()
            await asyncio.gather(*ways, return_exceptions=True)

    async def copy(self, reader, writer):
        try:
            while True:
                data = await asyncio.wait_for(reader.read(1 << 16), TIME_IDLE)
                if not data:
                    break
                writer.write(data)
                # Waits for a slow network, so nothing piles up here
                await asyncio.wait_for(writer.drain(), TIME_STUCK)
            if writer.can_write_eof():
                writer.write_eof()
        except (OSError, RuntimeError, asyncio.TimeoutError):
            close(writer)


# The program

def load_key(path):
    """The key in the file. Makes one at the first start."""
    try:
        with open(path) as file:
            return file.read().strip()
    except FileNotFoundError:
        pass
    text = "".join(secrets.choice(KEY_CHARACTERS) for _ in range(20))
    key = "-".join(text[i:i + 4] for i in range(0, 20, 4))
    # Only this user may read it
    with os.fdopen(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as file:
        file.write(key + "\n")
    return key


async def run(relay, key):
    server = await relay.start()
    print("The macSVG relay is running. Press Control-C to stop it.\n")
    print("  In macSVG:      Share Document > Allow people on the internet > Use a relay")
    print("  Relay address:  the address of this computer" + ("" if relay.port == 8475 else ", with :{}".format(relay.port)))
    print("  Access key:     " + key)
    print("  Firewall:       TCP ports {} to {} must be open\n".format(relay.port, relay.ports[-1]), flush=True)
    async with server:
        await server.serve_forever()


def main():
    folder = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--port", type=int, default=8475, help="for those who share (8475)")
    parser.add_argument("--documents", type=int, default=20, help="how many can be shared at the same time, each with a port of its own after the first one (20)")
    parser.add_argument("--host", help="only accept connections at this address of the computer")
    parser.add_argument("--key-file", default=os.path.join(folder, "macsvg-relay-key.txt"), help="where the access key is (next to this program)")
    parser.add_argument("--verbose", action="store_true", help="print when a document is shared")
    options = parser.parse_args()
    if not (1 <= options.port and 1 <= options.documents and options.port + options.documents <= 65535):
        parser.error("the ports must be from 1 to 65535")
    try:
        key = load_key(options.key_file)
    except OSError as error:
        sys.exit("The access key cannot be read or saved: {}".format(error))
    if len(clean_key(key)) < SHORTEST_KEY:
        sys.exit("The access key in {} is too short. It needs at least {} letters and digits.".format(options.key_file, SHORTEST_KEY))
    try:
        asyncio.run(run(Relay(key, options.port, options.documents, options.host, options.verbose), key))
    except KeyboardInterrupt:
        print("\nThe relay has stopped.")
    except OSError as error:
        sys.exit("The relay cannot use port {}: {}".format(options.port, error))


if __name__ == "__main__":
    main()
