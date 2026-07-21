public with sharing class PresenceListenerController {
    /**
     * Returns the running user's Id so the omniPresenceCommandListener utility
     * component (which runs in every agent's console session) can filter the
     * broadcast Omni_Presence_Command__e events and only act on commands aimed
     * at the current agent.
     */
    @AuraEnabled(cacheable=true)
    public static Id getCurrentUserId() {
        return UserInfo.getUserId();
    }
}
