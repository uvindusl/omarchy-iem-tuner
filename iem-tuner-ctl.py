#!/usr/bin/env python3
"""PipeWire filter-chain backend for the Omarchy IEM Tuner plugin."""

import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

STATE_DIR = Path.home() / ".config" / "iem-tuner"
STATE_FILE = STATE_DIR / "state.json"
FILTER_CONF_FILE = STATE_DIR / "filter-chain.conf"
LEGACY_FILTER_CONF_FILE = (
    Path.home() / ".config" / "pipewire" / "filter-chain.conf.d" / "iem-tuner.conf"
)
SERVICE_UNIT = "uvindu-iem-tuner-filter-chain"
SERVICE_NAME = f"{SERVICE_UNIT}.service"
EQ_NODE_NAME = "effect_input.iem_tuner"
EQ_OUT_NAME = "effect_output.iem_tuner"

DEFAULT_BANDS = [
    {"type": "bq_lowshelf", "freq": 80.0, "q": 0.71, "gain": 0.0},
    {"type": "bq_peaking", "freq": 160.0, "q": 1.20, "gain": 0.0},
    {"type": "bq_peaking", "freq": 400.0, "q": 1.40, "gain": 0.0},
    {"type": "bq_peaking", "freq": 1000.0, "q": 1.40, "gain": 0.0},
    {"type": "bq_peaking", "freq": 2500.0, "q": 1.60, "gain": 0.0},
    {"type": "bq_peaking", "freq": 4500.0, "q": 1.80, "gain": 0.0},
    {"type": "bq_peaking", "freq": 8000.0, "q": 2.00, "gain": 0.0},
    {"type": "bq_highshelf", "freq": 12000.0, "q": 0.71, "gain": 0.0},
]

ALLOWED_TYPES = {"bq_lowshelf", "bq_peaking", "bq_highshelf"}


def clamp(val, lo, hi, default):
    try:
        v = float(val)
        if v != v:  # NaN
            return default
        return max(lo, min(hi, v))
    except (TypeError, ValueError):
        return default


def sanitize_bands(raw_bands):
    if not isinstance(raw_bands, list) or len(raw_bands) != len(DEFAULT_BANDS):
        return [dict(b) for b in DEFAULT_BANDS]
    cleaned = []
    for i, b in enumerate(raw_bands):
        d = DEFAULT_BANDS[i]
        if not isinstance(b, dict):
            cleaned.append(dict(d))
            continue
        btype = b.get("type", d["type"])
        if btype not in ALLOWED_TYPES:
            btype = d["type"]
        cleaned.append({
            "type": btype,
            "freq": round(clamp(b.get("freq"), 20.0, 20000.0, d["freq"]), 1),
            "q": round(clamp(b.get("q"), 0.3, 10.0, d["q"]), 2),
            "gain": round(clamp(b.get("gain"), -12.0, 12.0, d["gain"]), 1),
        })
    return cleaned


def run_cmd(args, timeout=5):
    return subprocess.run(
        args, capture_output=True, text=True, timeout=timeout, check=False
    )


def get_pw_sinks():
    res = run_cmd(["pw-dump"])
    if res.returncode != 0 or not res.stdout:
        return [], None, None
    try:
        objs = json.loads(res.stdout)
    except json.JSONDecodeError:
        return [], None, None

    default_sink_name = None
    for obj in objs:
        if obj.get("type") == "PipeWire:Interface:Metadata":
            for meta in obj.get("metadata", []):
                if meta.get("key") == "default.audio.sink":
                    val = meta.get("value")
                    if isinstance(val, dict):
                        default_sink_name = val.get("name")

    sinks = []
    eq_in_id = None
    eq_filter_id = None
    for obj in objs:
        if obj.get("type") != "PipeWire:Interface:Node":
            continue
        props = obj.get("info", {}).get("props", {})
        name = props.get("node.name", "")
        if name == EQ_NODE_NAME:
            eq_in_id = obj.get("id")
            continue
        if name == EQ_OUT_NAME:
            eq_filter_id = obj.get("id")
            continue
        if props.get("media.class") != "Audio/Sink":
            continue
        desc = (
            props.get("node.description")
            or props.get("node.nick")
            or name
            or f"Sink {obj.get('id')}"
        )
        # Keep display text clean and bounded
        desc = re.sub(r"[\r\n\t]+", " ", str(desc))[:80]
        lower = f"{name} {desc}".lower()
        is_iem = any(
            k in lower
            for k in ("headset", "headphone", "iem", "usb", "dac", "dongle", "ab13x", "alc", "fiio", "moondrop")
        ) and "hdmi" not in lower
        sinks.append({
            "id": obj.get("id"),
            "name": name,
            "description": desc,
            "isDefault": name == default_sink_name,
            "isIem": is_iem,
        })

    # Sort IEM/headphone sinks first
    sinks.sort(key=lambda s: (not s["isIem"], not s["isDefault"], s["description"]))
    return sinks, eq_in_id, eq_filter_id


