#!/bin/bash
set -euo pipefail
script_root="$(cd "$(dirname "$0")/../.." && pwd)"
exec /bin/bash "$script_root/Sources/RSSStudio/Resources/RealESRGANMLXSetup.sh"
