#!/usr/bin/env python3
"""Validate data/audio_music_map.json against data/ports.json and on-disk assets."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP_PATH = ROOT / "data" / "audio_music_map.json"
PORTS_PATH = ROOT / "data" / "ports.json"
REQUIRED_KEYS = (
    "schema_version",
    "default_port_track",
    "tracks",
    "ports",
    "combat_layers",
    "storm_layers",
    "ambient_zones",
)
VALID_PORT_STATUS = {"dedicated", "shared-fallback"}


def res_path(path: str) -> Path:
    prefix = "res://"
    if not isinstance(path, str) or not path.startswith(prefix):
        raise ValueError(f"not a res:// path: {path!r}")
    return ROOT / path[len(prefix):]


def main() -> int:
    errors = []
    try:
        with MAP_PATH.open(encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"FAIL: cannot parse {MAP_PATH}: {exc}", file=sys.stderr)
        return 1
    if not isinstance(data, dict):
        print("FAIL: audio_music_map.json root must be an object", file=sys.stderr)
        return 1

    for key in REQUIRED_KEYS:
        if key not in data:
            errors.append(f"missing top-level key: {key}")
    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1

    try:
        with PORTS_PATH.open(encoding="utf-8") as f:
            ports_doc = json.load(f)
    except (OSError, json.JSONDecodeError) as exc:
        print(f"FAIL: cannot load {PORTS_PATH}: {exc}", file=sys.stderr)
        return 1

    tracks = data["tracks"]
    ports = data["ports"]
    if not isinstance(tracks, dict):
        errors.append("tracks must be an object")
        tracks = {}
    if not isinstance(ports, dict):
        errors.append("ports must be an object")
        ports = {}

    def check_exists(label: str, path: str):
        try:
            p = res_path(path)
        except ValueError as exc:
            errors.append(f"{label}: {exc}")
            return
        if not p.is_file():
            errors.append(f"{label}: file does not exist: {path}")

    default_track = data["default_port_track"]
    if default_track not in tracks:
        errors.append(f"default_port_track {default_track!r} not in tracks")

    for tid, path in tracks.items():
        if not isinstance(path, str):
            errors.append(f"tracks[{tid!r}] must be a string path")
            continue
        check_exists(f"tracks[{tid!r}]", path)

    port_doc_ids = {str(p["id"]) for p in ports_doc.get("ports", []) if isinstance(p, dict) and "id" in p}
    map_ids = set(ports.keys())
    for missing in sorted(port_doc_ids - map_ids):
        errors.append(f"port missing from map: {missing}")
    for unknown in sorted(map_ids - port_doc_ids):
        errors.append(f"port in map not in data/ports.json: {unknown}")

    for pid, entry in ports.items():
        if not isinstance(entry, dict):
            errors.append(f"ports[{pid!r}] must be an object")
            continue
        for field in ("name", "playback_track", "playback_path", "status"):
            if field not in entry:
                errors.append(f"ports[{pid!r}] missing field {field!r}")
        track_id = entry.get("playback_track")
        if track_id not in tracks:
            errors.append(f"ports[{pid!r}].playback_track {track_id!r} not in tracks")
        status = entry.get("status")
        if status not in VALID_PORT_STATUS:
            errors.append(f"ports[{pid!r}].status invalid: {status!r}")
        path = entry.get("playback_path")
        if isinstance(path, str):
            check_exists(f"ports[{pid!r}].playback_path", path)
        else:
            errors.append(f"ports[{pid!r}].playback_path must be a string")

    for layer_key in ("combat_layers", "storm_layers"):
        layers = data[layer_key]
        if not isinstance(layers, dict):
            errors.append(f"{layer_key} must be an object")
            continue
        for lid, layer in layers.items():
            if not isinstance(layer, dict):
                errors.append(f"{layer_key}[{lid!r}] must be an object")
                continue
            live = layer.get("live_path")
            if live is not None:
                check_exists(f"{layer_key}[{lid!r}].live_path", live)

    zones = data["ambient_zones"]
    if not isinstance(zones, dict):
        errors.append("ambient_zones must be an object")
    else:
        for zid, zone in zones.items():
            if not isinstance(zone, dict):
                errors.append(f"ambient_zones[{zid!r}] must be an object")
                continue
            base = zone.get("base_path")
            if isinstance(base, str):
                check_exists(f"ambient_zones[{zid!r}].base_path", base)
            else:
                errors.append(f"ambient_zones[{zid!r}].base_path must be a string")

    if errors:
        for e in errors:
            print(f"FAIL: {e}", file=sys.stderr)
        return 1

    dedicated = sum(1 for p in ports.values() if p.get("status") == "dedicated")
    fallback = sum(1 for p in ports.values() if p.get("status") == "shared-fallback")
    print(
        f"PASS: schema_version={data['schema_version']}, tracks={len(tracks)}, "
        f"ports={len(ports)} (dedicated={dedicated}, shared-fallback={fallback}), "
        f"combat_layers={len(data['combat_layers'])}, "
        f"storm_layers={len(data['storm_layers'])}, ambient_zones={len(zones)}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
