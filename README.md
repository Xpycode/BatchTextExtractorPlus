# BatchTextExtractorPlus

Extract text from the same part of many images and save the results as a CSV. For example, draw a rectangle over the reading on a meter in one photo. BatchTextExtractorPlus uses that rectangle to read the rest of the photos in the batch.

The app runs on macOS 14 or later and uses Apple Vision on your Mac. It works best when the text stays in the same relative position across images. Recognition currently defaults to US English.

## Extract a batch

1. Drag images or a folder into the window, or press Command-O. Folder import reads HEIC, JPEG, PNG and TIFF files directly inside the folder.
2. Select a representative image and draw a rectangle around the text.
3. Click **Run Batch**. Check the preview and re-run individual images if needed.
4. Choose the columns to keep, then click **Export CSV** or press Command-I. The CSV preserves the batch order even when images finish processing out of order.

The export can include confidence scores, file dates, image dimensions, region coordinates and EXIF metadata. **Before sharing a CSV**, review the full file paths and GPS columns. Deselect them if the recipient should not see those details.

## Build from source

Use Xcode with Swift 6 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). From the repository root, generate the project and build a local copy with signing disabled.

```sh
xcodegen generate
xcodebuild -project BatchTextExtractorPlus.xcodeproj \
  -scheme BatchTextExtractorPlus -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO build
```

For development in Xcode, open the generated project and select the BatchTextExtractorPlus scheme. To keep a signing team across regenerations, create `Signing.local.xcconfig` at the repository root and replace the example value with your team ID.

```xcconfig
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Git ignores the local override and generated Xcode project.

## License

The [PolyForm Noncommercial License 1.0.0](LICENSE) allows you to use, modify and share this code for noncommercial purposes. Commercial use, such as selling a product that incorporates the code or offering it as part of a paid service, requires separate permission unless the license expressly permits your use. The license includes specific permissions for certain organizations regardless of funding.

When sharing copies or modifications, include the license or its URL and retain the required copyright notice.
