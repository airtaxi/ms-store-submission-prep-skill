---
name: ms-store-submission-prep
description: Prepare a WinUI 3, Windows App SDK, UWP, or MSIX-packaged Windows app for Microsoft Store submission when the user provides Partner Center package identity details such as Package/Identity/Name, Package/Identity/Publisher, PublisherDisplayName, Package Family Name, Package SID, and Store ID. Use when Codex needs to update Package.appxmanifest Store identity, create Package.StoreAssociation.xml, generate or replace a no-password MSIX signing PFX with Basic Constraints and Code Signing EKU, update local package signing settings, or diagnose Store submission signing setup errors like "The certificate is missing the basic constraints extension."
---

# MS Store Submission Prep

## Workflow

1. Read repository instructions first, especially `AGENTS.md`, nested `AGENTS.md`, and any WinUI/MSIX packaging notes.
2. Locate the packaged Windows app project:
   - Prefer a project directory containing both `Package.appxmanifest` and a `.csproj`.
   - If multiple packaged projects exist, ask the user which project to prepare.
3. Parse the user's Partner Center values:
   - `Package/Identity/Name` -> manifest `Identity/@Name`
   - `Package/Identity/Publisher` -> manifest `Identity/@Publisher`
   - `Package/Properties/PublisherDisplayName` -> manifest `Properties/PublisherDisplayName`
   - `Store ID` -> Store association landing URL appId
   - `Package Family Name` and `Package SID` are verification metadata; do not write them into the manifest unless the project already has an explicit field for them.
4. Update `Package.appxmanifest` only for the Store identity fields that differ.
5. Create or update `Package.StoreAssociation.xml` next to the app manifest.
6. Generate or replace a no-password PFX signing certificate whose subject exactly matches the Store publisher.
7. Update the local project user file (`<project>.csproj.user`) with:
   - `AppxPackageSigningEnabled` = `True`
   - `PackageCertificateKeyFile` = the generated PFX filename
   - `PackageCertificateThumbprint` = the generated certificate thumbprint
8. Validate without building unless the user explicitly asks for a build:
   - XML parses cleanly.
   - The PFX loads with an empty password.
   - The certificate has a private key.
   - The certificate contains Basic Constraints.
   - The certificate has Code Signing enhanced key usage.
   - `git status --short` is reviewed.

Never commit or push unless the user explicitly requests it.

## Automation Script

Use `scripts/Prepare-MsStoreSubmission.ps1` for the standard path. Run it from the repository root or pass `-ProjectFile`.

```powershell
& "path/to/scripts/Prepare-MsStoreSubmission.ps1" `
    -ProjectFile "E:\Repos\ExampleApp\ExampleApp\ExampleApp.csproj" `
    -PackageIdentityName "12345Publisher.ExampleApp" `
    -Publisher "CN=00000000-0000-0000-0000-000000000000" `
    -PublisherDisplayName "Publisher Name" `
    -StoreId "9ABCDEF12345" `
    -ReservedName "Example App"
```

If the user did not provide a reserved product name, choose a reasonable default from the app display name, the manifest display name, or the last segment of `PackageIdentityName`.

## Certificate Rules

The PFX must be exported with an empty `SecureString`, not a literal empty string:

```powershell
$emptyPassword = New-Object System.Security.SecureString
```

Create the certificate with:

- Subject exactly equal to the provided publisher, for example `CN=7713B07B-6F8A-4FB4-877B-2FA9AF531D39`.
- `KeyUsage` = `DigitalSignature`.
- Basic Constraints extension: `2.5.29.19={text}CA=false`.
- Enhanced Key Usage extension: `2.5.29.37={text}1.3.6.1.5.5.7.3.3` for Code Signing.
- Exportable private key.
- SHA256 hash algorithm.

If the user reports `The certificate is missing the basic constraints extension`, regenerate the PFX with the same filename and publisher subject, then update the `.csproj.user` thumbprint.

## Store Association

Create `Package.StoreAssociation.xml` in the project directory. Keep it local if the repository ignores it.

Use this shape:

```xml
<?xml version="1.0" encoding="utf-8"?>
<StoreAssociation xmlns="http://schemas.microsoft.com/appx/2010/storeassociation">
  <Publisher>CN=...</Publisher>
  <PublisherDisplayName>...</PublisherDisplayName>
  <DeveloperAccountType>MSA</DeveloperAccountType>
  <GeneratePackageHash>http://www.w3.org/2001/04/xmlenc#sha256</GeneratePackageHash>
  <SupportedLocales>
    <Language Code="en-us" InMinimumRequirementSet="true" />
  </SupportedLocales>
  <ProductReservedInfo>
    <MainPackageIdentityName>Package.Identity.Name</MainPackageIdentityName>
    <ReservedNames>
      <ReservedName>App Name</ReservedName>
    </ReservedNames>
  </ProductReservedInfo>
  <AccountPackageIdentityNames />
  <PackageInfoList LandingUrl="https://developer.microsoft.com/dashboard/Application?appId=STOREID" />
</StoreAssociation>
```

Infer `SupportedLocales` from `Strings/*/Resources.resw` when present. Otherwise use the manifest default language if available, then `en-us`.

## Validation Notes

Do not run a build unless the user asks for it or the repository instructions explicitly allow it. XML and certificate validation is enough for the setup step.

Useful checks:

```powershell
[xml]$manifestDocument = Get-Content -Raw ".\Package.appxmanifest"
[xml]$storeAssociationDocument = Get-Content -Raw ".\Package.StoreAssociation.xml"
$certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::new($certificatePath, [System.String]::Empty, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable)
$certificate.Extensions | Where-Object { $_.Oid.Value -eq "2.5.29.19" }
$certificate.Extensions | Where-Object { $_.Oid.Value -eq "2.5.29.37" }
```

Mention whether generated files are ignored by `.gitignore`. PFX files usually should remain untracked.