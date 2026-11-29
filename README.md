# angle_craft

A new Flutter project.

## Grid Alignment Guidance

The camera shows a short alignment hint for the selected composition grid:
rule of thirds, golden ratio, golden triangle, or diagonals. On Android,
optionally enable AI grid guidance to detect a person and suggest how to move
their focal point toward a useful grid point or line. This uses the existing
on-device pose detector, processes at most 10 camera frames per second, and
does not identify non-human subjects or judge the overall composition. It is
disabled by default, does not upload or separately save analysis frames, pauses
during photo capture, and is hidden when the grid is turned off.

## AI Pose Assist

On Android, choose a built-in **standing** or **hand-on-hip** pose, then tap
the focus icon to enable on-device pose guidance. A yellow skeleton means the
pose is still being adjusted; green means the main joint checks have matched
for several processed frames. Built-in styles check general joint rules; they
do not compare against an exact reference photograph. For an imported image or
custom pose, the app checks the detected joint layout while allowing the
person to be repositioned and resized in the frame. The score is a geometric
heuristic, not a probability or a guarantee of an identical pose. Imported
references need visible shoulders, hips, and enough other body joints; images
that do not meet that requirement remain available for manual ghost-overlay
alignment. Pose detection identifies body landmarks and cannot tell whether a
person is physically present or displayed on another screen. Other built-in
catalog styles are currently manual guides only.

When AI Pose Assist is active, correction arrows show the direction and
relative amount to adjust detected joints; the two highest-priority corrections
are listed beside a 0–100 match score. Choose Easy (75), Medium (85), or Hard
(92) in Settings. After three matching frames, the skeleton turns green, a
brief success cue and haptic feedback are shown, and the camera is ready to
capture. The custom-pose editor can optionally save a recommended camera tilt.

Camera frames and reference photos are processed locally with Google ML Kit.
The Android camera stream uses NV21, the format required by the ML Kit plugin.
Pose guidance is optional and processes at most 10 camera frames per second;
frames are skipped while the detector is busy to avoid building up latency.
The level indicator samples motion sensors at 20 Hz to reduce unnecessary
sensor and UI work while keeping the guide responsive.
This feature is currently Android-only; the existing camera and manual overlay
continue to work on other platforms.

The level guide can be tapped to expand or collapse and long-pressed to choose
compact, automatic, expanded, or hidden display modes. It compares against
level (0°) by default; lock the current roll or load a saved angle to guide an
intentional tilt. Saved Angle Vault entries retain the camera roll as a target.

## Gợi ý chụp ngẫu hứng

On Android, tap the person-search icon to enable spontaneous pose guidance
without choosing a built-in pose, uploaded reference, or custom pose. The
camera observes the visible person locally and gives one specific adjustment
at a time, such as moving a hand toward the hip. A small arrow marks the joint
and direction to move, while a compact on-screen hint keeps the preview clear.
It does not match an exact target pose, calculate an appearance score, or imply
that one pose is correct.

This mode processes camera frames at 2 Hz only while enabled. It relies on the
same on-device ML Kit stream and skips work while the detector is busy or a
photo is being captured. Existing pose matching, grid guidance, backlight
warning, and manual overlay behavior remain separate.

## Backlight Warning

The optional Backlight Warning can be enabled in Settings on Android. It uses
on-device pose landmarks when available, or a center-frame fallback, and camera
luminance to compare the subject area with the frame edges; it does not save or
upload analysis frames. Choose a sensitivity level. The camera toolbar shows
whether brightness monitoring is active. A brief, non-blocking chip offers a
one-tap EV increase and can disable only this warning. The warning is off by
default and requires camera-frame analysis. HDR switching is not offered
because the current camera API integration does not expose a portable HDR
control.

## Angle Vault

After taking a photo, choose **LƯU GÓC** in the confirmation message to save
the captured reference image and the current grid, overlay, opacity, and
overlay-position settings, plus camera roll, to the on-device Angle Vault. Saved entries are
available offline; open the bookmark icon on the camera to preview them, mark
favorites, delete entries, or load a saved configuration back into the camera.
Images are copied to the app's documents directory and settings are stored in
Hive. Nothing is uploaded.

## Capture & Local Media Gallery

The shutter temporarily hides the camera controls, level indicator, grid, and
pose overlays before capturing a clean camera frame. Captures are saved to the
app's local photo collection and exported to the device photo library. Open the
photo-library icon on the camera to browse images, pinch to zoom, share, or
delete the app's local copy of a capture. A copy already exported to the
device's photo library is not removed by deleting it from AngleCraft.

## Custom Pose Guide & Camera Zoom

Open the pose catalog and tap **+** to create a lightweight custom pose. Choose
a context suggestion, drag joints on the vector silhouette, name the pose, and
save it locally. Only normalized joint coordinates and text are stored; no
reference photo is needed. Custom poses can be overlaid and compared with the
live pose guide on Android. Context tips are user-selected guidance, not automatic
recognition of objects such as railings. Pinch the live camera preview to zoom;
the compact zoom button shows the current magnification and opens a slider for
precise adjustment. When a guide is selected, pinching adjusts the guide by
default; use the labeled mode button to switch pinch gestures to camera zoom.
The guide-size slider provides an alternative to pinching. In the photo viewer,
pinch to zoom and pan; photo paging is paused while zoomed, and the zoom-reset
button restores paging. Tap the preview to set focus; double-tap to show or hide
the exposure control. When
supported by the camera, its vertical EV slider lets you brighten or darken the
live view and reset exposure to 0. Available EV values depend on the camera
hardware.

The photo viewer also provides lightweight tone and lighting previews using
Flutter's built-in color filters; previews do not modify the original or
shared image.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
