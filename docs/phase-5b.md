# Phase 5B saves and Firebase

The app opens its local save before starting Firebase. The application
documents directory holds the version 1 JSON primary and a previous validated
backup. Each write flushes a sibling temporary file before replacing the
destination by rename. Saves from the same repository instance are serialized.
The SHA-256 checksum covers canonical JSON without the checksum property.
It detects corruption and accidental modification. Wallet authority must be
enforced by a trusted service.

A settled turn saves the board and economy together. The engine also saves a
stable first pick, frost changes, Flash usage and a pending swap after pair
resolution. Suspended runs stop charging time between processes. A completed
first flip resumes open. During the initial peek the full peek restarts. A
pending boss or Tremor swap replays the telegraph from the start with the
original targets and then commits once. A partial second flip or mismatch hold
falls back to the previous checkpoint. A Flash preview ends on restore without
changing the saved logical slot states. If a run fails checkpoint validation,
the campaign remains available. A completed level is recorded durably and clears
the active run. Its result overlay is transient.

The cloud record is scoped to a Firebase UID. It contains campaign records,
chest claim markers and achievement identifiers. Highest unlocked level, best
stars and scores, and fastest comparable ranked time merge forward. Assist
results have their own record. Active runs, preferences, wallet balances and
booster inventory remain installation-local. Stable run reward IDs and global
milestone IDs protect local settlement. Sync merges claim markers without
granting loot again. Two offline installations can each hold their own local
award if both claim before synchronizing. Production monetization and shared
currency synchronization require a trusted, server-authoritative transaction
ledger that validates purchases and grants and settles each stable transaction
ID at most once. Local balances cannot serve as authoritative wallet balances. The client rules
deny access to any wallet or entitlement document and exclude those fields
from the campaign document. Campaign records are personal client-reported
progress and cannot be used as authoritative competition results.

Anonymous accounts can be used on the installation where Firebase Auth stored
the session. Cross-device sync requires both devices to authenticate as the
same UID. The account-linking interface accepts future Play Games and Apple
credentials. Provider sign-in screens and account recovery are deferred.

## Isolated Firebase Emulator Suite

Run the Firebase CLI against the demo project.

```sh
firebase emulators:start --project demo-mflip-phase5b --only auth,firestore
```

For a USB Android device, use `adb reverse tcp:9099 tcp:9099` and
`adb reverse tcp:8080 tcp:8080`. Then run the app with
`--dart-define=MFLIP_FIREBASE_EMULATOR_HOST=127.0.0.1`. For an Android emulator
using the host gateway, use `10.0.2.2`. Local plaintext traffic is enabled in
the debug manifest. Use a test installation for the demo environment.

## Dedicated Firebase project

Register the relevant platform apps in a dedicated project. Enable Anonymous
sign-in and create a Firestore database in the approved location. Apply
`firestore.rules` only to the dedicated project after review. Supply the
platform's Firebase options through `--dart-define-from-file` using
`mflip-firebase.example.json` as the template. Keep the filled file local.
The app initializes FlutterFire from these options. Native service JSON or
plist files are therefore optional here. Keep any local native configurations,
service-account keys and signing material out of Git.

FlutterFire configuration and anonymous sign-in are described in the
[Flutter setup guide](https://firebase.google.com/docs/flutter/setup) and
[anonymous authentication guide](https://firebase.google.com/docs/auth/flutter/anonymous-auth).
