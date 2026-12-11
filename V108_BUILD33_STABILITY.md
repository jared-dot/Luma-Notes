# Build 33 stability audit

Base: Build 32 source. Attached APK and supplied performance sample correspond to Build 31, so those measurements cannot validate the new source.

Changes: defer viewport anchor correction until layout settles; avoid competing keyboard/caret scroll requests; explicit IME reopening; ink-only pad activation; shared per-page ink hierarchy and bounded dirty-region preview reuse; retain formatting on empty list paragraphs; explicit list continuation/exit/backspace handling; include build number in diagnostic exports.

Static preflight and pad integration checks are provided by tools/. New regression tests are in test/v108_build33_regression_test.dart. Flutter analyzer, tests, build and Android gesture/IME/native ink validation require the actual toolchain. Backspace on an Android IME that sends no edit at absolute document start remains unverified. The shared tile compositor is also used by Creative Board; its behavior requires regression testing. No storage schema or sync protocol change.
