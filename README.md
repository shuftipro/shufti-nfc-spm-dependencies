# shufti-nfc-spm-dependencies

Swift Package Manager dependencies of the ShuftiPro NFC SDK. It replaces these CocoaPods dependencies:

| CocoaPods | SPM |
|---|---|
| `OpenSSL-Universal` 1.1.2301 | `Frameworks/OpenSSL.xcframework` (same 1.1.2301 build, iOS slices only) |
| `lottie-ios` 4.5.1 | [`airbnb/lottie-spm`](https://github.com/airbnb/lottie-spm) 4.5.1 (Airbnb's signed xcframework) |
| `GoogleMLKit/TextRecognition` 7.0.0 | `Frameworks/MLKit*.xcframework` (Google publishes ML Kit only on CocoaPods) |

## Products

| Product | Used by | Contains |
|---|---|---|
| `ShuftiNFCBuildDependencies` | The ShuftiPro SDK project (`ShuftiPro` target) | ML Kit, its Google libraries, OpenSSL, Lottie |
| `ShuftiNFCDependencies` | Client apps | OpenSSL, Lottie |

ML Kit and its Google libraries are static, so they are linked **into** `ShuftiPro.framework` when the SDK is built.
Client apps only need the dynamic frameworks ShuftiPro loads at runtime (OpenSSL, Lottie). Do not give clients
`ShuftiNFCBuildDependencies`: ML Kit would be linked twice and its Objective-C classes duplicated.

## Using it in the ShuftiPro SDK project

1. Add this package and link `ShuftiNFCBuildDependencies` to the `ShuftiPro` target.
2. `ShuftiPro` target build settings:
   - `OTHER_LDFLAGS` must include `-ObjC` (ML Kit uses Objective-C categories; CocoaPods used to add this).
   - `EXCLUDED_ARCHS[sdk=iphonesimulator*] = arm64` (ML Kit has no arm64 simulator slice).
3. Add `Resources/LatinOCRResources.bundle` to the `ShuftiPro` target's Copy Bundle Resources, so the ML Kit
   text-recognition models ship inside `ShuftiPro.framework`.

## Using it in a client app

Link `ShuftiNFCDependencies` to the app target (or depend on it from the ShuftiPro SPM package).

## Limitations

- **Client apps that already use OpenSSL** through their own package get a duplicate module error, because
  OpenSSL is a file in this package rather than a link to an official package. Lottie comes from `lottie-spm`,
  so apps that also use `lottie-spm` must use the same version (4.5.1).
- **No Apple Silicon simulator.** ML Kit ships `arm64` (device) and `x86_64` (Intel simulator) only.
- **Versions are pinned** to what ML Kit 7.0.0 resolved under CocoaPods (GoogleUtilities 8.1.2,
  GoogleDataTransport 10.1.1, GTMSessionFetcher 3.5.0, Promises 2.4.1, nanopb 30910, GoogleToolboxForMac 4.2.1).
- Apps that also use Firebase include their own copies of the Google libraries; test such an app before release.

## Rebuilding the frameworks

```bash
./scripts/build-xcframeworks.sh
```

It converts the ML Kit 7.0.0 and GoogleToolboxForMac 4.2.1 pods from the local CocoaPods cache
(`~/Library/Caches/CocoaPods/Pods/Release`). If they are not cached, run `pod install` once in any project
with `pod 'GoogleMLKit/TextRecognition', '7.0.0'`.

## Licenses

ML Kit is distributed under Google's [ML Kit terms](https://developers.google.com/ml-kit/terms);
its notices are in `Licenses/`. GoogleToolboxForMac is Apache 2.0 (`Licenses/GoogleToolboxForMac-LICENSE`).
