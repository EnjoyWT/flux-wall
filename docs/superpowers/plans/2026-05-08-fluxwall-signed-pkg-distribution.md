# FluxWall Signed PKG Distribution Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Change the signed distribution flow so the project emits one signed but non-notarized `FluxWall.pkg` that installs the app into `/Applications` and the saver into the logged-in user's `~/Library/Screen Savers`.

**Architecture:** Keep the existing bundle packaging scripts as the low-level build entry points. Update the root distribution script to sign both bundles, create installer component packages with `pkgbuild`, embed a saver postinstall script for the per-user install path, and synthesize the final installer with `productbuild`. Adjust README and the focused shell test so they describe and enforce the new installer contract.

**Tech Stack:** Bash, `codesign`, `pkgbuild`, `productbuild`, shell test scripts.

---

### Task 1: Update the Focused Distribution Test

**Files:**
- Modify: `Tests/Scripts/package_signed_distribution_tests.sh`
- Test: `Tests/Scripts/package_signed_distribution_tests.sh`

- [ ] **Step 1: Write the failing test expectation for PKG output**

Replace the DMG-specific stubs with `pkgbuild`, `productbuild`, and `security` stubs, and change the assertions so the test expects one `FluxWall.pkg` artifact plus saver installer resources.

- [ ] **Step 2: Run test to verify it fails**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh`

Expected: FAIL because `package_signed_distribution.sh` still creates `dist/FluxWall.dmg`.

### Task 2: Switch the Root Distribution Script to PKG Packaging

**Files:**
- Add: `Scripts/install_saver_pkg_postinstall.sh`
- Modify: `package_signed_distribution.sh`
- Test: `Tests/Scripts/package_signed_distribution_tests.sh`

- [ ] **Step 1: Implement installer packaging**

Add a reusable saver installer postinstall script. Update the root distribution script so it signs and verifies the bundles, packages the app for `/Applications`, packages the saver via an installer scripts directory, and emits `dist/FluxWall.pkg`.

- [ ] **Step 2: Run focused test to verify it passes**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh`

Expected: PASS, with the script signing and verifying both bundles and producing `dist/FluxWall.pkg`.

### Task 3: Update Signed Distribution Documentation

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Document the new signed installer contract**

Update the signed distribution section so it says the command emits `dist/FluxWall.pkg`, installs the app into `/Applications`, installs the saver into the logged-in user's `~/Library/Screen Savers`, and signs without notarizing.

- [ ] **Step 2: Run targeted doc-adjacent verification**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh`

Expected: PASS, confirming the documented artifact contract still matches the script behavior.

### Task 4: End-to-End Verification

**Files:**
- Modify: `package_signed_distribution.sh`
- Modify: `README.md`
- Modify: `Tests/Scripts/package_signed_distribution_tests.sh`

- [ ] **Step 1: Run the project verification commands**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh && bash package_signed_distribution.sh`

Expected: the focused script test passes, and local packaging either produces `dist/FluxWall.pkg` or fails with a clear missing-identity error if the required installer certificate is not present.

- [ ] **Step 2: Inspect signing identities**

Run: `security find-identity -v`

Expected: output includes both the configured Developer ID Application identity and the configured Developer ID Installer identity before claiming that real PKG signing works on this machine.
