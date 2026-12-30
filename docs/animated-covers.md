# Animated Covers for iOS 26

Open an album’s header menu and choose **Add animated cover**. Select Photos or Files. Choose an animated GIF or WebP, MP4 or MOV up to 100 MB and 15 seconds. The encoder accepts shorter loops, samples at 30 fps, limits the longest side to 1080 pixels, and writes silent H.264 with a JPEG from frame zero. A successful replacement gets a new ID. Cancelling before the save keeps the previous assignment.

Under **Mod Settings → Animated Covers**, control the whole feature, Spotify animation and Lock Screen animation separately. These switches default on and affect assigned albums only. The management page offers previews, replacement, removal and a per-album switch. If the matching album was playing during import the library can show its title and playing artist. Otherwise it displays the URI. Clearing the cache drops in-memory thumbnails. Storage usage sums assigned videos and JPEGs, excluding SQLite overhead and system derivatives. Removing all assignments requires confirmation.

Custom Lock Screen artwork can play independently of Vitrine’s catalog motion switch. Explicit lyrics modes take priority. LockScreenMotion chooses a supported 1:1 or 3:4 key and crops when needed. iOS decides whether to animate. Test Low Power Mode, Reduce Motion and thermal restrictions separately. A missing mapping leaves Vitrine’s existing behavior in place.

## Persistence

Application Support/AnimatedCovers holds library.sqlite and UUID.mp4 and UUID.jpg pairs. Paths are derived from canonical UUIDs. SGCoverSchema.h contains the schema and mutation statements. The serial store initializes version 0 to 1 in a transaction and rejects unknown versions. The album URI is the primary key. Asset ID, original format, duration, aspect, enabled state and optional display metadata form the row. Both files are produced before a single replacement statement. Reload skips missing or empty pairs and removes unreferenced media after a successful read. Reopening the same app container preserves assignments. Deleting the app can delete them.

## Milestones and evidence

| Stage | Result |
| --- | --- |
| 0 | Repository paths and evidence recorded in [the architecture note](animated-covers-architecture.md). |
| 1 | Photos and Files staging, ImageIO and AVFoundation processing, progress and cancellation implemented. Mac media harness pending. |
| 2 | Real SQLite and C validator tests passed for creation, persistence, invalid IDs, replacement, failed writes, toggling and stale removal. Objective-C orchestration still needs Apple testing. |
| 3 | Header menu integration uses AlbumQueue and SGMenuFooterPlace. Check both menu renderers on device. |
| 4 | Native and redesigned artwork bindings, muted looping and playback state updates added. Verify compact views, full-width artwork, Canvas, swiping, seeking and app transitions. |
| 5 | Native MediaPlayer publisher extended. Mac harness now exercises local assignments, changes and removal. Actual Lock Screen behavior unverified. |
| 6 | Settings, library and 13 language tables added. Localization checks passed. Translations need speaker review. |
| 7 | Linux make check passed with a process reaper. The initial run left an orphan in the existing merge-gate timeout test. Empty awk blocks in check-traps.sh now have whitespace so GNU find runs the whole check. Apple SDK compilation, hardware testing and unsigned IPA pending. |

## Build and verification

Base commit e42043019394f83d55cdab5f5483f8f188af7f4b. With a patch, run `git apply --check animated-covers.patch` followed by `git apply animated-covers.patch` there. The source ZIP already includes the changes.

1. Run `make check`. The focused portable test is `python3 scripts/tests/animated-covers.py`.
2. On Apple Silicon with Xcode 26 and Theos, run `scripts/check-harnesses.sh animated-covers lock-motion player tabbar` and `make check-harnesses`. The four synthetic fixtures use FFmpeg testsrc2 at 96 × 64, 10 fps for one second with audio disabled.
3. For a remote build use a repository branch containing these changes. Under Actions choose **Build IPA from your own Spotify IPA**. Set required **ipa_url** to a direct link to your own authorized decrypted IPA. Keep **upload_method** at **artifacts** for GitHub only. Pixie, Clover, shader pack, Eevee icons and Safari links remain optional. The workflow was unchanged and was not dispatched. For local macOS builds follow the repository README and run `make IPA="/path/to/Spotify.ipa"`. Keep IPAs and signing materials outside Git.
4. On iOS 26 try Spotify 9.2.10 and 9.1.90 in both looks. Import each format through both pickers. Cancel during selection and encoding, try oversized, truncated and static media, then confirm the old assignment survives. Check two tracks on one album, a different edition, local tracks, rapid skips and returning from the background. Restart, toggle settings, remove files in a test container, reopen, replace and remove. Compare system title, artist, duration and progress before and after each action.

## Open issues

No device tree or IPA was available. Native compact playback only attaches to a matching 36–48 point CoverArtTiltView. Record the SPTNowPlayingBar subtree with the artwork class, bounds and ancestry during transitions if absent. For missing menus record the header button identifier, page album URI and presented table footer. For incorrect playback capture sanitized album_uri values and the visible cover cell hierarchy. Avoid guessing selectors.

The store checks file presence and size at load and foreground. It does not fully decode stored assets to detect later corruption, deduplicate identical imports across albums or purge partial pairs still referenced by damaged rows. Cache clearing does not evict the shared motion crop cache. The settings and player paths need device profiling and accessibility checks. The portable suite does not exercise UIKit, media codecs, Photos permissions, audio session interactions, preference persistence or MediaPlayer.
