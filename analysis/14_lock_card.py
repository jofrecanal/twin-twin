"""
PT6 · Puts the card maker (app/html/card.js) inside app/html/twin-twin.html, locked with a password.
The code is encrypted, so without the password nobody can read it or use it from the page.
The password is in app/html/card_password.txt, only on this computer (.gitignore).
Without that file the app is built without the "Generate card" button.
Usage: python analysis/14_lock_card.py                 (after 13_app_html.R; update.py does it)
       python analysis/14_lock_card.py public         (the version to publish, twin-twin-public.html)
       python analysis/14_lock_card.py --new-password  (choose or change the password)
Encryption with Python's own library and the same steps in page.js (unlock): PBKDF2-SHA256 makes
two keys; HMAC-SHA256 in counter mode encrypts and a second HMAC checks the password.
"""
import base64
import getpass
import hashlib
import hmac
import json
import os
import sys
from pathlib import Path

DIR = Path("app/html")
HTML, SECRET, EMPTY, ROUNDS = DIR / ("twin-twin-public.html" if "public" in sys.argv else "twin-twin.html"), DIR / "card_password.txt", "const CARD = null;", 600_000


def b64(x):
    return base64.b64encode(x).decode()


def lock(code, password):
    salt = os.urandom(16)
    keys = hashlib.pbkdf2_hmac("sha256", password.encode(), salt, ROUNDS, 64)
    stream = b"".join(hmac.digest(keys[:32], n.to_bytes(4, "big"), "sha256") for n in range(len(code) // 32 + 1))
    data = bytes(a ^ b for a, b in zip(code, stream))
    return {"salt": b64(salt), "rounds": ROUNDS, "data": b64(data), "tag": b64(hmac.digest(keys[32:], data, "sha256"))}


def new_password():
    first = getpass.getpass("New password for the cards (it does not show while you type): ").strip()
    if len(first) < 10:
        sys.exit("Too short: use at least 10 characters. Nothing has changed.")
    if first != getpass.getpass("Type it again: ").strip():
        sys.exit("They are not the same. Nothing has changed.")
    SECRET.write_text(first, encoding="utf-8")
    SECRET.chmod(0o600)
    print(f"Saved in {SECRET}, only on this computer")


def main():
    if "--new-password" in sys.argv:
        new_password()
    html = HTML.read_text(encoding="utf-8")
    start = html.index("const CARD = ")
    old = html[start:html.index("\n", start)]
    if not SECRET.exists():
        html = html.replace(old, EMPTY, 1)
        print("No password yet, so the app has no button for the cards. "
              "To add it: python analysis/14_lock_card.py --new-password")
    else:
        logo = b64((DIR / "logo.svg").read_bytes())
        code = (DIR / "card.js").read_text(encoding="utf-8").replace("+ LOGO;", f'+ "{logo}";')
        card = lock(code.encode(), SECRET.read_text(encoding="utf-8").strip())
        html = html.replace(old, f"const CARD = {json.dumps(card)};", 1)
        print("Card maker locked inside the app")
    HTML.write_text(html, encoding="utf-8", newline="\n")


if __name__ == "__main__":
    main()
