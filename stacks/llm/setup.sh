#!/usr/bin/env bash
# One-time local setup: the Python venv and this stack's dependencies.
#
# The AICR provider SDK comes from PyPI (pulumi-labs-nvidia-aicr, see
# requirements.txt) and resolves its own plugin from the GitHub releases of
# pulumi-labs/pulumi-nvidia-aicr, so there is no checkout to clone and nothing
# to build.
set -euo pipefail
cd "$(dirname "$0")"

echo "setup: python venv"
[ -d venv ] || python3.12 -m venv venv
./venv/bin/pip install --quiet --upgrade pip
./venv/bin/pip install --quiet -r requirements-dev.txt

echo "setup: done. Next:  . ./creds.sh && ./preflight.sh && pulumi stack select dev"
