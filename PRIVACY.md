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

The app stores these values in its private local preferences (Android
SharedPreferences / iOS NSUserDefaults), and does not separately encrypt them:

- your API key
- the provider base URL
- the selected model
- whether onboarding was completed

The current conversation and your theme choice are kept in memory only for the
current session. They are not written to disk.

## No tracking

The app contains no analytics, no advertising, and no tracking SDK.

## No account

There is no sign-in, no account, and no server operated by the app.

## Deleting your data

- **Settings → Clear conversation** discards the current conversation
  immediately.
- **Settings → Remove key** deletes the saved API key from the device.
- Uninstalling the app removes all locally stored data.

Messages you already sent to the AI provider are held by that provider and are
subject to its own deletion policy.

## Children

The app is not directed at children under 13.

## Changes

This policy is dated. If it changes, the new version is published in this file
with an updated "Last updated" date.

## Contact

Questions about this policy: `REPLACE_WITH_YOUR_CONTACT_EMAIL`
