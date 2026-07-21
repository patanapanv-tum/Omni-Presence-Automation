#!/usr/bin/env bash
# ============================================================================
# discover-ids.sh
# ----------------------------------------------------------------------------
# Prints the ServicePresenceStatus, MessagingChannel, and (patchable) FlexiPage
# information you'll need to configure this project for a target org.
#
# Usage:
#   ./bin/discover-ids.sh <TARGET_ORG_ALIAS_OR_USERNAME>
#
# Example:
#   ./bin/discover-ids.sh "Krungsri Genesys"
# ============================================================================
set -euo pipefail

TARGET_ORG="${1:-}"
if [[ -z "${TARGET_ORG}" ]]; then
    echo "Usage: $0 <TARGET_ORG_ALIAS_OR_USERNAME>" >&2
    exit 1
fi

echo "================================================================"
echo "Discovering IDs in org: ${TARGET_ORG}"
echo "================================================================"

echo ""
echo "---- Service Presence Statuses -----------------------------------"
echo "(Look for 'All - Available' and 'Messaging - Available'.  Watch"
echo " for DUPLICATE 'Messaging - Available' rows with different DeveloperNames;"
echo " if you find them, set STATUS_ID_MESSAGING_AVAILABLE_A to the one your"
echo " agents should land on and STATUS_ID_MESSAGING_AVAILABLE_B to the duplicate.)"
echo ""
sf data query \
    --query "SELECT Id, DeveloperName, MasterLabel FROM ServicePresenceStatus ORDER BY MasterLabel, DeveloperName" \
    --target-org "${TARGET_ORG}" \
    --result-format human

echo ""
echo "---- Messaging Channels ------------------------------------------"
echo "(Copy the Id of the channel you want to track.)"
echo ""
sf data query \
    --query "SELECT Id, DeveloperName, MasterLabel, MessageType, IsActive FROM MessagingChannel ORDER BY MasterLabel" \
    --target-org "${TARGET_ORG}" \
    --result-format human

echo ""
echo "---- Utility-Bar FlexiPages (candidates to patch) ----------------"
echo "(Pick the FlexiPage(s) tied to the Lightning App(s) whose agents"
echo " should get presence automation.  Run bin/patch-flexipage.sh <name>"
echo " for each one after deploy.)"
echo ""
sf data query \
    --query "SELECT DeveloperName, MasterLabel FROM FlexiPage WHERE Type='UtilityBar' ORDER BY DeveloperName" \
    --target-org "${TARGET_ORG}" \
    --use-tooling-api \
    --result-format human

echo ""
echo "================================================================"
echo "Next steps:"
echo "  1. Copy config/env.sample.sh to config/env.sh and fill in the values."
echo "  2. Run ./bin/configure-for-org.sh"
echo "  3. Run ./bin/deploy.sh \"${TARGET_ORG}\""
echo "  4. For each Lightning App, run ./bin/patch-flexipage.sh \"${TARGET_ORG}\" <FlexiPageDeveloperName>"
echo "================================================================"
