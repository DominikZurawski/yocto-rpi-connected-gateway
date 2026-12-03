#!/usr/bin/env python3
"""Pobiera dystrybucję ARM64 Zigbee2MQTT do jednorazowej próby na Pi."""

import hashlib
import json
import posixpath
import shutil
import sys
import tarfile
import tempfile
from pathlib import Path
from urllib.request import Request, urlopen


VERSION = "2.14.4"
REGISTRY = "https://ghcr.io"
IMAGE = "koenkk/zigbee2mqtt"
MEDIA_TYPES = ", ".join((
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.v2+json",
))


# Pobiera metadane publicznego obrazu z opcjonalnym tokenem tylko do odczytu.
def read_json(url, headers=None):
    with urlopen(Request(url, headers=headers or {}), timeout=30) as response:
        return json.load(response)


# Wybiera tylko aplikację oraz biblioteki potrzebne Node.js i sterownikowi UART.
def select_runtime(member, destination):
    name = member.name.removeprefix("./").rstrip("/")
    if not (name == "usr/bin/node" or name.split("/", 1)[0] in ("app", "lib")
            or name == "usr/lib" or name.startswith("usr/lib/")):
        return None
    member = member.replace(name=name)
    if member.issym() and member.linkname.startswith("/"):
        relative = posixpath.relpath(member.linkname.lstrip("/"), posixpath.dirname(name) or ".")
        member = member.replace(linkname=relative)
    return tarfile.data_filter(member, destination)


# Przed rozpakowaniem porównuje skompresowaną warstwę z sumą z manifestu.
def unpack_layer(layer_digest, headers, destination):
    url = f"{REGISTRY}/v2/{IMAGE}/blobs/{layer_digest}"
    with tempfile.TemporaryFile() as layer:
        with urlopen(Request(url, headers=headers), timeout=120) as response:
            shutil.copyfileobj(response, layer)
        layer.seek(0)
        if "sha256:" + hashlib.file_digest(layer, "sha256").hexdigest() != layer_digest:
            raise RuntimeError(f"Suma kontrolna warstwy nie jest zgodna: {layer_digest}")
        layer.seek(0)
        with tarfile.open(fileobj=layer, mode="r:*") as archive:
            archive.extractall(destination, filter=select_runtime)


# Pobiera oficjalny wariant AArch64. Sprawdza pliki przed przekazaniem na Pi.
def main(output):
    output.mkdir()
    scope = f"repository:{IMAGE}:pull"
    token = read_json(f"{REGISTRY}/token?scope={scope}")["token"]
    headers = {"Authorization": f"Bearer {token}", "Accept": MEDIA_TYPES}
    base = f"{REGISTRY}/v2/{IMAGE}/manifests"
    digest = "sha256:c6552b13f27c296cbb72ddae6eb980ab2ec56f36270f7b09b9a9dc5303ca1878"
    with urlopen(Request(f"{base}/{digest}", headers=headers), timeout=30) as response:
        payload = response.read()
    if "sha256:" + hashlib.sha256(payload).hexdigest() != digest:
        raise RuntimeError("Manifest ARM64 różni się od sprawdzonej wersji")
    manifest = json.loads(payload)
    for layer in manifest["layers"]:
        unpack_layer(layer["digest"], headers, output)

    for required in ("app/index.js", "app/dist", "app/node_modules", "usr/bin/node",
                     "lib/ld-musl-aarch64.so.1"):
        if not (output / required).exists():
            raise RuntimeError(f"Brak {required} w rozpakowanym obrazie ARM64")
    print(f"Zigbee2MQTT {VERSION}, linux/arm64, {digest}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Użycie: python3 scripts/zigbee/prepare-pi-smoke.py NOWY_KATALOG")
    main(Path(sys.argv[1]).resolve())
