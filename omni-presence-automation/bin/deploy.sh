#!/usr/bin/env bash
# ============================================================================
# deploy.sh
# ----------------------------------------------------------------------------
# Deploys the org-agnostic pieces + the configured build/ artifacts to the
# specified target org. Runs the Apex test class so this works against
# production orgs too.
#
# Usage:
#   ./bin/deploy.sh <TARGET_ORG_ALIAS_OR_USERNAME>
#
# Prereq: bin/configure-for-org.sh has been run and build/ exists.
# ============================================================================
set -euo pipefail

TARGET_ORG="${1:-}"
if [[ -z "${TARGET_ORG}" ]]; then
    echo "Usage: $0 <TARGET_ORG_ALIAS_OR_USERNAME>" >&2
    exit 1
fi

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"

if [[ ! -d "build/force-app/main/default" ]]; then
    echo "ERROR: build/ not found. Run ./bin/configure-for-org.sh first." >&2
    exit 1
fi

echo "================================================================"
echo "Deploying omni-presence-automation to: ${TARGET_ORG}"
echo "================================================================"

# Phase 1: platform event, Apex, Aura bundle (foundations).
echo ""
echo "Phase 1: Platform Event + Apex + Aura ..."
sf project deploy start \
    --target-org "${TARGET_ORG}" \
    --source-dir build/force-app/main/default/objects/Omni_Presence_Command__e \
    --source-dir build/force-app/main/default/classes \
    --source-dir build/force-app/main/default/aura \
    --test-level RunSpecifiedTests \
    --tests PresenceListenerControllerTest \
    --wait 30

# Phase 2: flows + permission set (which reference status DevNames that must exist).
echo ""
echo "Phase 2: Flows + Permission Set ..."
sf project deploy start \
    --target-org "${TARGET_ORG}" \
    --source-dir build/force-app/main/default/flows \
    --source-dir build/force-app/main/default/permissionsets \
    --wait 30

echo ""
echo "================================================================"
echo "Deploy complete."
echo ""
echo "Manual follow-up (per Lightning App):"
echo "  ./bin/patch-flexipage.sh \"${TARGET_ORG}\" <FlexiPageDeveloperName>"
echo ""
echo "Then in Setup (once per org, once per app):"
echo "  1. Assign the 'SFI Omni Presence Automation' permission set to agents."
echo "  2. Confirm the Lightning App exposes the classic Omni-Channel utility"
echo "     item (runtime_service_omnichannel:omniWidget OR omnichannel:omniChannelUtilityItem)."
echo "     Enhanced Omni-Channel Sidebar can block lightning:omniToolkitAPI."
echo "================================================================"
