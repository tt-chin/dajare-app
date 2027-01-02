# Audio assets

Official music extracted unchanged from the supplied `dajare_app_audio.zip`:

- `background.mp3`: loop on ordinary screens
- `judging.mp3`: loop only while waiting for the actual judgment response

Sound effect:

- `result.m4a`: 1.5 seconds, played once when a result appears, whatever the score.
  Original sound synthesized for this app by a script written by Claude
  (2027-01-02); it contains no recordings or third-party samples.

These names are mapped in `lib/services/judging_sound.dart`. Missing files are
silently skipped. Music restarts from the beginning when resumed. Only one piece of
music plays at a time. A result stops the judging music, plays the effect on top of
the background music, and the background music continues after leaving the result.
New files must also be registered in pubspec.yaml.
Rebuild the app after adding assets. No network audio is used.
Sound defaults to OFF and can be enabled in Settings. Test on Android and iOS,
including mute, backgrounding, returning, and leaving the judging/result screen.
ZIPs and this README are not registered as Flutter assets.
