#!/usr/bin/env bash
# ============================================================================
# configure-for-org.sh
# ----------------------------------------------------------------------------
# Reads config/env.sh, then find/replaces placeholder tokens in the flow and
# permission-set templates.  Writes into a build/ directory so the source
# templates stay pristine and reusable for the next org.
#
# Usage:
#   ./bin/configure-for-org.sh
#
# Requires: config/env.sh (copy config/env.sample.sh and fill in).
# ============================================================================
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"

ENV_FILE="config/env.sh"
if [[ ! -f "${ENV_FILE}" ]]; then
    echo "ERROR: ${ENV_FILE} not found." >&2
    echo "  Copy config/env.sample.sh to config/env.sh and fill in the IDs." >&2
    echo "  (Run ./bin/discover-ids.sh <target-org> to look them up.)" >&2
    exit 1
fi

# shellcheck disable=SC1090
source "${ENV_FILE}"

: "${CHANNEL_ID_MESSAGING:?Set CHANNEL_ID_MESSAGING in ${ENV_FILE}}"
: "${STATUS_ID_ALL_AVAILABLE:?Set STATUS_ID_ALL_AVAILABLE in ${ENV_FILE}}"
: "${STATUS_ID_MESSAGING_AVAILABLE_A:?Set STATUS_ID_MESSAGING_AVAILABLE_A in ${ENV_FILE}}"
: "${STATUS_ID_MESSAGING_AVAILABLE_B:?Set STATUS_ID_MESSAGING_AVAILABLE_B in ${ENV_FILE}}"
: "${STATUS_DEVNAME_ALL_AVAILABLE:?Set STATUS_DEVNAME_ALL_AVAILABLE in ${ENV_FILE}}"
: "${STATUS_DEVNAME_MESSAGING_AVAILABLE:?Set STATUS_DEVNAME_MESSAGING_AVAILABLE in ${ENV_FILE}}"

BUILD_DIR="build/force-app/main/default"
echo "Preparing ${BUILD_DIR} ..."
rm -rf build
mkdir -p "${BUILD_DIR}/flows" "${BUILD_DIR}/permissionsets"

# Copy every non-template file to the build directory as-is.
cp -R force-app/main/default/aura         "${BUILD_DIR}/"
cp -R force-app/main/default/classes      "${BUILD_DIR}/"
cp -R force-app/main/default/objects      "${BUILD_DIR}/"

apply_substitutions() {
    local src="$1"
    local dest="$2"
    # macOS-safe sed usage: read whole file, do replacements, write out.
    python3 - "$src" "$dest" <<'PY'
import sys, os
src, dest = sys.argv[1], sys.argv[2]
with open(src, "r") as f:
    content = f.read()
mapping = {
    "__CHANNEL_ID_MESSAGING__":               os.environ["CHANNEL_ID_MESSAGING"],
    "__STATUS_ID_ALL_AVAILABLE__":            os.environ["STATUS_ID_ALL_AVAILABLE"],
    "__STATUS_ID_MESSAGING_AVAILABLE_A__":    os.environ["STATUS_ID_MESSAGING_AVAILABLE_A"],
    "__STATUS_ID_MESSAGING_AVAILABLE_B__":    os.environ["STATUS_ID_MESSAGING_AVAILABLE_B"],
    "__STATUS_DEVNAME_ALL_AVAILABLE__":       os.environ["STATUS_DEVNAME_ALL_AVAILABLE"],
    "__STATUS_DEVNAME_MESSAGING_AVAILABLE__": os.environ["STATUS_DEVNAME_MESSAGING_AVAILABLE"],
}
for token, value in mapping.items():
    content = content.replace(token, value)
os.makedirs(os.path.dirname(dest), exist_ok=True)
with open(dest, "w") as f:
    f.write(content)
PY
}

for flow in force-app/main/default/flows/*.flow-meta.xml; do
    name="$(basename "${flow}")"
    echo "  -> flows/${name}"
    apply_substitutions "${flow}" "${BUILD_DIR}/flows/${name}"
done

for pset in force-app/main/default/permissionsets/*.permissionset-meta.xml; do
    name="$(basename "${pset}")"
    echo "  -> permissionsets/${name}"
    apply_substitutions "${pset}" "${BUILD_DIR}/permissionsets/${name}"
done

# Copy an sfdx-project.json into build/ so `sf project deploy` works there.
cat > build/sfdx-project.json <<EOF
{
  "packageDirectories": [ { "path": "force-app", "default": true } ],
  "name": "omni-presence-automation-build",
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "66.0"
}
EOF

echo ""
echo "Verifying no template placeholders remain in build/ ..."
remaining=$(grep -R --line-number '__[A-Z_]\+__' build 2>/dev/null || true)
if [[ -n "${remaining}" ]]; then
    echo "ERROR: unreplaced placeholders found:" >&2
    echo "${remaining}" >&2
    exit 1
fi

echo ""
echo "Configuration complete.  Ready to deploy from build/."
echo "Next: ./bin/deploy.sh <target-org>"
