# iOS Release Guide

## Required identifiers

- Bundle identifier: `com.venapp.app`

## Local status

The project includes iOS Firebase config and the bundle identity required by the request. However, the workspace is Windows-based and does not include a verified Apple signing environment or Xcode-generated archive.

## Required owner actions

1. Confirm App Store Connect ownership and bundle ID assignment.
2. Provide signing certificates, provisioning profiles, and team selection.
3. Complete APNs and push notification configuration in the live Firebase project.
4. Verify app icon, permissions descriptions, and privacy disclosures.
5. Produce an archive and export an IPA only on a macOS/Xcode-capable environment.

## Build checklist

- Firebase iOS config matches `ven-app-eefd2`
- Bundle ID matches `com.venapp.app`
- APNs configuration validated
- App icon and metadata confirmed
- Archive readiness confirmed on a macOS machine

## Do not proceed without

Owner-controlled Apple Developer credentials and a working macOS build environment.
