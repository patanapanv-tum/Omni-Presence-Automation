#!/usr/bin/env bash
# ============================================================================
# patch-flexipage.sh
# ----------------------------------------------------------------------------
# Retrieves the specified utility-bar FlexiPage from the target org, injects
# the c:omniPresenceCommandListener utility item (idempotent - skips if
# already present), then redeploys the modified FlexiPage.
#
# Preserves all existing utility items in the FlexiPage.
#
# Usage:
#   ./bin/patch-flexipage.sh <TARGET_ORG_ALIAS_OR_USERNAME> <FLEXIPAGE_DEVELOPER_NAME>
#
# Example:
#   ./bin/patch-flexipage.sh "Krungsri Genesys" Service_Console_2_UtilityBar
# ============================================================================
set -euo pipefail

TARGET_ORG="${1:-}"
FLEXIPAGE="${2:-}"
if [[ -z "${TARGET_ORG}" || -z "${FLEXIPAGE}" ]]; then
    echo "Usage: $0 <TARGET_ORG> <FLEXIPAGE_DEVELOPER_NAME>" >&2
    echo "  Find FlexiPage names with: ./bin/discover-ids.sh <TARGET_ORG>" >&2
    exit 1
fi

WORKDIR="$(mktemp -d -t opa-flexipage-XXXXXX)"
trap 'rm -rf "${WORKDIR}"' EXIT

echo "================================================================"
echo "Patching FlexiPage '${FLEXIPAGE}' in org '${TARGET_ORG}'"
echo "================================================================"

echo ""
echo "Retrieving current FlexiPage ..."
sf project retrieve start \
    --target-org "${TARGET_ORG}" \
    --metadata "FlexiPage:${FLEXIPAGE}" \
    --target-metadata-dir "${WORKDIR}" \
    --unzip

RETRIEVED="${WORKDIR}/unpackaged/unpackaged/flexipages/${FLEXIPAGE}.flexipage"
if [[ ! -f "${RETRIEVED}" ]]; then
    echo "ERROR: retrieval did not produce ${RETRIEVED}." >&2
    exit 1
fi

echo ""
echo "Patching in-memory ..."
STATUS_FILE="${WORKDIR}/patch-status"
python3 - "${RETRIEVED}" "${STATUS_FILE}" <<'PY'
import sys, os
path, status_file = sys.argv[1], sys.argv[2]
with open(path, "r") as f:
    content = f.read()

if "c_omniPresenceCommandListener" in content:
    print("  Listener already present - no change needed.")
    with open(status_file, "w") as f:
        f.write("already-present")
    sys.exit(0)

item = """        <itemInstances>
            <componentInstance>
                <componentInstanceProperties>
                    <name>eager</name>
                    <type>decorator</type>
                    <value>true</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>height</name>
                    <type>decorator</type>
                    <value>1</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>icon</name>
                    <type>decorator</type>
                    <value>notification</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>label</name>
                    <type>decorator</type>
                    <value>Presence Automation</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>scrollable</name>
                    <type>decorator</type>
                    <value>false</value>
                </componentInstanceProperties>
                <componentInstanceProperties>
                    <name>width</name>
                    <type>decorator</type>
                    <value>1</value>
                </componentInstanceProperties>
                <componentName>c:omniPresenceCommandListener</componentName>
                <identifier>c_omniPresenceCommandListener</identifier>
            </componentInstance>
        </itemInstances>
"""

marker = "        <name>utilityItems</name>"
if marker not in content:
    print("ERROR: could not find utilityItems region marker in FlexiPage.", file=sys.stderr)
    sys.exit(1)
content = content.replace(marker, item + marker, 1)

with open(path, "w") as f:
    f.write(content)
with open(status_file, "w") as f:
    f.write("injected")
print("  Listener injected.")
PY

PATCH_STATUS="$(cat "${STATUS_FILE}" 2>/dev/null || echo unknown)"
if [[ "${PATCH_STATUS}" == "injected" ]]; then
    echo ""
    echo "Deploying patched FlexiPage ..."
    STAGE="${WORKDIR}/stage/force-app/main/default/flexipages"
    mkdir -p "${STAGE}"
    cp "${RETRIEVED}" "${STAGE}/${FLEXIPAGE}.flexipage-meta.xml"
    cat > "${WORKDIR}/stage/sfdx-project.json" <<EOF
{
  "packageDirectories": [ { "path": "force-app", "default": true } ],
  "name": "opa-flexipage-patch",
  "namespace": "",
  "sfdcLoginUrl": "https://login.salesforce.com",
  "sourceApiVersion": "66.0"
}
EOF
    ( cd "${WORKDIR}/stage" && sf project deploy start \
        --target-org "${TARGET_ORG}" \
        --source-dir "force-app/main/default/flexipages" \
        --wait 20 )
else
    echo ""
    echo "Nothing to deploy - FlexiPage already contains the listener."
fi

echo ""
echo "================================================================"
echo "Done."
echo "Refresh the Lightning App in the browser so agents pick up the new utility."
echo "================================================================"
