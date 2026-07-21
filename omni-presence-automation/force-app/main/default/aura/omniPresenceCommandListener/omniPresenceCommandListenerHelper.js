({
    LOG_PREFIX: "[PresenceListener]",

    init: function (component) {
        var self = this;
        console.log(self.LOG_PREFIX, "init running");
        var action = component.get("c.getCurrentUserId");
        action.setCallback(this, function (response) {
            var state = response.getState();
            if (state === "SUCCESS") {
                var uid = response.getReturnValue();
                component.set("v.currentUserId", uid);
                console.log(self.LOG_PREFIX, "current user id =", uid);
                self.subscribeToPresenceCommands(component);
            } else {
                console.error(self.LOG_PREFIX, "failed to resolve current user", JSON.stringify(response.getError()));
            }
        });
        $A.enqueueAction(action);
    },

    subscribeToPresenceCommands: function (component) {
        var self = this;
        var empApi = component.find("empApi");
        var channel = component.get("v.channelName");
        console.log(self.LOG_PREFIX, "subscribing to", channel);

        empApi.subscribe(channel, -1, $A.getCallback(function (message) {
            self.handleCommand(component, message);
        })).then(function (subscription) {
            component.set("v.subscription", subscription);
            console.log(self.LOG_PREFIX, "subscribed OK", JSON.stringify(subscription));
            self.toast("Presence automation ready", "Listening for work pick-up.", "success");
        }).catch(function (error) {
            console.error(self.LOG_PREFIX, "subscribe error", JSON.stringify(error));
            self.toast("Presence automation FAILED to subscribe", JSON.stringify(error), "error");
        });
    },

    handleCommand: function (component, message) {
        var self = this;
        var payload = message && message.data ? message.data.payload : null;
        console.log(self.LOG_PREFIX, "event received", JSON.stringify(payload));
        if (!payload) {
            return;
        }

        var targetUserId = payload.Agent_User_Id__c;
        var statusId = payload.Presence_Status_Id__c;
        var currentUserId = component.get("v.currentUserId");
        console.log(self.LOG_PREFIX, "target=", targetUserId, "me=", currentUserId, "statusId=", statusId);

        if (!targetUserId || !statusId || !currentUserId) {
            console.log(self.LOG_PREFIX, "skipped: missing data (check the flow's Get Records / field mappings)");
            return;
        }
        if (targetUserId.substring(0, 15) !== currentUserId.substring(0, 15)) {
            console.log(self.LOG_PREFIX, "skipped: command is for another agent");
            return;
        }

        var omniToolkit = component.find("omniToolkit");
        var statusApiName = payload.Presence_Status_DevName__c;
        var shortStatusId = statusId ? statusId.substring(0, 15) : null;
        console.log(self.LOG_PREFIX, "calling setServicePresenceStatus statusApiName=", statusApiName, "fallbackShortId=", shortStatusId);
        var handleSuccess = function (result) {
            console.log(self.LOG_PREFIX, "presence updated", JSON.stringify(result));
            self.toast("Presence updated", "Switched to " + (statusApiName || "new status") + ".", "success");
        };
        var handleFailure = function (error) {
            console.error(self.LOG_PREFIX, "setServicePresenceStatus failed on all attempts", JSON.stringify(error));
            self.toast("Presence change failed", JSON.stringify(error), "error");
        };
        omniToolkit.setServicePresenceStatus({ statusApiName: statusApiName })
            .then(handleSuccess)
            .catch(function (error1) {
                console.log(self.LOG_PREFIX, "attempt1 statusApiName failed", JSON.stringify(error1), "- retrying with 15-char statusId");
                omniToolkit.setServicePresenceStatus({ statusId: shortStatusId })
                    .then(handleSuccess)
                    .catch(function (error2) {
                        console.log(self.LOG_PREFIX, "attempt2 short statusId failed", JSON.stringify(error2), "- retrying with 18-char statusId");
                        omniToolkit.setServicePresenceStatus({ statusId: statusId })
                            .then(handleSuccess)
                            .catch(handleFailure);
                    });
            });
    },

    toast: function (title, message, variant) {
        var evt = $A.get("e.force:showToast");
        if (evt) {
            evt.setParams({
                title: title,
                message: message,
                type: variant,
                mode: variant === "error" ? "sticky" : "dismissable"
            });
            evt.fire();
        }
    }
})
