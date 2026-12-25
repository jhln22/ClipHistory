# Contributing

Branch from main. Keep the change focused and describe how to reproduce the issue with synthetic data. Review [NOTICE](NOTICE) and [LICENSE](LICENSE) before contributing. Submit only code and assets you have permission to distribute under the applicable terms.

Run `swift test` and `scripts/build-app.sh` on macOS 14+ with a Swift 6 toolchain. Check keyboard selection, hover, pinning and paste fallback when editing panel behavior. Use a separate macOS test account when exercising the real clipboard. Run `scripts/screenshots.sh` for updated sample renders. Keep both READMEs in sync.

Maintainers can prepare a draft with `scripts/release.sh` from a clean, pushed main branch after updating Info.plist and the versioned release notes. Verify the tag, checksums, signing status and attached packages before publishing.
