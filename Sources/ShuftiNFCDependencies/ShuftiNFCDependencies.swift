// Intentionally empty. SPM needs one source file per target; this target only groups the
// runtime frameworks ShuftiPro.framework loads (OpenSSL, Lottie) into a single product for client apps.
// It also makes Xcode embed those binary frameworks in the app (see swift-package-manager issue #6069).
