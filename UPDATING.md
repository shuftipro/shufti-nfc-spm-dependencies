# Updating the ML Kit xcframeworks

This guide explains how the ML Kit xcframeworks in `Frameworks/` are made, and how to update them to a new
ML Kit version.

## Background: why this repo has its own ML Kit files

Google publishes ML Kit **only on CocoaPods**. There is no official Swift Package. So this repo takes the ML Kit
pod files and repackages them as `.xcframework` folders that SPM can use.

`scripts/build-xcframeworks.sh` does this automatically. Do not edit `Frameworks/` or `Resources/` by hand.

### What the script does

| Output | Made from | How |
|---|---|---|
| `Frameworks/MLKitTextRecognition.xcframework` | `MLKitTextRecognition` pod | Splits the pod's binary into a **device** slice (`arm64`) and a **simulator** slice (`x86_64`) and wraps them as an xcframework |
| `Frameworks/MLKitTextRecognitionCommon.xcframework` | `MLKitTextRecognitionCommon` pod | Same |
| `Frameworks/MLKitVision.xcframework` | `MLKitVision` pod | Same |
| `Frameworks/MLKitCommon.xcframework` | `MLKitCommon` pod | Same |
| `Frameworks/MLImage.xcframework` | `MLImage` pod | Same |
| `Frameworks/GoogleToolboxForMac.xcframework` | `GoogleToolboxForMac` pod (source code) | Compiles `GTMLogger.m` and `GTMNSData+zlib.m`. It has no official SPM package |
| `Resources/LatinOCRResources.bundle` | `MLKitTextRecognition` pod's `Resources/LatinOCRResources` | Copies the OCR model files and adds an `Info.plist` |
| `Frameworks/OpenSSL.xcframework` | [krzyzanowskim/OpenSSL](https://github.com/krzyzanowskim/OpenSSL) tag `1.1.2301` | Downloads only the iOS slices, drops the broken signature, strips bitcode |
| `Licenses/` | The pods' `NOTICES` / `LICENSE`, OpenSSL and Lottie licenses | Copies them |

Things the script handles for you:

- **Where the files come from.** It reads the ML Kit pods from the CocoaPods cache:
  `~/Library/Caches/CocoaPods/Pods/Release`. OpenSSL and the Lottie license are downloaded from GitHub.
- **Signatures.** OpenSSL is shipped unsigned. Its original signature covers platforms we remove
  (macOS, tvOS, visionOS), so keeping it would make Xcode report "cannot be validated and may have been
  compromised". The app's own signing signs it when it is embedded.
  Lottie is **not** built by the script: `Package.swift` depends on `airbnb/lottie-spm`, whose xcframework
  keeps Airbnb's signature. App Store Connect rejects Lottie without it (ITMS-91065: Missing signature), so
  never trim or re-sign Lottie.
- **Bitcode.** The script strips bitcode from OpenSSL and fails if any remains, because App Store
  Connect rejects apps containing bitcode (ITMS-90482).
- **Missing platform information.** Some ML Kit binaries are missing the platform information that
  `xcodebuild -create-xcframework` needs, so the script writes each xcframework's `Info.plist` itself.
- **Single-object slices.** Some ML Kit slices are a single object file instead of a library; the script wraps
  those with `libtool`.
- **No Apple Silicon simulator.** ML Kit ships no `arm64` simulator code, so the simulator slice is `x86_64`
  (Intel) only. That is a Google limitation, not a script problem.

The Google libraries (GoogleUtilities, GoogleDataTransport, GTMSessionFetcher, Promises, nanopb) are **not**
files in this repo. They are links to the official packages in `Package.swift`.

## How to update ML Kit to a new version

Example: updating from ML Kit `7.0.0` to `8.0.0`.

### Step 1 — Download the new pods into the cache

CocoaPods trunk is read-only, but **downloading** existing pods still works.

In Xcode, create a throwaway iOS app project named `Dummy` in a new folder, for example `~/mlkit-update`
(outside any real project). CocoaPods needs a project to install into.

Create a `Podfile` next to `Dummy.xcodeproj`:

```ruby
platform :ios, '15.5'
target 'Dummy' do
  use_frameworks!
  pod 'GoogleMLKit/TextRecognition', '8.0.0'   # the new version
end
```

Then run:

```bash
cd ~/mlkit-update
pod install
```

You only need the download. The `Dummy` project itself is never used.

Check that the pods are now in the cache:

```bash
ls ~/Library/Caches/CocoaPods/Pods/Release/ | grep -E "MLKit|MLImage|GoogleToolboxForMac"
```

### Step 2 — Write down the new versions

Open `~/mlkit-update/Podfile.lock` and note the version of each pod under `PODS:`:

| Pod | Current version | New version |
|---|---|---|
| MLKitTextRecognition | 5.0.0 | |
| MLKitTextRecognitionCommon | 4.0.0 | |
| MLKitVision | 8.0.0 | |
| MLKitCommon | 12.0.0 | |
| MLImage | 1.0.0-beta6 | |
| GoogleToolboxForMac | 4.2.1 | |
| GoogleUtilities | 8.1.2 | |
| GoogleDataTransport | 10.1.1 | |
| GTMSessionFetcher | 3.5.0 | |
| PromisesObjC | 2.4.1 | |
| nanopb | 3.30910.0 | |

### Step 3 — Put the new versions in the script

Open `scripts/build-xcframeworks.sh` and change these two places to the new versions from Step 2:

```bash
MLKIT_PODS=(
    "MLKitTextRecognition:5.0.0"
    "MLKitTextRecognitionCommon:4.0.0"
    "MLKitVision:8.0.0"
    "MLKitCommon:12.0.0"
    "MLImage:1.0.0-beta6"
)
GTM_VERSION="4.2.1"
```

Also change the `5.0.0` in this line, which looks up the OCR models:

```bash
recognition="$(pod_dir MLKitTextRecognition 5.0.0)"
```

### Step 4 — Check what the new ML Kit needs

Google sometimes adds system frameworks or changes the model bundle. Check the podspecs of the new versions:

```bash
cd ~/Library/Caches/CocoaPods/Pods/Specs/Release
cat MLKitCommon/*.podspec.json MLKitTextRecognition/*.podspec.json \
    MLKitTextRecognitionCommon/*.podspec.json MLKitVision/*.podspec.json MLImage/*.podspec.json \
  | grep -A12 -E '"frameworks"|"libraries"|"resource_bundles"'
```

There may be more than one version of each pod in the cache; only read the ones you are updating to.

- **`frameworks` / `libraries`:** compare with `linkerSettings` in `Package.swift`. Add anything new
  (`.linkedFramework("Name")` or `.linkedLibrary("name")`).
- **`resource_bundles`:** must still be `LatinOCRResources`. If the name changed, the script and the
  ShuftiPro project both need updating. Ask for help before continuing.

### Step 5 — Run the script

From the root of this repo:

```bash
./scripts/build-xcframeworks.sh
```

It ends with a list of sizes. Check that:

- every `MLKit*.xcframework` and `MLImage.xcframework` is listed
- `Resources/LatinOCRResources.bundle` contains `.tflite` / `.bincfg` files
- **no single file is over 100 MB** (GitHub rejects it):

```bash
find Frameworks Resources -type f -size +95M
```

This must print nothing.

### Step 6 — Update Package.swift

Change the Google dependency versions to the new ones from Step 2:

```swift
.package(url: "https://github.com/google/GoogleUtilities.git", exact: "8.1.2"),
.package(url: "https://github.com/google/GoogleDataTransport.git", exact: "10.1.1"),
.package(url: "https://github.com/google/gtm-session-fetcher.git", exact: "3.5.0"),
.package(url: "https://github.com/google/promises.git", exact: "2.4.1"),          // = PromisesObjC
.package(url: "https://github.com/firebase/nanopb.git", exact: "2.30910.0"),      // see note below
```

- **nanopb:** the pod and SPM use different numbering for the same code. Pod `3.30910.0` = SPM `2.30910.0`.
  Keep the last part (`30910.0`) and use `2.` in front.
- **Check that each version exists as a tag:**
  ```bash
  git ls-remote --tags https://github.com/google/GoogleUtilities.git | grep "8.1.2"
  ```
  gtm-session-fetcher tags start with `v` (e.g. `v3.5.0`), but in `Package.swift` you still write `3.5.0`.

Validate the manifest:

```bash
swift package dump-package > /dev/null && echo OK
```

### Step 7 — Copy the new OCR models into the SDK project

The models ship **inside** `ShuftiPro.framework`, so the SDK project has its own copy. Replace it:

```bash
rm -rf ../ios-onsite-sdk/ShuftiPro/Resources/LatinOCRResources.bundle
cp -R Resources/LatinOCRResources.bundle ../ios-onsite-sdk/ShuftiPro/Resources/
```

### Step 8 — Test before publishing

Test the new package locally first, without pushing anything:

1. Open `ios-onsite-sdk/ShuftiPro.xcworkspace` in Xcode.
2. **Drag this repo's folder** (`shufti-nfc-spm-dependencies`) into the Xcode project navigator. Xcode then uses
   your local copy instead of the GitHub version. Remove the folder reference again after testing.
3. **File → Packages → Reset Package Caches**, then clean build (⇧⌘K).
4. Run on a **real device** and test MRZ (ML Kit), NFC (OpenSSL) and animations (Lottie).

### Step 9 — Publish a new version

```bash
git add -A
git commit -m "Updated ML Kit to 8.0.0"
git push origin main
git tag 1.1.0          # next version of THIS package, not the ML Kit version
git push origin 1.1.0
```

### Step 10 — Use the new version

1. **ios-onsite-sdk:** in Xcode, select the project → **Package Dependencies** → `shufti-nfc-spm-dependencies`
   → set **Exact Version** to `1.1.0`. Build the xcframework as usual (see `ShuftiPro-NFC-SPM/RELEASING.md`).
2. **ShuftiPro-NFC-SPM:** in its `Package.swift`, change the dependency to the new version:
   ```swift
   .package(url: "https://github.com/shuftipro/shufti-nfc-spm-dependencies.git", exact: "1.1.0")
   ```
   Then release it as described in its `RELEASING.md`.

The new ML Kit is compiled into `ShuftiPro.framework`, so **you must rebuild and re-release the SDK**.
Updating this package alone changes nothing for clients.

## Updating only OpenSSL or Lottie

1. In `scripts/build-xcframeworks.sh`, change the version:
   - **OpenSSL:** `OPENSSL_TAG="1.1.2301"` → a tag of https://github.com/krzyzanowskim/OpenSSL
   - **Lottie:** change `exact: "4.5.1"` of `lottie-spm` in `Package.swift`, and `LOTTIE_VERSION` in the
     script (used only for the license). ShuftiPro must be rebuilt against the new Lottie.
2. Run `./scripts/build-xcframeworks.sh` (Step 5).
3. Do Step 8 (test), Step 9 (publish) and Step 10 (use the new version).

**OpenSSL 3.x needs code changes in ios-onsite-sdk.** OpenSSL 3 turned some functions into C macros that Swift
cannot call (`EVP_PKEY_base_id`, `EVP_PKEY_bits`, `sk_X509_num`, `sk_X509_value`), and it rejects certificates
with explicit EC parameters (error 94), which breaks passive authentication (`is_dsc_trust`) for countries such as
Pakistan. Staying on 1.1.x avoids both.

## Troubleshooting

| Problem | Cause | Fix |
|---|---|---|
| `error: MLKit... not found in .../CocoaPods/Pods/Release` | The pod is not in the cache | Step 1 |
| `No such module 'MLKitTextRecognition'` in ios-onsite-sdk | Xcode still has the old package | **File → Packages → Reset Package Caches** |
| `unrecognized selector` crash in ML Kit at runtime | `-ObjC` linker flag missing in the ShuftiPro target | Add `-ObjC` to **Other Linker Flags** |
| OCR returns no text | Old or missing `LatinOCRResources.bundle` in the SDK | Step 7 |
| GitHub rejects the push (file too large) | A file is over 100 MB | Host the xcframeworks as zipped release assets (`binaryTarget(url:checksum:)`) instead of committing them |
| Simulator build fails on an Apple Silicon Mac | ML Kit has no `arm64` simulator code | Expected. Test on a device |