def is_service_active():
    res = run_cmd(["systemctl", "--user", "is-active", SERVICE_NAME])
    return res.returncode == 0 and res.stdout.strip() == "active"


def stop_owned_service():
    if is_service_active():
        run_cmd(["systemctl", "--user", "stop", SERVICE_NAME])


def start_owned_service():
    stop_owned_service()
    res = run_cmd([
        "systemd-run",
        "--user",
        f"--unit={SERVICE_UNIT}",
        "--collect",
        "--description=Omarchy IEM Tuner PipeWire filter-chain",
        "/usr/bin/pipewire",
        "-c",
        str(FILTER_CONF_FILE),
    ])
    return res.returncode == 0


def wait_for_eq_node(timeout_s=1.5):
    deadline = time.monotonic() + timeout_s
    while time.monotonic() < deadline:
        _, eq_in_id, _ = get_pw_sinks()
        if eq_in_id is not None:
            return eq_in_id
        time.sleep(0.1)
    return None


def _is_exact_legacy_conf(content):
    """Return True only if content matches the exact file emitted by earlier plugin versions."""
    header = "# Generated by uvindu.iem-tuner\ncontext.modules = [\n"
    if not content.startswith(header):
        return False

    band_pattern = (
        r"                    \{\n"
        r"                        type  = builtin\n"
        r"                        name  = eq_band___I__\n"
        r"                        label = (?:bq_lowshelf|bq_peaking|bq_highshelf)\n"
        r'                        control = \{ "Freq" = \d+(?:\.\d+)? "Q" = \d+(?:\.\d+)? "Gain" = -?\d+(?:\.\d+)? \}\n'
        r"                    \}"
    )
    nodes_pattern = "\n".join(band_pattern.replace("__I__", str(i)) for i in range(len(DEFAULT_BANDS)))
    links_pattern = "\n".join(
        rf'                    \{{ output = "eq_band_{i - 1}:Out" input = "eq_band_{i}:In" \}}'
        for i in range(1, len(DEFAULT_BANDS))
    )
    full_pattern = (
        r"^# Generated by uvindu\.iem-tuner\n"
        r"context\.modules = \[\n"
        r"    \{ name = libpipewire-module-filter-chain\n"
        r"        args = \{\n"
        r'            node\.description = "IEM Tuner EQ"\n'
        r'            media\.name       = "IEM Tuner EQ"\n'
        r"            filter\.graph = \{\n"
        r"                nodes = \[\n"
        + nodes_pattern + r"\n"
        r"                \]\n"
        r"                links = \[\n"
        + links_pattern + r"\n"
        r"                \]\n"
        r"            \}\n"
        r"            audio\.channels = 2\n"
        r"            audio\.position = \[ FL FR \]\n"
        r"            capture\.props = \{\n"
        r'                node\.name   = "' + re.escape(EQ_NODE_NAME) + r'"\n'
        r"                media\.class = Audio/Sink\n"
        r"            \}\n"
        r"            playback\.props = \{\n"
        r'                node\.name   = "' + re.escape(EQ_OUT_NAME) + r'"\n'
        r'(?:                target\.object = "[a-zA-Z0-9._\-:]+"\n)?'
        r"                node\.passive = true\n"
        r"            \}\n"
        r"        \}\n"
        r"    \}\n"
        r"\]\n$"
    )
    return re.match(full_pattern, content) is not None


def cleanup_legacy_conf():
    if not LEGACY_FILTER_CONF_FILE.exists() or LEGACY_FILTER_CONF_FILE.is_symlink():
        return
    if not LEGACY_FILTER_CONF_FILE.is_file():
        return
    try:
        content = LEGACY_FILTER_CONF_FILE.read_text(encoding="utf-8")
    except OSError:
        return
    if _is_exact_legacy_conf(content):
        try:
            LEGACY_FILTER_CONF_FILE.unlink()
        except OSError:
            pass


