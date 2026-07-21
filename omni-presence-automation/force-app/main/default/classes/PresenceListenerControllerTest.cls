@isTest
private class PresenceListenerControllerTest {
    @isTest
    static void returnsRunningUserId() {
        System.assertEquals(
            UserInfo.getUserId(),
            PresenceListenerController.getCurrentUserId(),
            'Controller should return the running user Id'
        );
    }
}
