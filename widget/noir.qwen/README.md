# Qwen

The local Qwen4 35B-A3B model, served by Strata (`strata-qwen4.service`, port 8081), in the Omarchy bar.

| Icon | Meaning |
|---|---|
| Robot, crossed out, dimmed | Off |
| Hourglass and a clock | Loading, with the time so far |
| Robot | Ready |
| Robot outline | Off, with gpt-oss-20b running instead |
| Red robot | It failed to start |

- **Left click** starts Qwen when it's off (stopping gpt-oss, which can't share the GPU), and otherwise opens the card.
- **Right click** opens the card: what it's doing, GPU memory and requests while it serves, and Start, Stop, Code with Qwen, Log, and Switch to gpt-oss.
- **Middle click** opens `claude-qwen` in a terminal when it's ready.
- A notification says when it's ready (with a Code with Qwen button) or if it fails.

`watch.py` follows the two services through the user journal and only checks the servers while a model loads or stops. Each bar has its own copy; a marker in `$XDG_RUNTIME_DIR/noir-qwen/` keeps each notification to one.

To preview a state without the live service: `omarchy agent look plugin . --set follow=false --set qwen=loading --set since=$(date +%s)`.
