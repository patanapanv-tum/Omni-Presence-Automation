#!/usr/bin/env bash
# ============================================================================
# env.sample.sh
# ----------------------------------------------------------------------------
# Copy this file to env.sh and fill in the IDs discovered via bin/discover-ids.sh.
# env.sh is git-ignored so your org IDs don't leak into version control.
# ============================================================================

# ---- MessagingChannel to track --------------------------------------------
# Salesforce Id of the MessagingChannel whose sessions should trigger the
# presence toggle (e.g. Experience_Site, LINE, In-App/Web, WhatsApp).
export CHANNEL_ID_MESSAGING="0MjXXXXXXXXXXXXXXX"

# ---- ServicePresenceStatus: All - Available -------------------------------
export STATUS_ID_ALL_AVAILABLE="0N5XXXXXXXXXXXXXXX"
export STATUS_DEVNAME_ALL_AVAILABLE="All_Available"

# ---- ServicePresenceStatus: Messaging - Available -------------------------
# Primary status: the one you WANT agents to land on when they pick up
# a messaging session (the one the toggle flow will publish for).
export STATUS_ID_MESSAGING_AVAILABLE_A="0N5XXXXXXXXXXXXXXX"
export STATUS_DEVNAME_MESSAGING_AVAILABLE="Available_LiveMessage"

# Duplicate: many demo orgs ship with TWO ServicePresenceStatus rows both
# labeled "Messaging - Available" (different DeveloperNames). If yours has
# a duplicate, set this to the second Id. If not, leave this equal to
# STATUS_ID_MESSAGING_AVAILABLE_A. The Restore flow will treat either
# status as "the agent is on messaging" so we tolerate the duplicate.
export STATUS_ID_MESSAGING_AVAILABLE_B="0N5XXXXXXXXXXXXXXX"
