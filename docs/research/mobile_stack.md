# Mobile stack for long / background audio recording (iOS + Android), checked 30 December 2026

Recommendation up front: **stay on Capacitor 8**, with `@capgo/capacitor-audio-recorder` 8.4.x (`format: 'aac'`) + `@capawesome-team/capacitor-android-foreground-service` 8.x (`Microphone` type) + `@capgo/capacitor-uploader` 8.x, gated by a 4-hour real-device spike. Fallback: Expo + `react-native-audio-api` 1.0.3. No code was run for this research; everything about behaviour comes from docs and source.

Method notes: repos were shallow/sparse cloned (31 MB) to `C:\Users\hp\AppData\Local\Temp\claude\s\937289382891\scratchpad\mobile`. Source was read from default branches, which can be ahead of npm releases (expo main is SDK 59 pre-release). GitHub's unauthenticated API rate limit stopped some issue searches and all repo-metadata calls. Apple Developer Forums returned HTTP 429, so forum statements are from search summaries only and marked UNVERIFIED.

## 1. iOS: what background capture is allowed

### Takeaway
Recording started in the foreground continues in the background and on a locked screen with `UIBackgroundModes: audio`. Do not plan on starting from the background, capturing phone calls, or surviving force-quit.

### Cited Findings
- "To continue recording audio when your app transitions to the background (for example, when the screen locks), add the `audio` value to the UIBackgroundModes key"; the record category does not stop phone calls, alarms or other non-mixable sessions from interrupting — [Apple: AVAudioSession.Category.record](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/record)
- `cannotStartRecording`: "usually occurs when an app starts a mixable recording from the background and it isn't configured as an Inter-App Audio app" — [Apple](https://developer.apple.com/documentation/coreaudiotypes/avaudiosession/errorcode/cannotstartrecording)
- UNVERIFIED (page not opened): a DTS reply of Aug 2019 says apps will not in general be allowed to start recording while in the background — [forum 120038](https://developer.apple.com/forums/thread/120038). Related thread on setActive failing after a phone call in background, not read — [forum 813278](https://developer.apple.com/forums/thread/813278)
- Interruptions are delivered as notifications; through iOS 26 observe `interruptionNotification` and check `shouldResume`; iOS 27 deprecates it in favour of new lifecycle notifications with a resumption recommendation — [Apple: handling audio interruptions](https://developer.apple.com/documentation/avfaudio/handling-audio-interruptions)
- After a media-services reset, apps should not go active until prompted by user action — [QA1749](https://developer.apple.com/library/archive/qa/qa1749/_index.html)
- Orange indicator "means the microphone is being used by an app" — [Apple Support 108331](https://support.apple.com/en-us/108331)
- Force-quit from the app switcher cancels background URLSession transfers and the system does not relaunch the app; system termination keeps transfers recoverable — [Apple: background URLSessionConfiguration](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/background(withidentifier:))
- UNVERIFIED (search summary only): no public API gives a third-party app the audio of a phone call it is not carrying — [forum 841340](https://developer.apple.com/forums/thread/841340)

### Inferences
- Force-quit ends recording too (the process is gone). No Apple page saying this specifically about recording was opened.
- Siri, calls, alarms and other apps' non-mixable sessions can all pause capture; the app must show "paused", try to resume, and ask the user to reopen if resume fails.
- Other apps' audio cannot be captured by a normal mic recorder; only what the mic physically hears.

### Gaps
- No Apple documentation page found that states the call-capture ban or the other-app-audio ban outright.
- iOS 27 behaviour of each library against the new lifecycle notifications is untested.

## 2. Android: foreground service, permissions, restrictions

### Takeaway
A `microphone` foreground service started while the app is visible is the supported route. It cannot be created from the background, a phone call silences the recording, and vendor battery managers can still kill it.

### Cited Findings
- Manifest: `foregroundServiceType="microphone"`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MICROPHONE`; runtime `RECORD_AUDIO`. "you cannot create a `microphone` foreground service while your app is in the background" or from `BOOT_COMPLETED`, with few exceptions. Use case named: "voice recorders" — [FGS types](https://developer.android.com/develop/background-work/services/fgs/service-types)
- On Android 14+, creating a while-in-use FGS from the background throws `SecurityException`; `startForegroundService()` must be called with a visible activity unless exempt (e.g. started from a notification or widget) — [FGS background-start restrictions](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
- "The call always receives audio" during a voice call; an ordinary app cannot capture it. Two ordinary apps: one gets audio, the other silence; a privacy-sensitive source (e.g. VOICE_COMMUNICATION) wins. `AudioRecordingCallback.isClientSilenced()` reports silencing — [Sharing audio input](https://developer.android.com/media/platform/sharing-audio-input)
- Playback capture of other apps needs MediaProjection consent and only covers usage MEDIA, GAME or UNKNOWN from apps that allow it — [Capture video and audio playback](https://developer.android.com/media/platform/av-capture)
- Android 16: jobs running alongside a foreground service now obey job runtime quota (affects WorkManager uploads); use user-initiated data transfer jobs — [Android 16 changes](https://developer.android.com/about/versions/16/behavior-changes-all). UIDT needs API 34+, `RUN_USER_INITIATED_JOBS`, and scheduling while visible — [UIDT](https://developer.android.com/develop/background-work/background-tasks/uidt)
- Android 15 limits `dataSync` services to 6 hours per 24 (as quoted in the library README) — [flutter_foreground_task README](https://github.com/Dev-hwang/flutter_foreground_task#readme)
- Play Console declaration for each FGS type: description, user impact if delayed/interrupted, and a video showing the user starting it; microphone use case includes "voice recording" — [Play: foreground service requirements](https://support.google.com/googleplay/android-developer/answer/13392821)
- New apps must target API 36 since 31 Aug 2026 (extension to 1 Nov 2026 existed) — [Target API](https://support.google.com/googleplay/android-developer/answer/11926878)
- Vendor app killing ranked worst: Huawei, Xiaomi, OnePlus, Samsung — [dontkillmyapp.com](https://dontkillmyapp.com/)
- Developer verification: from 30 Sep 2026 applies to installs from participating stores in Brazil, Indonesia, Singapore, Thailand; global in 2027 — [Android developer verification](https://developer.android.com/developer-verification)

### Inferences
- Test on a Samsung and a Xiaomi device; add an in-app battery-optimisation instruction.
- Start/stop-per-segment designs are dangerous on Android: if the recorder library stops its FGS between segments, it cannot restart it from the background.

### Gaps
- The Doze documentation page was not opened; how Doze treats a running mic FGS is UNVERIFIED.
- Android 15/16 app-targeting change pages for microphone FGS timeouts were not opened; the FGS types page lists no timeout for `microphone`.

## 3. Libraries

### Takeaway
Only `react-native-audio-api` rotates files natively. Capgo (Capacitor) and react-native-audio-api write crash-tolerant ADTS. expo-audio records in the background officially but has no Android call handling in its recorder and no segmentation.

### Cited Findings

Release table (npm / pub.dev registries, read 30 Dec 2026):
| Package | Latest | Date | Licence |
|---|---|---|---|
| [expo-audio](https://www.npmjs.com/package/expo-audio) | 58.0.12 | 2026-11-11 | MIT |
| [react-native-audio-api](https://www.npmjs.com/package/react-native-audio-api) | 1.0.3 | 2026-12-22 | MIT |
| [@siteed/audio-studio](https://www.npmjs.com/package/@siteed/audio-studio) (renamed from @siteed/expo-audio-studio, deprecated shim) | 4.0.1 | 2026-12-24 | MIT |
| [react-native-nitro-sound](https://www.npmjs.com/package/react-native-nitro-sound) (replaces deprecated react-native-audio-recorder-player) | 0.3.0 | 2026-12-26 | MIT |
| [record](https://pub.dev/packages/record) | 7.2.0 | 2026-11-11 | not checked (LICENSE file) |
| [flutter_foreground_task](https://pub.dev/packages/flutter_foreground_task) | 11.0.3 | 2026-09-07 | MIT (README badge) |
| [@capgo/capacitor-audio-recorder](https://www.npmjs.com/package/@capgo/capacitor-audio-recorder) | 9.0.2 (Cap 9); **8.4.1 for Cap 8** (2026-11-12) | 2026-12-18 | MPL-2.0 |
| [capacitor-voice-recorder](https://www.npmjs.com/package/capacitor-voice-recorder) | 7.0.6 | 2025-06-05 | MIT |
| [@capawesome-team/capacitor-android-foreground-service](https://www.npmjs.com/package/@capawesome-team/capacitor-android-foreground-service) | 9.0.0 (Cap 9); **8.1.0 for Cap 8** (2026-03-17) | 2026-12-14 | MIT |
| [@capgo/capacitor-uploader](https://www.npmjs.com/package/@capgo/capacitor-uploader) | 9.0.5 (Cap 9); **8.3.34 for Cap 8** | 2026-12-28 | MPL-2.0 |

Capacitor's current major is 9 (`@capacitor/core` latest 9.2.1; 8 line at 8.7.2) — [npm](https://www.npmjs.com/package/@capacitor/core)

**expo-audio**
- Background recording: supported. Config plugin `enableBackgroundRecording: true` (default false) adds the iOS `audio` mode and Android mic FGS + permissions; runtime `setAudioModeAsync({allowsRecording:true, allowsBackgroundRecording:true})`; non-dismissable notification with Stop; default output dir is cache (pass `directory:'document'`); no segmented output documented — [docs](https://docs.expo.dev/versions/latest/sdk/audio/)
- First added via [PR #41134](https://github.com/expo/expo/pull/41134) ([CHANGELOG](https://github.com/expo/expo/blob/main/packages/expo-audio/CHANGELOG.md)); the exact SDK version of that entry was not read.
- Source: Android recorder is `MediaRecorder`; service uses `FOREGROUND_SERVICE_TYPE_MICROPHONE`, returns `START_NOT_STICKY`, and stops itself when no recorder is registered; `AudioRecorder.kt` has no AudioFocus, telephony or silencing callback — [service](https://github.com/expo/expo/blob/main/packages/expo-audio/android/src/main/java/expo/modules/audio/service/AudioRecordingService.kt), [recorder](https://github.com/expo/expo/blob/main/packages/expo-audio/android/src/main/java/expo/modules/audio/AudioRecorder.kt)
- SDK 59 (unreleased on npm) changes iOS session handling: "When a recording loses the audio session ... the recorder stops and finishes the file" — [CHANGELOG](https://github.com/expo/expo/blob/main/packages/expo-audio/CHANGELOG.md)
- Open issue: Android recording service binding can time out although connected — [#52981](https://github.com/expo/expo/issues/52981) (title only)

**react-native-audio-api**
- `rotateIntervalBytes` splits output into `_001`, `_002`… ("a crash only loses the current segment"); practical ≥200 KB for M4A, ≥1 MB WAV; `concatAudioFiles` joins; `androidFlushIntervalMs` default 500 — [AudioRecorder docs](https://github.com/software-mansion/react-native-audio-api/blob/main/packages/audiodocs/docs/inputs/audio-recorder.mdx). Both options exist in published 1.0.3 — [types.ts](https://unpkg.com/react-native-audio-api@1.0.3/src/types.ts)
- "`Adts`, `OpusOgg` and `Flac` files stay playable if the app crashes mid-recording" — [encoding docs](https://github.com/software-mansion/react-native-audio-api/blob/main/packages/audiodocs/docs/utils/encoding.mdx)
- Android: built-in mic FGS via Expo plugin or manifest; `stopWithTask="true"` by default (swipe-away ends recording); "Starting a recording from the background is not possible"; iOS needs `audio` mode — same [docs](https://github.com/software-mansion/react-native-audio-api/blob/main/packages/audiodocs/docs/inputs/audio-recorder.mdx)
- Interruption events exposed through `AudioManager`; app decides pause/resume — [best practices](https://github.com/software-mansion/react-native-audio-api/blob/main/packages/audiodocs/docs/fundamentals/best-practices.mdx)
- Open issues (titles): [#1388](https://github.com/software-mansion/react-native-audio-api/issues/1388) Android recording interruptions without audio focus; [#1532](https://github.com/software-mansion/react-native-audio-api/issues/1532) iOS "ended" event never emitted if recorder stopped during interruption; [#1416](https://github.com/software-mansion/react-native-audio-api/issues/1416) Android reopens a disconnected input stream without limit (Samsung); [#1209](https://github.com/software-mansion/react-native-audio-api/issues/1209) iOS failed engine restart silently dropped; [#1238](https://github.com/software-mansion/react-native-audio-api/issues/1238) SIGABRT on AVAudioEngine start
- No per-segment "rotated" callback was found by grep of `src`.

**@siteed/audio-studio**
- README lists background recording and "auto pause/resume during phone calls" — [README](https://github.com/deeeed/audiolab/tree/main/packages/audio-studio)
- Source: Android manifest declares mic FGS; service returns `START_STICKY` but `onTaskRemoved` stops recording; TelephonyCallback pauses on calls (needs `READ_PHONE_STATE`, plugin option `enablePhoneStateHandling`); audio focus listener; wake lock; WAV header written at start and updated at stop. iOS observes interruptionNotification, `autoResumeAfterInterruption` defaults false, `keepAwake` controls background continuation. Notification title/text in the service's initial notification is a single space — [service](https://github.com/deeeed/audiolab/blob/main/packages/audio-studio/android/src/main/java/net/siteed/audiostudio/AudioRecordingService.kt), [manager](https://github.com/deeeed/audiolab/blob/main/packages/audio-studio/android/src/main/java/net/siteed/audiostudio/AudioRecorderManager.kt)
- No file rotation found (its `segmentDurationMs` is analysis segmentation).

**react-native-nitro-sound**: README mentions no background recording, foreground service or segmentation (only "background threads") — [README](https://github.com/hyochan/react-native-nitro-sound). Background support not confirmed.

**Flutter record + flutter_foreground_task**
- record: "Background recording is not supported by the plugin itself"; use flutter_foreground_task; iOS can use `audio` + `fetch` modes — [bg_recording.md](https://github.com/llfbandit/record/blob/master/doc/bg_recording.md)
- record has interruption pause/resume policy on iOS and audio-focus handling on Android (source: `TakePolicy.swift`, `AudioSessionManager.kt`) — [repo](https://github.com/llfbandit/record)
- flutter_foreground_task supports the `microphone` type; on iOS force-close destroys the task and periodic tasks get ~30 s per 15 min — [README](https://github.com/Dev-hwang/flutter_foreground_task#readme). Issues: [#354](https://github.com/Dev-hwang/flutter_foreground_task/issues/354), [#369](https://github.com/Dev-hwang/flutter_foreground_task/issues/369) (titles)

**@capgo/capacitor-audio-recorder**
- Background: on iOS enable the `audio` mode; on Android "Recording continues as long as the app process stays alive ... The plugin itself does not create the service for you" — [README](https://github.com/Cap-go/capacitor-audio-recorder#background-recording). Its manifest declares only `RECORD_AUDIO` — [manifest](https://github.com/Cap-go/capacitor-audio-recorder/blob/main/android/src/main/AndroidManifest.xml)
- `format: 'aac'` (ADTS, since 8.4.0): "A recording that ends badly stays readable up to its last frame"; `m4a` (default) is unreadable after crash/force-quit/empty battery — [README](https://github.com/Cap-go/capacitor-audio-recorder)
- iOS: handles interruptions, resumes in a new segment and joins ADTS segments byte-wise; `recordingInterruptionBegan/Ended` events. `recordingInterruptionEnded` is iOS only. No API for timed rotation — same README and [iOS sources](https://github.com/Cap-go/capacitor-audio-recorder/tree/main/ios/Sources)
- Android source is `MediaRecorder`; no AudioFocus or silencing callback found — [plugin](https://github.com/Cap-go/capacitor-audio-recorder/tree/main/android/src/main/java/app/capgo/audiorecorder)

**capacitor-voice-recorder**: README documents automatic interruption pause on iOS and Android, but no background setup — [README](https://github.com/tchvu3/capacitor-voice-recorder). Open issue [#48](https://github.com/tchvu3/capacitor-voice-recorder/issues/48) "Audio is not recorded if device is locked on Android 14" (2024).

**Capawesome foreground service**: supports `Microphone` type (value 128, since 6.2.0); app must declare the service with `android:foregroundServiceType` and permissions — [README](https://github.com/capawesome-team/capacitor-plugins/tree/main/packages/android-foreground-service)

### Inferences
Ranking for this need (48 h, team knows Capacitor):
1. Capacitor + Capgo recorder + Capawesome FGS. Gaps: Android call/silencing detection, FGS ordering (start FGS while visible, then recorder; stop in reverse), swipe-away behaviour.
2. Expo/RN + react-native-audio-api. Best capture features; new 1.x with several open audio-engine bugs; new framework for the team.
3. Expo + expo-audio. Simplest RN path; weakest Android interruption story; single file, default format not crash-safe unless ADTS is configured.
4. Expo/RN + audio-studio. Richest phone-call handling; WAV header only finalised at stop (PCM recoverable by rewriting the header; large files).
5. Flutter: two plugins to integrate plus a new language (Dart).
6. Bare React Native: same libraries as Expo, more native build work, no benefit here.
7. Native Swift + Kotlin: most control, two codebases, iOS needs macOS tooling; unrealistic in 48 h from Windows.

### Gaps
- Capawesome service behaviour on task removal, and whether the Capgo recorder survives a locked screen for an hour with that service: not proven by any source; must be tested.
- Repo pushed-date metadata and archive flags were not retrieved (API limit). Last commits seen in clones: expo 12-29, audiolab 12-30, record 12-23, capgo recorder 12-22, react-native-audio-api 12-28 (2026).
- Issue searches for "background" returned no open hits for audiolab, capgo recorder and nitro-sound; absence of hits is not proof of reliability.

## 4. Crash safety and background upload

### Takeaway
On Capacitor, record ADTS AAC (crash-tolerant without segmentation), upload after stop with a native background uploader, and chunk server-side for transcription.

### Cited Findings
- ADTS is a stream of self-contained frames; Capgo's joiner copies only whole frames, so a killed segment stays usable — [AdtsSegmentAppender.swift](https://github.com/Cap-go/capacitor-audio-recorder/blob/main/ios/Sources/CapacitorAudioRecorderPlugin/AdtsSegmentAppender.swift)
- Capgo uploader: background `URLSession` on iOS, upload service with notification on Android, "keep going when the app is closed", with retries — [README](https://github.com/Cap-go/capacitor-uploader)
- expo-file-system: iOS `sessionType:'background'` default; JS task is not restored after relaunch; Android background behaviour not documented — [docs](https://docs.expo.dev/versions/latest/sdk/filesystem/)
- Force-quit cancels iOS background transfers — [Apple](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/background(withidentifier:))

### Inferences
- Persist an upload manifest (file, status) on device; on every launch, scan for orphan recordings and re-queue. Server endpoint should be idempotent. Delete local audio only after the server confirms.
- Do not rotate by stop/start from JavaScript in the background: it leaves gaps and depends on WebView timers and on restarting capture while backgrounded.
- If live segmented upload is a hard requirement, that favours react-native-audio-api (rotation; poll the directory) or a small custom native plugin.
- On Android, uploading while a mic FGS runs is affected by the Android 16 job quota if the uploader uses WorkManager.

### Gaps
- Whether Capgo uploader uses WorkManager or its own service on Android, and its behaviour under Android 16, was not read in source.
- Loss window for Android `MediaRecorder` ADTS on kill (buffering) is not documented; measure it.

## 5. Build and release from Windows with no new cost

### Takeaway
Android builds locally on Windows; iOS builds on a hosted Mac (Codemagic or GitHub Actions) within free quota. It is zero new cost only if the Apple ($99/yr) and Play ($25 once) accounts already exist. "Production build at hour 48" should mean signed builds on TestFlight internal and Play internal testing, not public store listings.

### Cited Findings
- Codemagic: 250 free macOS M2 minutes per month, personal accounts only, not Teams — [pricing](https://docs.codemagic.io/billing/pricing/)
- GitHub Actions: allowance is now money, $12/month on Free; macOS 3/4-core $0.062/min; standard runners free on public repos; usage blocked once exhausted without a payment method — [billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- EAS Free: up to 15 Android + 15 iOS builds, low-priority queue (90+ min at peak), 45-min timeout — [pricing](https://expo.dev/pricing). EAS Submit works from Windows but needs a paid Apple account — [docs](https://docs.expo.dev/submit/ios/). SDK 58 images use Xcode 27.1 RC — [infrastructure](https://docs.expo.dev/build-reference/infrastructure/)
- App Store Connect uploads need Xcode 26+ / iOS 26 SDK (since 28 Apr 2026), deployment target ≥ iOS 13 — [upcoming requirements](https://developer.apple.com/news/upcoming-requirements/)
- Apple Developer Program $99/yr; needed for TestFlight and App Store — [programs](https://developer.apple.com/programs/). Free personal team: own-device install, 7-day expiry, 3 devices — [compare](https://developer.apple.com/support/compare-memberships/)
- Organisation enrolment needs legal entity, D-U-N-S, org-domain email and website; no approval time stated — [enrollment](https://developer.apple.com/support/enrollment/)
- TestFlight: up to 100 internal testers; up to 10,000 external; external builds may require review (first build of a group goes to App Review); builds last 90 days — [TestFlight overview](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview)
- App Review "typically" reviews at least 50% of submissions in under 24 h and 90% in under 48 h — [App Review](https://developer.apple.com/distribute/app-review/)
- Play: $25 one-time — [help](https://support.google.com/googleplay/android-developer/answer/6112435)
- Personal accounts created after 13 Nov 2023 need a closed test with ≥12 testers opted in for 14 continuous days; production-access review "usually takes seven days or less" — [testing requirement](https://support.google.com/googleplay/android-developer/answer/14151465)
- Organisation accounts need a D-U-N-S number — [account types](https://support.google.com/googleplay/android-developer/answer/13634885). The testing-requirement page is scoped to personal accounts and does not mention organisations.

### Inferences
- Organisation accounts are not subject to the 12-tester rule (inferred from the scope wording; no page opened says "exempt").
- $12 / $0.062 ≈ 193 macOS minutes per month on private repos; Codemagic's 250 M2 minutes is the larger free pool. A team that shipped a Capacitor iOS app already has some iOS signing/build route; reuse it.
- Route: Windows: `vite build` → `npx cap sync` → Android Studio/Gradle signed AAB + APK. iOS: commit the `ios/` project, hosted Mac runs sync/pods-or-SPM/archive, signs with an App Store Connect API key, uploads to TestFlight. Do the first iOS pipeline run in hours 0–4.
- Simulator builds cannot validate background recording and do not help on Windows; a physical iPhone is mandatory.
- Hour-48 definition: (a) signed AAB on Play internal testing plus a release APK, (b) signed IPA processed in App Store Connect and installable by internal testers, (c) store submissions optionally filed, approval not promised.

### Gaps
- TestFlight external (beta) review time: no Apple figure found. UNVERIFIED.
- Play review times for internal testing / first release and Play internal-testing rules: page not opened. UNVERIFIED.
- Whether the Play FGS declaration is demanded before an internal-testing upload: UNVERIFIED.
- Which accounts the team already holds (Apple, Play; personal vs organisation; creation date): must be asked.
- Apple and Play organisation verification durations: not stated on pages opened.

## 6. App review: consent, indicators, deletion, privacy, third-party AI

### Takeaway
Ship explicit consent, a visible recording indicator, in-app account deletion plus a web deletion link, privacy policy, Audio Data label, and a named third-party-AI consent screen.

### Cited Findings
- 2.5.14: "Apps must request explicit user consent and provide a clear visual and/or audible indication when recording" — [Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- 2.5.4: background services only for intended purposes (VoIP, audio playback, location, task completion, local notifications, etc.) — same
- 2.1: final build, demo account, back end live — same
- 5.1.1(i)/(ii): privacy policy in metadata and in app, retention/deletion explained, consent and withdrawal; 5.1.1(v): account creation requires in-app account deletion; 5.1.2(i): "clearly disclose where personal data will be shared with third parties, including with third-party AI, and obtain explicit permission before doing so" — same
- Privacy labels: "Audio Data" = voice or sound recordings; on-device-only processing is not "collected"; third-party SDK/partner collection must be declared — [App privacy details](https://developer.apple.com/app-store/app-privacy-details/)
- Play: in-app deletion path **and** a web link for deletion requests; Data safety deletion answers — [Play account deletion](https://support.google.com/googleplay/android-developer/answer/13327111)

### Inferences
- The guideline text covers the user's consent; recording other participants is also a legal matter (jurisdiction-dependent, not researched). Add a "I have informed participants" step.
- Describe the background mode in review notes as user-initiated meeting recording; 2.5.4's example list does not name recording, so reviewers may ask.

### Gaps
- Play User Data / prominent-disclosure and AI-content policies not opened.
- The guidelines page showed no last-updated date; its last ~14k characters were not read.

## 7. Carry-over vs plugin risk: decision rule

### Takeaway
Stay on Capacitor if a physical-device spike passes by hour 4; otherwise switch to Expo + react-native-audio-api while the UI is still small.

### Cited Findings
- Capacitor 8-compatible versions exist for recorder (8.4.1), FGS (8.1.0) and uploader (8.3.34) — npm links in section 3.
- The recorder plugin leaves the Android FGS to the app — [README](https://github.com/Cap-go/capacitor-audio-recorder#background-recording)

### Inferences
Carries over if staying: React/Vite UI, auth, API client, Capacitor config, signing and release pipeline, store listings know-how. Carries over if moving to Expo: TypeScript business logic, API client, types; not DOM/CSS UI or Capacitor plugins. No percentage is claimed: the existing code was not inspected.

Do NOT upgrade to Capacitor 9 during the 48 h; pin `@8` plugin lines.

Spike (hours 0–4), one iPhone + one Samsung (ideally also a Xiaomi), release builds. Pass all:
1. 45–60 min locked-screen recording; file duration within 1% of wall clock, no silent stretches.
2. Incoming call mid-recording (answered and declined): iOS resumes or shows paused; Android shows paused/silenced and recovers.
3. Siri/another recorder/alarm: same expectation.
4. Force-kill at minute 5: ADTS file plays, ≤ 10 s lost (team-chosen threshold).
5. Swipe-away on Android: behaviour is known and file is intact.
6. Upload completes after backgrounding with network toggled.

Rule:
- All pass → stay.
- Only Android items 2–3 fail → stay; write a small Kotlin plugin (≤ 4 h budget) registering `AudioRecordingCallback` / audio focus, emitting events.
- Item 1 or 4 fails on either OS and is not fixed by hour 8 → switch to Expo + react-native-audio-api and re-run the same spike.
- Live segmented upload/transcription declared mandatory → start with react-native-audio-api (or budget a custom native recorder).

### Gaps
- No field reliability data (long-duration tests) was found for any of these libraries.
- The team's existing app code and accounts were not inspected.
