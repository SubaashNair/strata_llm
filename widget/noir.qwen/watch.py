#!/usr/bin/env python3
"""Follow the local-model services and print their state whenever it changes.

The bar widget runs this and reads one JSON object per line:

    {"qwen": "off|loading|ready|stopping|failed|none", "gptoss": "...",
     "since": <unix seconds the Qwen service started, or 0>,
     "step": "<the latest line Strata logged while loading, or why it failed>",
     "notify": "ready|failed"   (only on the line that should raise a notification)}

It reacts to the user journal of the two services rather than polling: systemd
logs every start and stop there, and Strata logs each loading step and a final
"ready:" line. Only while a model is loading or stopping does it also check
every two seconds, so a missed line can never leave the widget stuck.
"""

import json
import os
import select
import subprocess
import sys
import time
import urllib.request

QWEN_UNIT = "strata-qwen4.service"
GPTOSS_UNIT = "llama-server.service"
QWEN_URL = "http://127.0.0.1:8081/v1/models"
GPTOSS_URL = "http://127.0.0.1:8080/health"
STEP_MAX = 160


def unit_states():
    """ActiveState, invocation id and start time of both units, from one systemctl call."""
    out = subprocess.run(
        ["systemctl", "--user", "show", "--timestamp=unix",
         "-p", "Id,LoadState,ActiveState,InvocationID,ActiveEnterTimestamp",
         QWEN_UNIT, GPTOSS_UNIT],
        capture_output=True, text=True, timeout=10,
    ).stdout
    units = {}
    for block in out.strip().split("\n\n"):
        props = dict(line.split("=", 1) for line in block.splitlines() if "=" in line)
        if "Id" in props:
            units[props["Id"]] = props
    return units


def http_ready(url, qwen):
    """Whether the server answers; for Strata, whether it says the model is loaded."""
    try:
        with urllib.request.urlopen(url, timeout=1.5) as response:
            if response.status != 200:
                return False
            if not qwen:
                return True
            body = json.loads(response.read(65536))
            models = body.get("data") or []
            status = models[0].get("status") if models else None
            return not isinstance(status, dict) or status.get("value") == "loaded"
    except Exception:
        return False


def model_state(props, url, qwen):
    if props.get("LoadState") == "not-found":
        return "none"  # Not installed on this machine.
    active = props.get("ActiveState", "inactive")
    if active == "active":
        return "ready" if http_ready(url, qwen) else "loading"
    return {"activating": "loading", "deactivating": "stopping", "failed": "failed"}.get(active, "off")


def clean(text):
    """One plain, bounded line: the text reaches the shell's UI."""
    text = "".join(ch for ch in text if ch.isprintable()).strip()
    if text.startswith("[strata]"):
        text = text[len("[strata]"):].strip()
    return text[:STEP_MAX]


def claim(event, invocation):
    """True for exactly one watcher per event and service run.

    The bar draws this widget once per monitor, so several watchers see the
    same change; the first to create the marker file is the one that notifies.
    """
    if not invocation:
        return False
    folder = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "noir-qwen")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    try:
        os.close(os.open(os.path.join(folder, f"{event}-{invocation}"), os.O_CREAT | os.O_EXCL, 0o600))
        return True
    except FileExistsError:
        return False


def main():
    journal = subprocess.Popen(
        ["journalctl", "--user", "--follow", "--lines=40", "--output=json",
         "-u", QWEN_UNIT, "-u", GPTOSS_UNIT],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0,
    )
    steps = {}       # invocation id -> latest step line
    last = None
    previous = None  # Qwen's state on the last line printed

    def read_line():
        line = journal.stdout.readline()
        if not line:
            sys.exit(1)  # journalctl went away; the widget restarts the watcher.
        try:
            entry = json.loads(line)
        except ValueError:
            return
        if entry.get("_SYSTEMD_USER_UNIT") != QWEN_UNIT:
            return
        message = entry.get("MESSAGE")
        if not isinstance(message, str) or not message.strip() or message[:1].isspace():
            return  # Continuation lines repeat what the line before said.
        if message.startswith(("ready:", "open http")):
            return
        invocation = entry.get("_SYSTEMD_INVOCATION_ID", "")
        steps[invocation] = clean(message)

    while True:
        units = unit_states()
        qprops = units.get(QWEN_UNIT, {})
        qwen = model_state(qprops, QWEN_URL, True)
        gptoss = model_state(units.get(GPTOSS_UNIT, {}), GPTOSS_URL, False)
        invocation = qprops.get("InvocationID", "")
        since = qprops.get("ActiveEnterTimestamp", "").lstrip("@")
        state = {
            "qwen": qwen,
            "gptoss": gptoss,
            "since": int(since) if since.isdigit() and qwen in ("loading", "ready") else 0,
            "step": steps.get(invocation, "") if qwen in ("loading", "failed") else "",
        }
        if state != last:
            line = dict(state)
            if previous == "loading" and qwen in ("ready", "failed") and claim(qwen, invocation):
                line["notify"] = qwen
            try:
                print(json.dumps(line), flush=True)
            except BrokenPipeError:
                return
            last = state
            previous = qwen

        busy = qwen in ("loading", "stopping") or gptoss in ("loading", "stopping")
        ready, _, _ = select.select([journal.stdout], [], [], 2 if busy else None)
        if ready:
            read_line()
            # Gather a burst of lines into one update.
            while select.select([journal.stdout], [], [], 0.2)[0]:
                read_line()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
