import * as Notifications from 'expo-notifications';
import { Notifier } from '../prayer/reminders';

const CHANNEL = 'reminders';
let channelReady: string | null = null; // the channel's name as last set (it follows the language)

export const notifier = (channelName: string): Notifier => ({
  cancelAll: () => Notifications.cancelAllScheduledNotificationsAsync(),
  pending: async () => (await Notifications.getAllScheduledNotificationsAsync()).length,
  requestPermission: async () => (await Notifications.requestPermissionsAsync()).granted,
  schedule: async (id, at, title, body) => {
    if (channelReady !== channelName) {
      await Notifications.setNotificationChannelAsync(CHANNEL, {
        name: channelName,
        importance: Notifications.AndroidImportance.HIGH,
      });
      channelReady = channelName;
    }
    await Notifications.scheduleNotificationAsync({
      identifier: id,
      content: { title, body },
      trigger: { type: Notifications.SchedulableTriggerInputTypes.DATE, date: at, channelId: CHANNEL },
    });
  },
});

export const notificationsEnabled = async () => (await Notifications.getPermissionsAsync()).granted;
