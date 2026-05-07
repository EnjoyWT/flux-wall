# FluxWall Signed Distribution Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a root-level packaging script that builds, signs, verifies, and zips both `FluxWall.app` and `FluxWallSaver.saver` for internal distribution with the provided Developer ID certificate.

**Architecture:** Keep the existing unsigned bundle builders unchanged in `Scripts/`. Add a root orchestrator that calls those scripts, signs each bundle with `codesign`, verifies signatures, and exports separate zip archives in `dist/`. Cover the orchestration with a shell test that stubs `codesign`, `ditto`, and the child packaging scripts.

**Tech Stack:** Bash, `codesign`, `ditto`, shell test scripts.

---

### Task 1: Distribution Script Test

**Files:**
- Create: `Tests/Scripts/package_signed_distribution_tests.sh`

- [ ] **Step 1: Write the failing test**

Create a shell test that replaces `codesign`, `ditto`, and the app/saver packaging scripts with temporary stubs, then asserts that the root distribution script signs and zips both bundles.

- [ ] **Step 2: Verify test fails**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh`

Expected: fail because `package_signed_distribution.sh` does not exist yet.

### Task 2: Root Distribution Script

**Files:**
- Create: `package_signed_distribution.sh`

- [ ] **Step 1: Implement orchestration**

Call the existing unsigned package scripts through overridable environment variables, require a certificate name, sign `dist/FluxWall.app` and `dist/FluxWallSaver.saver`, verify each signature, and zip each bundle to a stable filename.

- [ ] **Step 2: Verify focused test passes**

Run: `bash Tests/Scripts/package_signed_distribution_tests.sh`

Expected: test passes with stubbed tools.

### Task 3: Docs and End-to-End Verification

**Files:**
- Modify: `README.md`

- [ ] **Step 1: Document the signed flow**

Add the root script command and note that this path signs with Developer ID but does not notarize.

- [ ] **Step 2: Run end-to-end verification**

Run: `swift test && bash Tests/Scripts/package_app_tests.sh && bash Tests/Scripts/package_saver_tests.sh && bash Tests/Scripts/package_signed_distribution_tests.sh && bash package_signed_distribution.sh`

Expected: focused packaging tests pass and the project produces signed app/saver bundles plus zip archives in `dist/`.
