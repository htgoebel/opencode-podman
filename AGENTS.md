# Agent Instructions

## Shell scripts

For all shell scripts in this repository:

- Enable `pipefail` (use `#!/bin/bash` with `set -euo pipefail`).
- Provide `--help` and `-h` options that print usage and exit 0.
- Move the usage text into a `usage()` function.
- Use the script's basename in the usage line, e.g. `Usage: $(basename "$0") ...`.
