# Inkseal

**Your signature, verified.** Inkseal is an offline Android signature verification app built with Flutter. Enroll a person with three signatures, then check any new signature against that profile — entirely on the phone, with no server, account, or network access.

The model and every preprocessing step are a faithful port of the Python training pipeline in [`model/signature_verification_model.ipynb`](model/signature_verification_model.ipynb), so desktop training results and on-device results agree.

## Features

- **Fully offline:** the TensorFlow Lite encoder (`app/assets/model/signature_encoder.tflite`, ~6.5 MB) is bundled in the app; nothing is uploaded.
- **Three-signature enrollment:** each capture is cropped to a fixed 2:1 frame, preprocessed to a clean 160×320 ink image, and turned into a 128-dimensional embedding. The app shows a consistency score for all three and asks to retake the odd one out if it is too different.
- **Instant verification:** a fourth signature is compared with the mean distance to the three enrolled embeddings and displayed as a similarity percentage with a clear match / no-match verdict (85% or higher counts as a match).
- **Local profiles:** names, timestamps, and the 3×128 embedding values are stored in a single `people.json` file in the app's documents directory. Raw signature images are never stored.
- **Light & dark themes**, custom Playfair Display wordmark, animated score rings, and a step-by-step flow.

## Screenshots

Screenshots are captured manually on a device and live in `docs/screenshots/`. Drop the PNGs there and uncomment the image lines below to display them:

| Screen | File |
| --- | --- |
| Home / empty state | `docs/screenshots/home.png` |
| New profile (enrollment) | `docs/screenshots/enroll.png` |
| Enrollment comparison | `docs/screenshots/comparison.png` |
| Verification verdict | `docs/screenshots/verify.png` |

<!--
<p align="center">
  <img src="docs/screenshots/home.png" width="240" alt="Home">
  <img src="docs/screenshots/enroll.png" width="240" alt="Enrollment">
  <img src="docs/screenshots/verify.png" width="240" alt="Verification">
</p>
-->

## How it works

1. **Capture & standardize** (`app/lib/signature_slot.dart`): camera or gallery → locked 2:1 crop (`image_cropper`) → 1024×512 PNG (`standardizeCapture`).
2. **Preprocess** (`app/lib/preprocess.dart`, runs on a background isolate via `Isolate.run`): resize to a 1024-long side, estimate and remove the paper background (morphological closing + median blur), erase straight border/frame lines, measure ink strength from the 99.9th percentile of inner contrast, filter connected components by area and strong-ink count, crop to the signature, center on a 1:2 canvas, resize to 160×320, and normalize brightness. Statuses: `ok`, `no_signature`, `too_small`, `unclear`, `unreadable`, `error`.
3. **Embed** (`app/lib/model.dart`): MobileNetV3-Large encoder exported to TFLite maps the 160×320 grayscale image to a 128-float embedding.
4. **Decide** (`app/lib/model.dart` + `app/assets/model/config.json`): Euclidean distance → similarity `100 / (1 + exp((d - threshold) / scale))`.
   - Verification: mean distance to the 3 enrolled embeddings, `threshold = 0.8804`, `scale = 0.0946`, match at `>= 85%`.
   - Enrollment check: mean distance from each image to the other two, `pair_threshold = 1.1161`, `pair_scale = 0.2017`; the lowest-scoring image is flagged and must be retaken if below 50%.
5. **Store** (`app/lib/storage.dart`): atomic write (`.tmp` + rename) of `people.json` in the application documents directory.

The training notebook uses public CEDAR, BHSig260, and ASVAR datasets (English, Bengali, Hindi, Arabic), including skilled forgeries. Decision thresholds were calibrated on validation writers.

## Code by language

Every snippet below uses an explicit language tag for syntax highlighting on GitHub — Python and Dart for the model, JSON and YAML for configuration, Kotlin for Android, plus Bash and PowerShell for commands.

**Python** — the encoder in `model/signature_verification_model.ipynb` (MobileNetV3-Large → L2-normalized 128-d embedding):

```python
def build_encoder():
    """Signature image (160 x 320 x 1, values 0..255) -> embedding (128 numbers, length 1)."""
    backbone = keras.applications.MobileNetV3Large(
        input_shape=(IMG_H, IMG_W, 3), include_top=False, weights="imagenet", include_preprocessing=True)
    image = keras.Input((IMG_H, IMG_W, 1), name="signature")
    x = layers.Concatenate(name="gray_to_rgb")([image, image, image])
    x = backbone(x, training=False)
    x = layers.Concatenate(name="pool")([layers.GlobalAveragePooling2D()(x), layers.GlobalMaxPooling2D()(x)])
    x = layers.Dropout(0.2)(x)
    x = layers.Dense(EMB_DIM, name="projection")(x)
    embedding = layers.UnitNormalization(name="embedding")(x)
    return keras.Model(image, embedding, name="signature_encoder"), backbone
```

**Dart** — the matching decision math in `app/lib/model.dart`:

