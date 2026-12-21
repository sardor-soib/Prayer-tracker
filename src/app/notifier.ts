import * as Notifications from 'expo-notifications';
import { Notifier } from '../prayer/reminders';

const CHANNEL = 'reminders';

export const notifier = (channelName: string): Notifier => ({
  cancelAll: () => Notifications.cancelAllScheduledNotificationsAsync(),
  requestPermission: async () => (await Notifications.requestPermissionsAsync()).granted,
  schedule: async (id, at, title, body) => {
    await Notifications.setNotificationChannelAsync(CHANNEL, {
      name: channelName,
      importance: Notifications.AndroidImportance.HIGH,
    });
    await Notifications.scheduleNotificationAsync({
      identifier: id,
      content: { title, body },
      trigger: { type: Notifications.SchedulableTriggerInputTypes.DATE, date: at, channelId: CHANNEL },
    });
  },
});

export const notificationsEnabled = async () => (await Notifications.getPermissionsAsync()).granted;
