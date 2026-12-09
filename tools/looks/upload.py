"""Uploads FBX files (as Model assets) and PNG files (as Image assets) to Roblox through Open Cloud and prints their
asset ids (JSON).

Usage: python3 upload.py <creator user id | group:<group id>> <file.fbx|file.png> [...]
"group:1084631941" uploads to the Aevrathos group that owns the game (the API key's owner needs upload rights
in the group); a plain number uploads to that user.
The API key is read from ~/.config/roblox/opencloud-key (never from the repo). It needs the Assets read and write
permissions. Each FBX becomes a Model holding its MeshPart; insert the model in Studio to read the MeshId.
Uploads are final (a mesh cannot be updated): run only after the art is approved in Blender renders.
"""
import json
import os
import sys
import time
import urllib.request
import uuid

API = "https://apis.roblox.com/assets/v1"
KEY_FILE = os.path.expanduser("~/.config/roblox/opencloud-key")
GROUP_KEY_FILE = os.path.expanduser("~/.config/roblox/opencloud-key-group")  # a key created under the group


def request(method, url, key, body=None, content_type=None):
    req = urllib.request.Request(url, data=body, method=method, headers={"x-api-key": key})
    if content_type:
        req.add_header("Content-Type", content_type)
    with urllib.request.urlopen(req, timeout=120) as resp:
        return json.loads(resp.read().decode())


TYPES = {".fbx": ("Model", "model/fbx"), ".png": ("Image", "image/png")}


def creator_of(owner):
    if owner.startswith("group:"):
        return {"groupId": owner.split(":", 1)[1]}
    return {"userId": str(owner)}


def upload(path, owner, key):
    name = os.path.splitext(os.path.basename(path))[0]
    asset_type, mime = TYPES[os.path.splitext(path)[1].lower()]
    meta = {
        "assetType": asset_type,
        "displayName": name[:50],
        "description": "Aevrathos game art",
        "creationContext": {"creator": creator_of(owner)},
    }
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        data = f.read()
    body = (
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{json.dumps(meta)}\r\n"
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"{os.path.basename(path)}\"\r\n"
        f"Content-Type: {mime}\r\n\r\n"
    ).encode() + data + f"\r\n--{boundary}--\r\n".encode()
    op = request("POST", f"{API}/assets", key, body, f"multipart/form-data; boundary={boundary}")
    for _ in range(60):  # the upload is an operation: poll until it is done
        if op.get("done"):
            return op["response"]["assetId"]
        time.sleep(2)
        op = request("GET", f"{API}/{op['path']}", key)
    raise RuntimeError(f"{name}: upload still running after 2 minutes: {op}")


def main():
    user_id, files = sys.argv[1], sys.argv[2:]
    key_file = GROUP_KEY_FILE if user_id.startswith("group:") and os.path.exists(GROUP_KEY_FILE) else KEY_FILE
    with open(key_file) as f:
        key = f.read().strip()
    result = {}
    for path in files:
        result[os.path.splitext(os.path.basename(path))[0]] = upload(path, user_id, key)
        print(os.path.basename(path), "->", result[os.path.splitext(os.path.basename(path))[0]], file=sys.stderr)
    print(json.dumps(result))


if __name__ == "__main__":
    main()
