# macSVG relay

With this program, people can join a shared macSVG document over the internet if the router of the one who shares cannot open a port. It is one Python file. It needs Python 3.8 or later, and no other packages.

## Set it up

1. Copy `macsvg-relay.py` to a computer that everyone can reach, such as a small rented server.
2. Open TCP ports 8475 to 8495 in its firewall.
3. Start it. At the first start, it makes an access key, and prints it:

   ```
   python3 macsvg-relay.py
   ```

4. In macSVG, choose File > Share Document. Turn on "Allow people on the internet", choose "Use a relay", and type the address of that computer and the access key.
5. Send the invitation link. The people who join need neither the address nor the key.

The key stays the same. It is in `macsvg-relay-key.txt` next to the program. To get a new one, delete that file and start the program again.

## Options

| Option | Meaning |
| --- | --- |
| `--port 8475` | The port for those who share. The ports for those who join come right after it. |
| `--documents 20` | How many documents can be shared at the same time. Each one needs a port. |
| `--host ADDRESS` | Only accept connections at this address of the computer. |
| `--key-file PATH` | Where the access key is. |
| `--verbose` | Print when a document is shared. |

## Keep it running on Linux

Save this as `/etc/systemd/system/macsvg-relay.service`, with your own user name and path. Then run `sudo systemctl enable --now macsvg-relay`.

```
[Unit]
Description=macSVG relay
After=network-online.target
Wants=network-online.target

[Service]
User=YOUR-USER
ExecStart=/usr/bin/python3 /home/YOUR-USER/macsvg-relay.py
Restart=always

[Install]
WantedBy=multi-user.target
```

## What the relay can see

The two Macs encrypt everything between them, with a key that comes from the invitation code. The relay does not have that code, so it cannot read the documents. It does see the internet addresses, and when and how much each person sends.

The access key only decides who may use the relay. Give it to those who share, not to those who join.

## Tests

```
python3 test_relay.py
```
