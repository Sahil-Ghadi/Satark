# Satark development priorities

The native consolidation is implemented: one Android app, Hindi/Marathi/English, shared evidence policy, native family handoffs, encrypted redacted history, local blocks, durable reports, real website-check progress, screenshot OCR, selected SMS review, voice/transcript checks, and strict UPI previews. The PWA has been removed.

Current scope and verification are documented in [README](README.md) and [implementation notes](docs/satark_implementation.md).

## Recommended next features

1. **Accessible onboarding with a trusted contact rehearsal.** Let the user practice a synthetic scam and family acknowledgment together, with explicit consent at each sharing step. Research the copy with Hindi- and Marathi-speaking older users before changing defaults.
2. **QR codes from the gallery.** Add local image decoding and an explicit choice when one image contains several codes; retain the same strict payment preview.
3. **Contact verification checklist.** Help users call a number they already trust without presenting numbers extracted from suspicious messages as official.
4. **Independent quality evaluation.** Build a consented multilingual evaluation set, calibrate thresholds, and publish false-positive/false-negative rates with uncertainty. Synthetic development metrics do not establish real-world performance.
5. **Managed backend and recovery.** Add authenticated administrative review of reports, abuse-resistant quotas, encrypted backups, deletion operations, and monitoring of provider failures. Reports must not automatically ban domains based on untrusted counts.
6. **Release distribution.** Configure a private signing key, test Android versions and low-memory devices, complete accessibility testing with TalkBack, and review permission/distribution requirements before public publication.

These are recommendations, not features currently advertised by the app. Satark does not provide continuous cross-app blocking, call interception, automatic family alerts, bank-level payment control, or verified recipient identity.
