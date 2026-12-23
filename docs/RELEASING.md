# Releasing

## A new version

1. Add a section for the new version at the top of `CHANGELOG.md`. It becomes the release notes.
2. On GitHub, open **Actions > Release** and click **Run workflow**.
3. Type the version number, such as `1.0.4`, and click the green **Run workflow** button.

GitHub builds the app, signs it, has Apple check it, and saves a **draft** on the Releases page. Download the draft, try it, then press **Publish release**. The Download button in the README always points to the latest published version, and installed copies find it within a day.

Keep `appcast.xml` in the release: it is how installed copies learn about the new version.

## Setting up signing, once

This needs an Apple Developer Program membership. Your name, or your organization's, is part of the signature and visible to anyone who looks.

Add these six under **Settings > Secrets and variables > Actions > New repository secret**. GitHub hides them once saved. Never commit them or paste them into a chat.

| Name | What to paste |
| --- | --- |
| `DEVELOPER_ID_CERTIFICATE` | Your certificate as text (step 3 below) |
| `DEVELOPER_ID_PASSWORD` | The password you chose in step 2 |
| `NOTARY_KEY` | Everything inside the `.p8` file |
| `NOTARY_KEY_ID` | The Key ID |
| `NOTARY_ISSUER_ID` | The Issuer ID |
| `UPDATE_KEY` | The update key |

**The certificate**

1. In Xcode, open **Settings > Accounts**, choose your team, then **Manage Certificates > + > Developer ID Application**. Only the account holder can make one. If Xcode refuses, make it on [Apple's website](https://developer.apple.com/account/resources/certificates/add) instead.
2. In Keychain Access, under **login > My Certificates**, right-click **Developer ID Application**, choose **Export**, save it as `limits.p12` in Downloads, and give it a new password.
3. In Terminal, run `base64 -i ~/Downloads/limits.p12 | pbcopy`. That copies it as text, ready to paste.

**The key for Apple's check**

1. In [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api), open **Users and Access > Integrations > App Store Connect API > Team Keys**.
2. Make a key with **Developer** access and download the `.p8` file. Apple only lets you download it once.
3. The Key ID is beside the key, and the Issuer ID is above the list.

**The update key**

Installed copies only accept updates signed with this key. In Terminal, run `openssl rand -base64 32 | tr -d '\n' | pbcopy`, which copies a new one. Save it in your password manager first, then as the secret. Use the same key for every release: if you lose or change it, people may have to update by hand.

Afterwards, keep `limits.p12` and the `.p8` file somewhere safe, such as a password manager, and delete them from Downloads.
