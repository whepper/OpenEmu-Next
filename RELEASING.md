# Releasing OpenEmu Next

OpenEmu Next uses [Sparkle 2](https://sparkle-project.org/) for in-app updates.
The app is published through [GitHub Releases](https://github.com/whepper/OpenEmu-Next/releases)
using the rolling `update-feed` release for `appcast.xml` and a per-version
release for the signed/notarization-less ad-hoc arm64 app archive.

## Sparkle signing key

The EdDSA key pair is created and stored in the maintainer's macOS Keychain
under the dedicated account `openemu-next`:

```bash
SPARKLE_BIN=DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin

# Check for an existing public key
"$SPARKLE_BIN/generate_keys" -p --account openemu-next

# Generate a key if none exists (macOS may ask for Keychain approval)
"$SPARKLE_BIN/generate_keys" --account openemu-next
```

Only the **public** key belongs in `OpenEmu/OpenEmu-Info.plist` as `SUPublicEDKey`.
The current public key is:

```
HSH+ZF5VEgExPW18KNwfIepQ7Fhu2gZMjTjgIh5N5yU=
```

Never commit, print, paste into logs/issues, or upload the private key to the
repository. The release workflow reads it from the GitHub Actions repository
secret `SPARKLE_PRIVATE_KEY`.

### Exporting the private key to GitHub Actions

The private key is stored in the macOS Keychain. To export it to a temporary
file for copying into the GitHub repository secret (do not commit or share the
file, and delete it afterwards):

```bash
"$SPARKLE_BIN/generate_keys" --account openemu-next -x /path/to/sparkle-private-key.txt
```

Create the GitHub secret (for example with the `gh` CLI; this prompts without
echoing the key, or paste the file contents in the GitHub web UI under
**Settings → Secrets and variables → Actions → New repository secret**):

```bash
gh secret set SPARKLE_PRIVATE_KEY --repo whepper/OpenEmu-Next < /path/to/sparkle-private-key.txt
rm -f /path/to/sparkle-private-key.txt
```

The same exported key can be imported into another machine's Keychain with
`generate_keys --account openemu-next -f /path/to/sparkle-private-key.txt`.
The workflow passes the secret to `generate_appcast` over standard input with
`--ed-key-file -`; it is never written to the repository or build artifacts.

`SUFeedURL` in `OpenEmu/OpenEmu-Info.plist` points at the rolling `update-feed`
release asset:

```
https://github.com/whepper/OpenEmu-Next/releases/download/update-feed/appcast.xml
```

A rolling release is used instead of `releases/latest` because alpha/beta/rc
releases are GitHub prereleases, which `releases/latest` excludes.

## Versioning

The workflow resolves release metadata before building:

- **Version** (`CFBundleShortVersionString`): the tag without its leading `v`,
  or the `version` input for `workflow_dispatch`. Examples: `2.5.0`,
  `2.5.0-alpha.1`, `2.5.0-beta.2`, `2.5.0-rc.1`.
- **Build** (`CFBundleVersion`, Sparkle's `sparkle:version`): a monotonically
  increasing numeric value. It defaults to the git commit count
  (`git rev-list --count HEAD`), and can be overridden with the numeric
  `build` workflow_dispatch input. Keep it strictly increasing for every
  published release; Sparkle uses it to determine whether an update is newer.
- **Prerelease**: automatically `true` when the version contains `alpha`,
  `beta`, or `rc` (case-insensitive), or when the `prerelease` dispatch input
  is checked. Prereleases are published as GitHub prereleases and are still
  present in the rolling `update-feed` appcast.

## Publishing a release

Never create tag/release artifacts locally. Publish by pushing a version tag
or running the **Release** workflow manually:

```bash
# Tag push (recommended): push an annotated/lightweight tag from master
git tag v2.5.0-alpha.1
git push origin v2.5.0-alpha.1
```

Or use **Actions → Release → Run workflow** with `version` (for example
`2.5.0-alpha.1`), optional `prerelease`, and optional numeric `build`.

The `Release` workflow:

1. Checks out the repository and recursively initializes submodules, rewriting
   nested `git@github.com:` URLs (notably picodrive's libpicofe/cyclone
   submodules) to HTTPS so CI can fetch them without SSH keys.
2. Builds the Release arm64 `OpenEmu.app` with Xcode using
   `MACOSX_DEPLOYMENT_TARGET=12.0` and ad-hoc signing (`CODE_SIGN_IDENTITY=-`).
3. Writes the resolved version/build into `OpenEmu-Info.plist` before building,
   then zips `OpenEmu.app` with the app at the archive root as
   `OpenEmu-<version>.zip`.
4. Ensures the `update-feed` prerelease exists, downloads its existing
   `appcast.xml` if present, and creates the version release (with the zip
   attached). The version release is marked prerelease when appropriate.
5. Runs Sparkle's `generate_appcast` from the Swift Package Manager artifact
   path with `--download-url-prefix` pointing at the version release assets,
   `--link` to the repository, and the `SPARKLE_PRIVATE_KEY` secret over stdin.
   An existing `appcast.xml` is reused so previous appcast entries are
   preserved.
6. Uploads the new `appcast.xml` to the rolling `update-feed` release with
   `--clobber`, after the version zip asset URL exists.

Make sure the `SPARKLE_PRIVATE_KEY` repository secret exists before publishing.