def load_state():
    default_state = {
        "enabled": False,
        "targetSink": "",
        "preset": "Flat",
        "bands": [dict(b) for b in DEFAULT_BANDS],
    }
    if not STATE_FILE.exists():
        return default_state
    try:
        data = json.loads(STATE_FILE.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            return default_state
        return {
            "enabled": bool(data.get("enabled", False)),
            "targetSink": str(data.get("targetSink", ""))[:200],
            "preset": str(data.get("preset", "Custom"))[:40],
            "bands": sanitize_bands(data.get("bands")),
        }
    except (OSError, json.JSONDecodeError):
        return default_state


def save_state(state):
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    STATE_FILE.write_text(json.dumps(state, indent=2), encoding="utf-8")


def write_filter_conf(state):
    STATE_DIR.mkdir(parents=True, exist_ok=True)
    nodes_lines = []
    links_lines = []
    bands = state["bands"]
    for i, b in enumerate(bands):
        nodes_lines.append(
            f"""                    {{
                        type  = builtin
                        name  = eq_band_{i}
                        label = {b["type"]}
                        control = {{ "Freq" = {b["freq"]} "Q" = {b["q"]} "Gain" = {b["gain"]} }}
                    }}"""
        )
        if i > 0:
            links_lines.append(
                f'                    {{ output = "eq_band_{i - 1}:Out" input = "eq_band_{i}:In" }}'
            )

    target_line = ""
    if state.get("targetSink"):
        safe_target = re.sub(r'[^a-zA-Z0-9._\-:]', "", state["targetSink"])
        if safe_target:
            target_line = f'                target.object = "{safe_target}"\n'

    conf = f"""# Generated by uvindu.iem-tuner (isolated PipeWire filter-chain instance)
context.properties = {{
    log.level = 0
}}

context.spa-libs = {{
    audio.convert.* = audioconvert/libspa-audioconvert
    support.*       = support/libspa-support
}}

context.modules = [
    {{ name = libpipewire-module-rt
        flags = [ ifexists nofail ]
    }}
    {{ name = libpipewire-module-protocol-native }}
    {{ name = libpipewire-module-client-node }}
    {{ name = libpipewire-module-adapter }}
    {{ name = libpipewire-module-filter-chain
        args = {{
            node.description = "IEM Tuner EQ"
            media.name       = "IEM Tuner EQ"
            filter.graph = {{
                nodes = [
{chr(10).join(nodes_lines)}
                ]
                links = [
{chr(10).join(links_lines)}
                ]
            }}
            audio.channels = 2
            audio.position = [ FL FR ]
            capture.props = {{
                node.name   = "{EQ_NODE_NAME}"
                media.class = Audio/Sink
            }}
            playback.props = {{
                node.name   = "{EQ_OUT_NAME}"
{target_line}                node.passive = true
            }}
        }}
    }}
]
"""
    FILTER_CONF_FILE.write_text(conf, encoding="utf-8")


def set_live_params(node_id, bands):
    params = []
    for i, b in enumerate(bands):
        params.append(f'"eq_band_{i}:Freq" {b["freq"]}')
        params.append(f'"eq_band_{i}:Q" {b["q"]}')
        params.append(f'"eq_band_{i}:Gain" {b["gain"]}')
    payload = "{ params = [ " + " ".join(params) + " ] }"
    res = run_cmd(["pw-cli", "s", str(node_id), "Props", payload])
    return res.returncode == 0


def pick_target_sink(sinks, preferred):
    names = {s["name"] for s in sinks}
    if preferred and preferred in names:
        return preferred
    for s in sinks:
        if s["isIem"]:
            return s["name"]
    for s in sinks:
        if s["isDefault"]:
            return s["name"]
    return sinks[0]["name"] if sinks else ""


def cmd_status():
    state = load_state()
    sinks, eq_in_id, _ = get_pw_sinks()
    state["targetSink"] = pick_target_sink(sinks, state.get("targetSink", ""))
    active = is_service_active() and eq_in_id is not None and FILTER_CONF_FILE.exists()
    state["enabled"] = bool(state["enabled"] and active) if state["enabled"] else active
    out = {
        "enabled": active,
        "targetSink": state["targetSink"],
        "preset": state["preset"],
        "bands": state["bands"],
        "sinks": sinks,
    }
    print(json.dumps(out))


def cmd_apply(raw_json):
    try:
        incoming = json.loads(raw_json)
    except json.JSONDecodeError as exc:
        print(json.dumps({"ok": False, "error": str(exc)}))
        sys.exit(1)

    prev = load_state()
    sinks, eq_in_id, _ = get_pw_sinks()

    enabled = bool(incoming.get("enabled", prev["enabled"]))
    target_sink = pick_target_sink(sinks, str(incoming.get("targetSink", prev["targetSink"])))
    preset = str(incoming.get("preset", prev["preset"]))[:40]
    bands = sanitize_bands(incoming.get("bands", prev["bands"]))

    new_state = {
        "enabled": enabled,
        "targetSink": target_sink,
        "preset": preset,
        "bands": bands,
    }
    save_state(new_state)

    cleanup_legacy_conf()

    if enabled:
        sink_changed = target_sink != prev.get("targetSink", "")
        write_filter_conf(new_state)
        if is_service_active() and eq_in_id is not None and not sink_changed:
            if not set_live_params(eq_in_id, bands):
                start_owned_service()
                eq_in_id = wait_for_eq_node()
        else:
            start_owned_service()
            eq_in_id = wait_for_eq_node()

        if eq_in_id is not None:
            run_cmd(["wpctl", "set-default", str(eq_in_id)])
    else:
        if FILTER_CONF_FILE.exists():
            FILTER_CONF_FILE.unlink()
        stop_owned_service()
        for s in sinks:
            if s["name"] == target_sink:
                run_cmd(["wpctl", "set-default", str(s["id"])])
                break

    cmd_status()


def main():
    if len(sys.argv) < 2 or sys.argv[1] == "status":
        cmd_status()
    elif sys.argv[1] == "apply":
        raw = sys.argv[2] if len(sys.argv) > 2 else sys.stdin.read()
        cmd_apply(raw)
    else:
        print(json.dumps({"ok": False, "error": "unknown command"}))
        sys.exit(1)


if __name__ == "__main__":
    main()
