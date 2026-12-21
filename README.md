# Prayer Tracker

A simple Android app for keeping track of your five daily prayers: which ones you prayed on time, and how many
missed prayers (qada) you still have to make up. Available in English, Uzbek (Latin) and Russian.

## Features

- **Today at a glance**: today's prayers with their times. Tick each one you pray on time.
- **Qada counter**: prayers you didn't tick become owed when the day ends. Tap once each time you make one up and
  watch the count go down.
- **Accurate prayer times** for your location, with the calculation method and Asr school of your choice. They keep
  working offline.
- **Reminders** when each prayer time starts.
- **Home-screen widgets**: tick prayers and make up qada without opening the app.
- **History**: a calendar of every day, coloured by how you did, plus a weekly trend of prayers on time, made up and
  Qiyam.
- **Witr and Qiyam** (Tahajjud), if you want to track them too.
- **Menstruation days** for women: prayers missed on those days are not counted as owed.
- **Backup**: export your history to a file and import it on a new phone.
- **Private**: everything stays on your phone. No account, no ads, no tracking.

## Install

1. Open [**Releases**](https://github.com/sardor-soib/Prayer-tracker/releases) and download the `.apk` file from the
   newest release.
2. Open the file on your phone. Android asks once to allow installs from your browser or file manager. Allow it.
3. Later versions install over the old one and keep your history.

Works on Android 7.0 or newer.

## Using the app

### Getting started
A short introduction, then a few quick questions: your **location**, the **calculation method** for prayer times,
your **gender** (women can mark menstruation days) and which **extra prayers** you want to track (Witr, Qiyam).
You can also enter the qada you already owe, either worked out from your age or as a number per prayer. Everything
can be changed later in **Settings**.

### Your prayer day
A prayer day runs from **Fajr to the next Fajr**, so an Isha prayed after midnight still counts for the evening
before.

### Ticking prayers
On the **Today** screen, tick each prayer you prayed on time. You can untick it until the day ends. When the next
Fajr comes, every obligatory prayer you didn't tick is added to your qada.

### Making up qada
Each time you make up a missed prayer, tap its button in the **Qada** section. The count goes down by one. Made a
mistake? Use **Undo**, or long-press the button.

**Witr** is counted like the obligatory prayers. **Qiyam** is tracked but never added to qada; its time is shown
one hour before Fajr.

### Prayer times
Times are calculated for your location with the method you choose. Pick **Custom angles** to match your local
mosque's timetable. A whole month is saved on your phone, so the app works without internet.

### History
- **By days**: one square per day, coloured from "all on time" to "all owed", so you can see your progress at a
  glance.
- **By prayer**: the same calendar for a single prayer.
- **Weekly trend**: how often you prayed on time, made up missed prayers and prayed Qiyam, week by week.
- Tap any past day to correct it.

### Widgets
Long-press your home screen, choose **Widgets**, then **Prayer Tracker**:
- **Ada**: today's prayers with their times. Tap one to tick it.
- **Qada**: one button per prayer. Tap to make up a missed one; tap again the same day to undo.
- **Ada and Qada**: both together, plus the next prayer and its time.

### Backup and moving to a new phone
In **History**, open the menu and choose **Export history** to save a file. On the new phone, choose
**Import history** and pick that file. Importing replaces whatever history is on that phone.

### Updating from version 1.x
Version 2.0 installs over 1.x and keeps your prayer history. You'll go through the setup once more; choose **Skip**
at starting qada to keep your old count. Add your home-screen widgets again afterwards.

## Privacy

Your history and settings never leave your phone. To look up prayer times, the app sends only your rounded
location (to about 1 km) or your city name to the [Aladhan](https://aladhan.com) prayer-times service.

---

Building the app yourself? See [DEVELOPMENT.md](DEVELOPMENT.md).