```dart
double distance(Embedding a, Embedding b) {
  var sum = 0.0;
  for (var i = 0; i < a.length; i++) {
    sum += (a[i] - b[i]) * (a[i] - b[i]);
  }
  return math.sqrt(sum);
}

double toPercent(double distance, double threshold, double scale) =>
    100 / (1 + math.exp((distance - threshold) / scale));
```

**JSON** — exported thresholds in `app/assets/model/config.json` (excerpt):

```json
{
  "model_input": { "shape": [1, 160, 320, 1], "dtype": "float32" },
  "model_output": { "shape": [1, 128] },
  "verification": {
    "threshold": 0.8803556561470032,
    "scale": 0.09455686084119701
  }
}
```

**YAML** — native dependencies in `app/pubspec.yaml` (excerpt):

```yaml
dependencies:
  flutter:
    sdk: flutter
  tflite_flutter: ^0.12.1
  opencv_dart: ^2.3.3
  image_picker: ^1.2.4
  image_cropper: ^14.0.0
  path_provider: ^2.1.6
```

**Kotlin** — Android entry point in `app/android/app/src/main/kotlin/com/signatureverify/signature_app/MainActivity.kt`:

```kotlin
package com.signatureverify.signature_app

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
```

**Bash** and **PowerShell** command blocks appear in the setup and build sections below.

## Requirements

- Flutter **3.50.1** / Dart **3.14.0** (SDK constraint `^3.14.0`)
- Android SDK + JDK 17 (Gradle 8 / AGP via Flutter's Gradle plugin)
- An Android device or emulator (TFLite + OpenCV native libraries are Android-only here)
- Optional for rebuilding the launcher icon: Python with Pillow (`python tool/make_icon.py` from `app/`)

## Getting started

```bash
cd app
flutter pub get
flutter run
```

To verify the code and the preprocessing/rules parity with the notebook:

```bash
cd app
flutter analyze
flutter test
```

`test/preprocess_test.dart` compares the Dart output pixel-by-pixel with the notebook's `*_processed.png` fixtures for the `arabic_006` and `cedar_018` cases; `test/rules_test.dart` checks enrollment scores, similarity percentages, and match decisions against `expected.json`.

## Building a release APK

From the `app` folder:

```powershell
.\build_apk.ps1
```

It defaults to `C:\src\flutter\bin\flutter.bat`, Android Studio's bundled JBR, and `%LOCALAPPDATA%\Android\Sdk`; override `FLUTTER_BIN`, `JAVA_HOME`, or `ANDROID_HOME` if your tools are elsewhere. Output: `app/build/app/outputs/flutter-apk/app-release.apk` (arm64).

> Release builds currently use the debug signing config (`app/android/app/build.gradle.kts`). Configure your own keystore before distributing the APK.

## Usage

1. Open Inkseal and tap **New profile**.
2. Enter a full name and add **three photos** of the person's usual signature on plain white paper (camera or gallery; adjust the 2:1 crop if needed).
3. Review the **Comparison** card. If one signature is flagged **Retake**, replace it; otherwise tap **Save profile**.
4. Tap a profile on the home screen and add one more signature to see the **similarity** ring and the match verdict.

Tips for best results: plain white paper, even lighting, a dark pen, and a close, focused photo filling the 2:1 crop frame. Ruled lines and stray marks can be picked up as ink.

## Project layout

```text
.
├── README.md
├── model/
│   └── signature_verification_model.ipynb   # datasets, preprocessing, training, rules, TFLite export
└── app/
    ├── assets/
    │   ├── fonts/                            # Playfair Display (SIL OFL)
    │   └── model/                            # signature_encoder.tflite + config.json
    ├── lib/
    │   ├── main.dart                         # app entry, theme, model loading
    │   ├── home_screen.dart                  # profile list, create/delete
    │   ├── enroll_screen.dart                # 3-signature enrollment + comparison card
    │   ├── verify_screen.dart                # 4th-signature verification + verdict
    │   ├── signature_slot.dart               # capture, crop, standardization, status display
    │   ├── preprocess.dart                   # Python-parity image preprocessing
    │   ├── model.dart                        # TFLite encoder + decision rules
    │   ├── storage.dart                      # people.json persistence
    │   └── ui.dart                           # theme, palette, shared widgets
    ├── android/                              # Android project, manifest, launcher icons
    ├── test/                                 # preprocessing & rules parity tests + fixtures
    ├── tool/                                 # launcher icon generator & 1024px source
    ├── build_apk.ps1                         # release APK build helper (Windows)
    └── pubspec.yaml
```

## Privacy & limitations

- No internet permission, analytics, or backend: all processing and storage stay on the device. Deleting a profile removes its embeddings from `people.json`.
- Trained on public scans and phone photos; accuracy on your own device and users should be validated with consented real-world signatures. Skilled forgeries are substantially harder than casual imitations.
- Designed as a course project / prototype — not validated for banking, legal, or identity-verification decisions.

## License

Playfair Display is bundled under the SIL Open Font License (`app/assets/fonts/PlayfairDisplay-OFL.txt`).
