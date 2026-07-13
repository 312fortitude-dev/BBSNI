# Android upload key

The Android release is signed with:

- Key: `android/app/bbsni-upload-key.jks`
- Configuration: `android/key.properties`
- Alias: `bbsni-upload`

Keep secure backups of both files. They are intentionally excluded from source
control. Google Play App Signing protects the distribution key, but this upload
key is still needed to publish future app updates.
