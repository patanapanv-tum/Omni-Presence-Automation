# Omni-Channel Presence Automation

Automatically toggle a Salesforce Omni-Channel agent's presence status between
**All - Available** and **Messaging - Available** when they pick up or end a
messaging session, and restore them to **All - Available** when they finish
their last messaging session (capacity 0%).

Portable SFDX project. Deploy to any Salesforce org after a one-time ID remap.

---

## Table of Contents

1. [What This Solves](#what-this-solves)
2. [Architecture](#architecture)
3. [Components in the Package](#components-in-the-package)
4. [Prerequisites](#prerequisites)
5. [Deployment (New Org, Start Here)](#deployment-new-org-start-here)
6. [Post-Deploy Setup UI Steps](#post-deploy-setup-ui-steps)
7. [Testing](#testing)
8. [Adding a Second Lightning App](#adding-a-second-lightning-app)
9. [Troubleshooting](#troubleshooting)
10. [File Layout](#file-layout)

---

## What This Solves

Contact-center agents on Salesforce Omni-Channel typically start their shift on a
broad presence status like **All - Available** so any work item (case, phone,
messaging) can route to them. When a **messaging** conversation comes in, some
teams want the agent auto-switched to a messaging-only status like **Messaging -
Available** so no additional non-messaging work interrupts the chat, and then
returned to **All - Available** once the conversation ends and the agent has no
other active work.

This project automates that toggle end-to-end without any manual agent action.

**Design constraint that shapes everything:** Salesforce does **not** expose a
server-side API to change a user's Omni-Channel presence.
`UserServicePresence` is not writable via DML/Flow/Apex. The only supported way
to switch presence is `lightning:omniToolkitAPI.setServicePresenceStatus()`
which must run **client-side, inside the agent's active console session**. So we
need a server → client bridge, which is what a Platform Event provides.

---

## Architecture

```
┌────────────────────────────────────────────────────────────────────────────┐
│                              SERVER SIDE                                   │
│                                                                            │
│  ┌───────────────────────────────┐    ┌────────────────────────────────┐   │
│  │ AgentWork.Status changes      │    │ MessagingSession.Status = Ended│   │
│  │ (Opened / Closed)             │    │ (channel = tracked channel)    │   │
│  └──────────────┬────────────────┘    └────────────────┬───────────────┘   │
│                 │                                      │                   │
│                 ▼                                      ▼                   │
│  ┌───────────────────────────────┐    ┌────────────────────────────────┐   │
│  │ Flow:                         │    │ Flow:                          │   │
│  │ SFI_Toggle_Messaging_Presence │    │ SFI_Restore_Presence_On_       │   │
│  │ _On_AgentWork                 │    │ Messaging_Session_End          │   │
│  │                               │    │                                │   │
│  │ • Confirms session on tracked │    │ • Finds handling agent         │   │
│  │   channel                     │    │ • Reads current presence       │   │
│  │ • Reads current presence      │    │ • Confirms 0% other capacity   │   │
│  │ • Decides toggle direction    │    │ • Tolerates dup "Messaging"    │   │
│  └──────────────┬────────────────┘    └────────────────┬───────────────┘   │
│                 │                                      │                   │
│                 └───────────────┬──────────────────────┘                   │
│                                 ▼                                          │
│                    ┌────────────────────────────┐                          │
│                    │ Platform Event:            │                          │
│                    │ Omni_Presence_Command__e   │  ◄── the bridge          │
│                    │  • Agent_User_Id__c        │                          │
│                    │  • Presence_Status_Id__c   │                          │
│                    │  • Presence_Status_DevName__c │                       │
│                    └────────────┬───────────────┘                          │
└─────────────────────────────────┼──────────────────────────────────────────┘
                                  │  (CometD subscription via empApi)
┌─────────────────────────────────┼──────────────────────────────────────────┐
│                              CLIENT SIDE                                   │
│                                 ▼                                          │
│           ┌───────────────────────────────────────────┐                    │
│           │ Aura utility item in the Lightning App:   │                    │
│           │ c:omniPresenceCommandListener             │                    │
│           │                                           │                    │
│           │ 1. Filters events to the running user     │                    │
│           │ 2. Calls omniToolkit.setServicePresenceStatus │                │
│           │    (statusApiName → statusId 15 → 18 char) │                   │
│           │ 3. Toasts success / failure to the agent  │                    │
│           └───────────────────────────────────────────┘                    │
│                                 │                                          │
│                                 ▼                                          │
│              Agent's presence in the Omni-Channel widget flips.            │
└────────────────────────────────────────────────────────────────────────────┘
```

**Key events in a happy-path messaging session:**

1. Customer starts a chat on the tracked MessagingChannel.
2. Salesforce Omni routes the work → `AgentWork` created → agent accepts → `Status = Opened`.
3. `SFI_Toggle_Messaging_Presence_On_AgentWork` sees Status=Opened + agent presence = All-Available → publishes event → agent's browser session flips to **Messaging - Available**.
4. Customer or agent ends the chat → `MessagingSession.Status = Ended`.
5. `SFI_Restore_Presence_On_Messaging_Session_End` fires. Checks agent has no other active AgentWork → publishes event → agent's browser session flips to **All - Available**.
6. If the underlying `AgentWork.Status` also transitions to Closed (integration-dependent), the same restore is triggered from the AgentWork side as a fallback.

---

## Components in the Package

| # | Type              | Name                                              | Org-agnostic? | Purpose                                                             |
|---|-------------------|---------------------------------------------------|---------------|---------------------------------------------------------------------|
| 1 | Platform Event    | `Omni_Presence_Command__e` (+ 3 fields)           | Yes           | Server→client bridge                                                |
| 2 | Apex Class        | `PresenceListenerController`                      | Yes           | Returns running user Id to the client component                     |
| 3 | Apex Test         | `PresenceListenerControllerTest`                  | Yes           | Coverage for prod deploys                                           |
| 4 | Aura Bundle       | `omniPresenceCommandListener`                     | Yes           | Subscribes to events, calls Omni Toolkit                            |
| 5 | Flow              | `SFI_Toggle_Messaging_Presence_On_AgentWork`      | No (remap)    | Toggle on AgentWork open/close                                      |
| 6 | Flow              | `SFI_Restore_Presence_On_Messaging_Session_End`   | No (remap)    | Restore on session end, with capacity check                         |
| 7 | Permission Set    | `SFI_Omni_Presence_Automation`                    | No (remap)    | Grants agents access to the target Messaging-Available status       |
| + | FlexiPage patch   | `<Your_Lightning_App>_UtilityBar`                 | No (per app)  | Adds the listener utility item to each Lightning App                |

Files 5, 6, 7 are shipped as **templates with `__PLACEHOLDER__` tokens** for the
org-specific IDs. `bin/configure-for-org.sh` produces a deployable copy in
`build/` after you fill in `config/env.sh`.

---

## Prerequisites

- Salesforce CLI (`sf`) authenticated to the target org.
- Python 3 (used by `bin/configure-for-org.sh` and `bin/patch-flexipage.sh`; ships on macOS/Linux by default).
- The target org has **Omni-Channel enabled** with at least:
  - A `ServicePresenceStatus` named **All - Available** (`All_Available` is the usual DeveloperName).
  - A `ServicePresenceStatus` labeled **Messaging - Available** (any DeveloperName; many demo orgs have `Available_LiveMessage`).
  - A `MessagingChannel` (Enhanced Messaging is fine) to track.
  - A `ServiceChannel` `sfdc_livemessage` (auto-provisioned once Enhanced Messaging is enabled).
- The Lightning App you want to wire has a **utility bar** with the classic Omni-Channel widget
  (`runtime_service_omnichannel:omniWidget` or `omnichannel:omniChannelUtilityItem`).
  Enhanced Omni-Channel Sidebar can block `lightning:omniToolkitAPI`; see [Troubleshooting](#troubleshooting).

---

## Deployment (New Org, Start Here)

### 1. Discover the IDs

```bash
./bin/discover-ids.sh "<TargetOrgAlias>"
```

This prints:

- All `ServicePresenceStatus` rows (find `All - Available` and `Messaging - Available`).
- All `MessagingChannel` rows (find the one you want to track).
- All utility-bar FlexiPages (candidates to patch).

**Watch for duplicate "Messaging - Available"** rows with different
DeveloperNames. This is common in demo orgs. If you see two, note both Ids —
the flows already tolerate both.

### 2. Fill in the config

```bash
cp config/env.sample.sh config/env.sh
# then edit config/env.sh with the IDs from step 1
```

If your org has no duplicate Messaging - Available, set
`STATUS_ID_MESSAGING_AVAILABLE_B` to the same value as
`STATUS_ID_MESSAGING_AVAILABLE_A`.

### 3. Generate the deployable build

```bash
./bin/configure-for-org.sh
```

This validates that every `__PLACEHOLDER__` was substituted and writes a
deployable copy under `build/`.

### 4. Deploy

```bash
./bin/deploy.sh "<TargetOrgAlias>"
```

This deploys in two phases:

- **Phase 1:** `Omni_Presence_Command__e` platform event + 3 fields, both Apex classes, the Aura bundle. Runs `PresenceListenerControllerTest`.
- **Phase 2:** Both flows (Active), permission set.

### 5. Patch each Lightning App's utility bar

```bash
./bin/patch-flexipage.sh "<TargetOrgAlias>" <FlexiPageDeveloperName>
```

The script retrieves the current FlexiPage, injects the listener utility item
(preserving every existing item), and redeploys. Idempotent — safe to re-run.

Example for the Service Console and Commercial Banking apps:

```bash
./bin/patch-flexipage.sh "TargetOrg" Service_Console_2_UtilityBar
./bin/patch-flexipage.sh "TargetOrg" Commercial_Banking_UtilityBar
```

---

## Post-Deploy Setup UI Steps

The metadata deploy can't do these — they're per-user or Setup-level.

1. **Assign the permission set** to messaging agents.
   Setup → Permission Sets → **SFI Omni Presence Automation** → Manage Assignments → Add Assignments.
   Or via CLI: `sf org assign permset --name SFI_Omni_Presence_Automation --target-org <alias>`.

2. **Confirm the classic Omni-Channel utility item exists** in the Lightning App.
   Setup → App Manager → your app → Edit → Utility Items → verify **Omni-Channel** is present.

3. **Disable Enhanced Omni-Channel Sidebar** if it's blocking the toolkit API.
   Setup → Omni-Channel Settings → uncheck "Enable Enhanced Omni-Channel Sidebar"
   (if it's on and you see `lightning:omniToolkitAPI` errors — see Troubleshooting).

4. **Refresh** the Lightning App in the agent's browser so the newly-deployed
   Aura utility loads. A toast "Presence automation ready" should appear.

---

## Testing

### Smoke test the event bridge

Without a real messaging session, publish a test event to force yourself back
to All - Available:

```bash
./bin/publish-test-event.sh \
    "<TargetOrg>" \
    <YourUserId> \
    <StatusIdForAllAvailable> \
    All_Available
```

Watch the browser's DevTools console for `[PresenceListener]` log lines. On
success a "Presence updated" toast appears.

### End-to-end test

1. Set yourself manually to **Messaging - Available** in the widget.
2. Trigger a messaging conversation on the tracked channel.
3. Accept the AgentWork → nothing should change (you're already on Messaging-Available).
4. End the messaging session.
5. Within a few seconds, presence should flip to **All - Available**.

Alternate flow:

1. Set yourself to **All - Available**.
2. Accept a new messaging session → presence flips to **Messaging - Available**.
3. End the session → presence flips back to **All - Available**.

### Multi-session capacity test

1. Set yourself to **All - Available**.
2. Accept **two** messaging sessions (one → toggle to Messaging-Available, second → no change).
3. End the first session → presence stays on **Messaging - Available** (still have 1 other active AgentWork).
4. End the second session → presence flips to **All - Available**.

---

## Adding a Second Lightning App

If a second team on a different app also handles messaging:

```bash
./bin/patch-flexipage.sh "<TargetOrg>" <SecondFlexiPageDeveloperName>
```

Nothing else needs redeploying — the platform event + Aura bundle + flows are
org-wide, so any Lightning App with the listener utility item will react.

---

## Troubleshooting

### `Error: statusId: 0N5... is not available.`

The permission set isn't assigned to the running user **or** the status
DeveloperName in the permission set doesn't exist in this org.

- Check: `sf data query --query "SELECT DeveloperName FROM ServicePresenceStatus"` on the target org.
- Fix: update `STATUS_DEVNAME_MESSAGING_AVAILABLE` in `config/env.sh`, re-run configure + deploy.
- Re-assign the permission set to your user.

### `Error: presence cannot be changed` / `omniToolkit API not available`

Enhanced Omni-Channel Sidebar is likely enabled and blocking
`lightning:omniToolkitAPI`.

- Setup → Omni-Channel Settings → disable "Enable Enhanced Omni-Channel Sidebar".
- Ensure the Lightning App has the classic **Omni-Channel** utility item.
- Refresh the app.

### Restore flow fired but presence stayed on Messaging - Available

Almost always the **duplicate Messaging - Available status** problem: the agent
is on a different `ServicePresenceStatus` Id than the flow was configured for.

- Check the agent's presence: `SELECT ServicePresenceStatusId FROM UserServicePresence WHERE UserId='...' AND StatusEndDate = NULL`.
- Compare to `STATUS_ID_MESSAGING_AVAILABLE_A` and `_B` in `config/env.sh`.
- If a third duplicate exists, extend the flow decision to cover it (or delete the duplicate status in Setup).

### AgentWork stays `Opened` after a MessagingSession ends

Third-party integrations (notably Genesys) sometimes never transition
AgentWork to Closed. The **restore flow's** capacity check (`Get_Other_Active_Work`)
sees these stale rows and treats them as active work → presence never restores.

Options:

- Have the integration close AgentWork properly (preferred).
- Add a scheduled Flow that closes AgentWork whose associated MessagingSession is Ended.
- Change the capacity check to look at active `MessagingSession` records instead of `AgentWork`.

### The listener utility item deployed but the browser console shows no `[PresenceListener]` logs

- The utility item may not be on the current Lightning App's flexipage. Confirm via `sf project retrieve start --metadata FlexiPage:<Name>`.
- Or the browser has a cached version of the flexipage — hard-refresh (⌘⇧R / Ctrl+F5).

### Test class fails to deploy in Production

The test class covers only `PresenceListenerController.getCurrentUserId`. If
your prod org's overall coverage is below 75%, you'll need to run all local
tests instead of specified tests:

```bash
sf project deploy start --target-org <alias> --source-dir build/force-app --test-level RunLocalTests
```

---

## File Layout

```
omni-presence-automation/
├── README.md                                # this file
├── sfdx-project.json                        # SFDX project descriptor
├── .forceignore                             # keeps docs / helpers out of deploys
├── .gitignore
├── config/
│   ├── env.sample.sh                        # copy to env.sh and fill in
│   └── env.sh                               # (git-ignored) your real IDs
├── bin/
│   ├── discover-ids.sh                      # list statuses/channels/flexipages
│   ├── configure-for-org.sh                 # placeholder → real ID substitution
│   ├── deploy.sh                            # two-phase deploy
│   ├── patch-flexipage.sh                   # inject listener into a FlexiPage
│   └── publish-test-event.sh                # smoke-test the event bridge
├── examples/
│   └── flexipage-utility-item-snippet.xml   # what patch-flexipage.sh injects
├── force-app/main/default/
│   ├── aura/omniPresenceCommandListener/    # client-side listener
│   ├── classes/                             # Apex controller + test
│   ├── flows/                               # two record-triggered flows (TEMPLATES)
│   ├── objects/Omni_Presence_Command__e/    # platform event + 3 fields
│   └── permissionsets/                      # permission set (TEMPLATE)
└── build/                                   # generated by configure-for-org.sh
```

Everything under `force-app/` is source. `build/` is regenerated on every
`configure-for-org.sh` run — never edit it directly.
