# EJARI cards, location and technician notifications

## Property sharing

The share action opens a 1080 × 1080 JPEG preview with a cropped property image, title, transaction type, area, price, available room details and EJARI credit. Phone numbers and precise coordinates are excluded from the generated fields. Text supplied by the advertiser may still contain personal information. File sharing uses Web Share when supported, with save and link actions available. A drawn house replaces missing images or hosts that block canvas access. Public media hosts must allow cross-origin image reads.

## Job cards

Employers choose gold, sea or plum and can add a cropped 1200 × 675 JPEG. The image is public. Existing jobs and new gold cards without photos use the existing API. The server change in server/job-cards/jobs_add_card.sql is independent of historical migrations. It calls jobs_add so validation and posting limits still apply. Custom designs need this RPC installed in the target environment. It accepts only the current user's job image paths at the configured Supabase or R2 media host. The SQL was tested on an in-memory PostgreSQL database only. No production migration was applied.

## Location

Current-location requests collect fresh readings for up to 16 seconds and keep the best accuracy. The app asks for confirmation above 100 metres of uncertainty on forms. Manually moved pins take priority over pending requests. A permission denial is reported separately. Browser permission and device accuracy still apply. Location is requested only on demand. Existing active-job tracking remains separate.

## Technician app

The technician PWA requests its own service worker registration scoped to tech/ so the customer app cannot overwrite its notification subscription. Open the technician PWA after an update and allow notifications. A five-note chime and vibration pattern play while active when supported. Closed-app notifications use Web Push and OS notification settings. The web platform cannot force a custom ringtone or reliably separate vibration from sound on every device. Silent mode, force-stop and notification permissions are controlled by the OS. Real-device delivery was not tested. iOS web push requires a supported installed Home Screen web app.

## Video

The browser loads a local copy of Mediabunny on demand. WebCodecs conversion uses source timestamps and retains supported AAC audio without re-encoding. The original MediaRecorder path remains for incompatible browsers and inputs. The local package and MPL source notice are in tools/vendor. No media is sent to a third-party converter.

## Checks

The local browser checks for cards and simulated GPS passed 12/12. The job RPC tests passed 8/8 using PGlite and mock auth. Service worker tests passed 8/8 using simulated pushes with no open client. These are targeted checks. The complete legacy suite and real devices were not retested for this change.

Chromium video suite passed 16/16 including landscape, portrait, audio, duration, interruption and resume. Both eight-second 1080p fixtures compressed from about 9.1 MB to 1.6 MB and kept eight-second durations.
