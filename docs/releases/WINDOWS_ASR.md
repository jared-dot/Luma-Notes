# Windows launch restriction — Build 65 release candidate

## What the report establishes

The supplied report identifies an Attack Surface Reduction (ASR) policy block when Explorer launches Notes. Rule: Block executable files from running unless they meet a prevalence, age, or trusted list criterion. GUID: `01443614-cd74-433a-b99e-2ecdc07bfc25`. The report is not a named malware detection and is not a SmartScreen prompt. It does not establish that the executable is harmless or that the restriction has been cleared. Microsoft controls the reputation criteria; administrator-managed policies may apply.

Official references: [ASR rule overview](https://learn.microsoft.com/defender-endpoint/attack-surface-reduction-rules-overview), [ASR FAQ](https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-faq), [software submission](https://www.microsoft.com/en-us/wdsi/filesubmission).

## Evidence and signing

The existing CI uses the pinned Flutter SDK, tracked Windows sources, Visual Studio and the redistributable. It optionally Authenticode-signs with an authorized certificate, checks the signature, emits SHA-256 manifests and dependency/provenance evidence, and attempts a Defender scan when available. Build 65 additionally emits `windows-executable.json` with actual executable metadata, SHA-256, Authenticode status, public certificate identity and timestamp signer. It explicitly records ASR acceptance as untested. This evidence is not a malware clearance. No security policies, exclusions, or signing secrets are changed. Without authorized signing credentials, Notes is unsigned; valid signing does not guarantee ASR acceptance.

## Baseline evidence (Build 64, not Build 65)

The successful post-cleanup [Windows run 48926121297](https://github.com/jared-dot/Luma-Notes/actions/runs/48926121297) emitted evidence archive 16594924466. Its manifest reports `notes.exe` (245760 bytes) `NotSigned`, signing `not_requested`, SHA-256 `3221cc202ae36443acac445bfbbbe0a3c21e419158a3639552600dafb4f2b242`. Defender scan returned with no matching detections reported. Bundled MSVC DLLs are reported Valid; Flutter/plugin DLLs are reported NotSigned. Do not use this old checksum for the final Build 65 submission. Actual binary bytes and runtime launch were not independently checked.

## Before distribution or submission

1. Wait for **the Build 65** Windows workflow to succeed. Download its `Notes-Windows-x64` and `Notes-Windows-build-evidence` artifacts. Verify the ZIP checksum against the published build evidence. Extract to inspect, not to bypass an execution restriction.
2. Locate `notes.exe` and verify its SHA-256 against `windows-executable.json` and `windows-file-manifest.json`; compare the product, publisher, file and product version and signature status. Review Defender results and dependency advisory findings. If a detection exists, keep the file quarantined and investigate. Never submit the vault, a private key, PFX, keystore, password or account data.
3. Visit the official [Microsoft software submission portal](https://www.microsoft.com/en-us/wdsi/filesubmission). Select **Software developer**, supply the exact final executable and relevant evidence, and describe the reported ASR policy block. Include the rule GUID and event information; remove unrelated private paths and personal data. If the available portal categories do not address the ASR policy, use the Microsoft support or organization administrator route rather than misreporting malware.
4. Retain the submission reference and Microsoft's actual response. Ask the administrator of managed devices to investigate legitimate software approval using their established security process. Do not disable Defender or ASR. Retest the exact artifact with the applicable policy. A signature, scan, submission or response alone does not prove ASR acceptance.

### Submission text (complete from the final evidence)

> Product: Notes 1.0.9 (internal build 65), publisher/creator Jared Alasa-as. Notes is an independent local-first notebook and creative workspace for rich text, handwriting and drawing, with optional Nextcloud synchronization. Source: https://github.com/jared-dot/Luma-Notes. The portable x64 application was reported blocked when launched through Explorer by ASR rule 01443614-cd74-433a-b99e-2ecdc07bfc25 (prevalence, age or trusted list criterion). Please review the attached exact executable and advise on the reputation restriction. SHA-256: [copy actual hash from evidence]. Authenticode: [copy actual status and signer]. Commit: [actual successful Build 65 commit]. Defender and dependency evidence: [actual findings or unavailable]. No claim of malware clearance or ASR acceptance is made.

Build 65 artifact and actual signing/scan status are pending CI. The reported Windows launch restriction is an explicitly disclosed release limitation, and a blocker to an unrestricted Windows launch claim. Do not publish as a verified working Windows release until the applicable validation and launch checks are complete.
