# Privacy Policy

**Last updated:** 2026-10-21

ChatterBox AI is a Flutter chat client that talks directly to an AI provider
you configure. This policy describes what the app does with your data.

## What leaves your device

When you send a message, the app sends it — together with the earlier messages
in the current conversation and your API key — to the AI provider you
configured. By default that is River AI at `https://api.river.ai/v1`; you can
change the base URL in Settings. The app also requests that provider's model
list when it needs to show available models. The provider's own privacy policy
and terms govern how it handles that data.

The app has no backend server of its own. It does not proxy, relay, or store
your messages anywhere else.

## What stays on your device

Two different stores are used, and they are not equally protected:

**Platform secure storage** (Android Keystore–backed encryption via
`flutter_secure_storage`, iOS Keychain):

- your API key

**Private local preferences** (Android SharedPreferences / iOS NSUserDefaults),
which are not separately encrypted:

- the provider base URL
- the selected model
- your saved conversations (titles and message text)
- whether onboarding was completed
- your language choice
- whether the daily reminder is on, and at what time

Your theme choice is kept in memory only for the current session.

Because the conversation history lives in preferences rather than in secure
storage, anyone with filesystem access to an unlocked, rooted or jailbroken
device can read it. The app sets `android:allowBackup="false"`, so the history
is not copied off the device by Android cloud or ADB backup.

## No tracking

The app contains no analytics, no advertising, and no tracking SDK.

## No account

There is no sign-in, no account, and no server operated by the app.

## Deleting your data

- **Chats screen → delete icon** removes a single saved conversation.
- **Settings → Clear conversation** deletes every saved conversation on the
  device.
- **Settings → Remove key** deletes the API key from secure storage.
- Turning the daily reminder off cancels the scheduled notification.
- Uninstalling the app removes the local preferences (including the saved conversations). On iOS the **Keychain item holding the API key can survive an uninstall**; remove the key in Settings first if that matters to you.

Messages you already sent to the AI provider are held by that provider and are
subject to its own deletion policy.

## Children

The app is not directed at children under 13.

## Changes

This policy is dated. If it changes, the new version is published in this file
with an updated "Last updated" date.

## Contact

Questions about this policy: `REPLACE_WITH_YOUR_CONTACT_EMAIL`
