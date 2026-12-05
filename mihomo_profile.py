#!/usr/bin/env python3
"""Download a Clash profile and retain the settings needed for Mihomo routing."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
from urllib.parse import urlsplit


def normalize(data):
    if not isinstance(data, dict):
        raise ValueError("Expected a Clash mapping")
    groups = data.get("proxy-groups")
    if not isinstance(groups, list) or not groups:
        raise ValueError("The Clash profile has no proxy groups")
    names = set()
    for group in groups:
        name = group.get("name") if isinstance(group, dict) else None
        if not isinstance(name, str) or not name.strip() or name in names:
            raise ValueError("Invalid or duplicate proxy group name")
        names.add(name)

    # The subscription supplies routing data. Listeners, controllers, UI, TUN and
    # filesystem locations are local settings. Mihomo always runs as the shell user.
    config = {key: data[key] for key in ("proxies", "proxy-groups", "rules", "sub-rules",
                                        "geo-auto-update", "geo-update-interval",
                                        "geodata-mode", "geodata-loader", "geox-url",
                                        "global-ua", "hosts") if key in data}
    for key in ("proxy-providers", "rule-providers"):
        providers = data.get(key, {})
        if not isinstance(providers, dict):
            raise ValueError("Invalid provider mapping")
        config[key] = {}
        for name, provider in providers.items():
            if not isinstance(name, str) or not isinstance(provider, dict):
                raise ValueError("Invalid provider entry")
            entry = dict(provider)
            kind = entry.get("type")
            entry.pop("path", None)
            if kind == "http":
                url = urlsplit(entry.get("url") or "")
                if url.scheme not in ("http", "https") or not url.hostname:
                    raise ValueError("Provider URL must use HTTP or HTTPS")
                digest = hashlib.sha256(name.encode()).hexdigest()
                entry["path"] = f"{key}/{digest}"
            elif kind != "inline":
                raise ValueError("Providers must use type http or inline")
            config[key][name] = entry
    return config


def main(args):
    try:
        import yaml
    except ImportError:
        print("Clash subscriptions require python3-yaml", file=sys.stderr)
        return 2
    try:
        # Some providers use the client name to select a subscription format.
        cmd = ["sh", str(Path(__file__).with_name("fetch.sh")), *args, "koala-clash/1.6.1"]
        response = subprocess.run(cmd, stdout=subprocess.PIPE, check=False)
        if response.returncode:
            return response.returncode
        data = yaml.safe_load(response.stdout)
        print(json.dumps(normalize(data), ensure_ascii=False, allow_nan=False))
    except yaml.YAMLError:
        print("Invalid Clash YAML", file=sys.stderr)
        return 2
    except (ValueError, TypeError, RecursionError):
        print("Invalid Clash profile or unsupported provider type (use HTTP or inline)",
              file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
