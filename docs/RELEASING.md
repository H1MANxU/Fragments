# Releasing Fragments

## Normal releases

The existing local Build.command and macOS CI remain unchanged. Release.command builds both architectures separately, combines them with lipo, verifies the universal binary, signs the bundle and creates a ZIP with a SHA-256 checksum. It does not replace dist/Fragments.app.

1. Run the existing tests on a Mac. Test the UI and media controls manually.
2. For a new app version, update CFBundleShortVersionString and CFBundleVersion in Info.plist (increment the build number). Commit and push to main.
3. Tag the same version, for example:

   ```bash
   git tag v3.0.8
   git push origin v3.0.8
   ```

4. Open Actions → Universal macOS release. A successful run creates a draft release containing the universal ZIP and checksum. Review the assets, then publish the draft in Releases. Only users with access to the repository can download from a private repository.

Use a new version and tag for subsequent releases. Do not overwrite published tags. To retry a failed run, re-run that workflow in Actions. If a draft already exists and needs replacing, remove the draft only after checking its contents, then re-run.

## Developer ID signing and notarization

A paid Apple Developer Program membership and a Developer ID Application certificate with its private key are required for this outside-App-Store distribution route. Without them, the workflow builds an explicitly labeled ad-hoc signed, unnotarized ZIP. This is not a substitute for notarization.

For local notarization, install the certificate in your login keychain, then run:

```bash
security find-identity -v -p codesigning
xcrun notarytool store-credentials fragments-notary
```

Follow the interactive prompts using your Apple account credentials (including an app-specific password, if requested) and Team ID. Do not paste those credentials into the repository.

```bash
export FRAGMENTS_SIGN_IDENTITY='Developer ID Application: YOUR NAME (TEAMID)'
export FRAGMENTS_NOTARY_PROFILE='fragments-notary'
bash Release.command --notarize
```

The script uses hardened runtime and a secure timestamp, permits Apple Events automation, waits for Apple to accept the submission, staples and validates the ticket, checks Gatekeeper, and re-archives the stapled application. Any signing or notarization failure stops the release.

### Automate on GitHub

Export the Developer ID Application certificate and private key as a password-protected .p12 file from Keychain Access. Create an App Store Connect **team** API key authorized for notarization. Store the base64 content of each file as a GitHub Actions secret, not in Git.

In repository Settings → Secrets and variables → Actions, create these **secrets**:

| Name | Value |
| --- | --- |
| APPLE_CERTIFICATE_BASE64 | Base64 of exported .p12 |
| APPLE_CERTIFICATE_PASSWORD | .p12 export password |
| APPLE_SIGN_IDENTITY | Full Developer ID Application identity |
| APPLE_NOTARY_KEY_BASE64 | Base64 of the team API .p8 key |
| APPLE_NOTARY_KEY_ID | API key ID |
| APPLE_NOTARY_ISSUER_ID | API issuer ID |

On a Mac, you can encode a file directly to the clipboard without printing credentials:

```bash
base64 -i /path/to/certificate.p12 | pbcopy
base64 -i /path/to/AuthKey.p8 | pbcopy
```

Run one at a time and paste the clipboard into the matching secret field. Clear the clipboard after use. Keep the original key files private. Set the Actions **variable** FRAGMENTS_NOTARIZE to `true` only after all secrets are configured. The workflow then requires successful signing and notarization, rather than silently falling back. It imports the certificate into a temporary runner keychain and removes the keychain and credential files afterward.

## Verification

```bash
shasum -a 256 -c Fragments-3.0.8-universal.zip.sha256
xcrun lipo -archs Fragments.app/Contents/MacOS/Fragments
codesign --verify --deep --strict Fragments.app
spctl --assess --type execute --verbose Fragments.app
xcrun stapler validate Fragments.app
```

Run the last two checks only for notarized builds. The architecture output must contain arm64 and x86_64. The workflow validates both slices but compilation alone does not guarantee identical runtime behavior. Verify on both an Intel Mac and an Apple Silicon Mac before claiming full runtime compatibility. The local app's permissions may need to be granted again when switching from ad-hoc to Developer ID signed versions.

Apple documentation: [Notarizing macOS software before distribution](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
