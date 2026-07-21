#!/usr/bin/env bash
# ============================================================================
# publish-test-event.sh
# ----------------------------------------------------------------------------
# Publishes a single Omni_Presence_Command__e event targeting the specified
# user, forcing their console session to switch to the given ServicePresenceStatus.
# Useful to unstick a user or smoke-test the platform-event -> Aura chain
# without needing an actual messaging session.
#
# Usage:
#   ./bin/publish-test-event.sh <TARGET_ORG> <AGENT_USER_ID> <STATUS_ID> <STATUS_DEVNAME>
#
# Example (Krungsri Genesys, switch me back to All - Available):
#   ./bin/publish-test-event.sh "Krungsri Genesys" 005fj00000IzPVN 0N5fj000000yJ6HCAU All_Available
# ============================================================================
set -euo pipefail

TARGET_ORG="${1:-}"
USER_ID="${2:-}"
STATUS_ID="${3:-}"
STATUS_DEV="${4:-}"

if [[ -z "${TARGET_ORG}" || -z "${USER_ID}" || -z "${STATUS_ID}" || -z "${STATUS_DEV}" ]]; then
    echo "Usage: $0 <TARGET_ORG> <AGENT_USER_ID> <STATUS_ID> <STATUS_DEVNAME>" >&2
    exit 1
fi

echo "Publishing Omni_Presence_Command__e -> user ${USER_ID}, status ${STATUS_DEV} (${STATUS_ID}) in ${TARGET_ORG} ..."
sf data create record \
    --target-org "${TARGET_ORG}" \
    --sobject Omni_Presence_Command__e \
    --values "Agent_User_Id__c='${USER_ID}' Presence_Status_Id__c='${STATUS_ID}' Presence_Status_DevName__c='${STATUS_DEV}'"

echo "Done. Watch the agent's browser console for [PresenceListener] log lines."
