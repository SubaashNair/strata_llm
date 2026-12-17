# strata_llm

Run **Qwen4-35B-A3B** on your own NVIDIA GPU with [Strata](https://github.com/Niko1221/Strata), set up with one command, started with one click.

```bash
curl -fsSL https://raw.githubusercontent.com/SubaashNair/strata_llm/main/install.sh | bash
```

![The Qwen bar widget: off, loading, ready and failed states, and its card with GPU memory, requests and Start/Stop, Code with Qwen, Log and Switch to gpt-oss buttons](docs/widget.png)

Check first without changing anything:

```bash
curl -fsSL https://raw.githubusercontent.com/SubaashNair/strata_llm/main/install.sh | bash -s -- --check
```

## What it installs

Everything goes into your home folder; nothing needs `sudo`. Anything already installed is left as it is, so running it again is safe.

| | What | Where |
|---|---|---|
| 1 | **Strata**, from its official signed release (checksum and signature verified by Strata's own installer) | `~/.local/share/strata`, `~/.local/bin/strata` |
| 2 | **Qwen4-35B-A3B "Balanced"**, via Strata's unattended setup: 64K context, int8 KV cache, thinking on. About **50 GB** of downloads; it asks first. | `~/.local/share/strata/Strata-data` |
| 3 | **`strata-qwen4.service`**, a systemd user service serving the model | `http://127.0.0.1:8081/v1` |
| 4 | **`local-model`**: start, stop or switch the local model from a terminal | `~/.local/bin` |
| 5 | **`claude-qwen`**: [Claude Code](https://claude.com/claude-code) running on the local model | `~/.local/bin` |
| 6 | On [Omarchy](https://omarchy.org): **the Qwen bar widget** | `~/.config/omarchy/plugins/noir.qwen` |

The model doesn't start at login by default, so it isn't holding your GPU when you don't need it. Pass `--autostart` if you want it to.

## Requirements

- Linux on x86_64 with systemd
- An NVIDIA GPU and driver. It's tuned on a 12 GB card; smaller cards work more slowly, with more of the model held in RAM.
- 64 GB of RAM is comfortable; 48 GB is the practical minimum
- About 60 GB of free disk
- `curl`, `tar`, `python3`

## Using it

**The bar widget** (Omarchy):

| Icon | Meaning |
|---|---|
| Crossed-out robot, dimmed | Off |
| Hourglass and a clock | Loading, with the time so far |
| Robot | Ready |
| Robot outline | Off, with gpt-oss running instead |
| Red robot | It failed to start |

- **Left click** starts Qwen when it's off, and opens the card when it's on.
- **Right click** opens the card: loading progress, GPU memory and requests, and Start, Stop, Code with Qwen, Log, and Switch to gpt-oss.
- **Middle click** opens `claude-qwen` once it's ready.
- A notification says when it's ready.

**From a terminal:**

```bash
local-model qwen4     # start it (stops gpt-oss if that's running)
local-model status    # what's running on ports 8080 and 8081
local-model stop      # free the GPU
claude-qwen           # Claude Code on the local model (claude-qwen -p "task" for one shot)
```

**From any app**, as an OpenAI- or Anthropic-compatible API at `http://127.0.0.1:8081/v1`, model `qwen4-35b-a3b-balanced`. `strata connect <app>` prints the setup for opencode, codex, claude-code and others.

The first load takes a minute or two, and the computer can be slow while it loads.

## Options

```
./install.sh --check       only check this computer
./install.sh --yes         don't ask before the large download
./install.sh --autostart   start Qwen at every login
./install.sh --no-model    set up everything but the model
./install.sh --no-widget   skip the bar widget
```

`gpt-oss-20b` switching works only if llama.cpp's `llama-server.service` is installed. Without it, the widget hides that option.

## Uninstall

```bash
./uninstall.sh           # removes the service, commands and widget; keeps Strata and the model
./uninstall.sh --purge   # also deletes Strata and the downloaded model (asks first)
```

## Credits

[Strata](https://github.com/Niko1221/Strata) (MIT) does the real work; this repository only installs it and adds the glue. Qwen4 is by the Qwen team; its license is on its model page.

## License

MIT
